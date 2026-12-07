const io = @import("io");
const std = @import("std");
const lib = @import("lib");

pub const COLUMNS = 80;
pub const ROWS = 25;
const TOTAL_CELLS = COLUMNS * ROWS;

const VGA_MEMORY_ADDR = 0xB8000;

const Ports = enum(u16) {
    control = 0x3D4,
    data = 0x3D5,

    inline fn send(self: Ports, val: u8) void {
        const p = @backingInt(self);
        io.outb(p, val);
        io.wait();
    }
};

const CrtcReg = enum(u8) {
    cursor_start = 0x0A,
    cursor_end = 0x0B,
    cursor_pos_high = 0x0E,
    cursor_pos_low = 0x0F,

    const toByte = lib.bits.makeToByte(@This());
};

pub const Cursor = struct {
    const Start = packed struct(u8) {
        scanline: u5,
        disabled: bool,
        _res: u2 = 0,

        const toByte = lib.bits.makeToByte(@This());
    };

    const End = packed struct(u8) {
        scanline: u5,
        skew: u2 = 0,
        _res: u1 = 0,

        const toByte = lib.bits.makeToByte(@This());
    };

    pub fn enable(start_scanline: u5, end_scanline: u5) void {
        writeCrtc(
            .cursor_start,
            (Start{ .scanline = start_scanline, .disabled = false }).toByte(),
        );
        writeCrtc(
            .cursor_end,
            (End{ .scanline = end_scanline }).toByte(),
        );
    }

    pub fn disable() void {
        writeCrtc(.cursor_start, (Start{ .scanline = 0, .disabled = true }).toByte());
    }

    pub fn set(x: usize, y: usize) void {
        if (x >= COLUMNS or y >= ROWS) return;
        const pos: u16 = @intCast(cellOffset(x, y));

        writeCrtc(.cursor_pos_low, @as(u8, @truncate(pos)));
        writeCrtc(.cursor_pos_high, @as(u8, @truncate(pos >> 8)));
    }
};

fn writeCrtc(reg: CrtcReg, val: u8) void {
    Ports.control.send(reg.toByte());
    Ports.data.send(val);
}

pub const Color = enum(u4) {
    black = 0,
    blue = 1,
    green = 2,
    cyan = 3,
    red = 4,
    magenta = 5,
    brown = 6,
    light_gray = 7,
    dark_gray = 8,
    light_blue = 9,
    light_green = 10,
    light_cyan = 11,
    light_red = 12,
    light_magenta = 13,
    yellow = 14,
    white = 15,
};

pub const Attribute = packed struct(u8) {
    foreground: Color = .light_gray,
    background: Color = .black,
};

pub const Cell = packed struct(u16) {
    char: u8 = ' ',
    attr: Attribute = .{},

    const toU16 = lib.bits.makeToU16(@This());
};

const BLANK = Cell{};

const VGA_BUFFER: [*]volatile u16 = @ptrFromInt(VGA_MEMORY_ADDR);
var shadow_buffer: ?[]u16 = null;

pub fn init(allocator: std.mem.Allocator) !void {
    const buf = try allocator.alloc(u16, TOTAL_CELLS);
    for (0..TOTAL_CELLS) |i| {
        buf[i] = VGA_BUFFER[i];
    }
    shadow_buffer = buf;
}

fn flush() void {
    if (shadow_buffer) |buf| {
        for (0..TOTAL_CELLS) |i| {
            VGA_BUFFER[i] = buf[i];
        }
    }
}

pub fn printChar(cell: Cell, x: usize, y: usize) void {
    if (x >= COLUMNS or y >= ROWS) return;

    const offset = cellOffset(x, y);
    if (shadow_buffer) |buf| {
        buf[offset] = cell.toU16();
    }
    VGA_BUFFER[offset] = cell.toU16();
}

pub fn scrollUp() void {
    if (shadow_buffer) |buf| {
        const total_scroll = (ROWS - 1) * COLUMNS;
        std.mem.copyForwards(u16, buf[0..total_scroll], buf[COLUMNS..]);
        @memset(buf[total_scroll..], BLANK.toU16());
        flush();
    } else {
        slowScrollUp();
    }
}

fn slowScrollUp() void {
    for (1..ROWS) |y| {
        for (0..COLUMNS) |x| {
            VGA_BUFFER[cellOffset(x, y - 1)] = VGA_BUFFER[cellOffset(x, y)];
        }
    }
    for (0..COLUMNS) |x| {
        VGA_BUFFER[cellOffset(x, ROWS - 1)] = BLANK.toU16();
    }
}

pub fn clearScreen() void {
    if (shadow_buffer) |buf| {
        @memset(buf, BLANK.toU16());
        flush();
    } else {
        @memset(VGA_BUFFER[0..TOTAL_CELLS], BLANK.toU16());
    }
}

fn cellOffset(x: usize, y: usize) usize {
    return y * COLUMNS + x;
}
