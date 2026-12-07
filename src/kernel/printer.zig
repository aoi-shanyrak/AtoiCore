const std = @import("std");
const vga = @import("drivers").vga;

const TAB_WIDTH = 4;

pub var update_cursor: bool = true;

const Borders = struct {
    const top = 0;
    const bottom = vga.ROWS - 1;
    const left = 0;
    const right = vga.COLUMNS - 1;
};

const VgaWriter = struct {
    interface: std.Io.Writer,
    cursor: Cursor = .{},
    attr: vga.Attribute = .{},

    const Cursor = struct { x: usize = 0, y: usize = 0 };

    fn drain(w: *std.Io.Writer, data: []const []const u8, splat: usize) std.Io.Writer.Error!usize {
        const self: *VgaWriter = @alignCast(@fieldParentPtr("interface", w));
        if (data.len == 0) return 0;

        var total_written: usize = 0;
        for (data[0 .. data.len - 1]) |slice| {
            for (slice) |b| self.putchar(b);
            total_written += slice.len;
        }
        const last_slice = data[data.len - 1];
        for (0..splat) |_| {
            for (last_slice) |b| self.putchar(b);
            total_written += last_slice.len;
        }
        if (update_cursor) {
            vga.Cursor.set(self.cursor.x, self.cursor.y);
        }
        return total_written;
    }

    fn putchar(self: *VgaWriter, ch: u8) void {
        switch (ch) {
            '\n' => self.newline(),
            '\r' => self.cursor.x = Borders.left,
            '\x08' => self.backspace(),
            '\t' => {
                const spaces = TAB_WIDTH - (self.cursor.x % TAB_WIDTH);
                for (0..spaces) |_| self.writeChar(' ');
            },
            else => self.writeChar(ch),
        }
    }

    fn backspace(self: *VgaWriter) void {
        if (self.cursor.x > Borders.left) {
            self.cursor.x -= 1;
        } else if (self.cursor.y > Borders.top) {
            self.cursor.y -= 1;
            self.cursor.x = Borders.right;
        } else {
            return;
        }
        vga.printChar(.{ .char = ' ', .attr = self.attr }, self.cursor.x, self.cursor.y);
    }

    fn writeChar(self: *VgaWriter, ch: u8) void {
        vga.printChar(.{ .char = ch, .attr = self.attr }, self.cursor.x, self.cursor.y);
        self.cursor.x += 1;
        if (self.cursor.x > Borders.right) self.newline();
    }

    fn newline(self: *VgaWriter) void {
        self.cursor.x = 0;
        self.cursor.y += 1;
        if (self.cursor.y > Borders.bottom) {
            vga.scrollUp();
            self.cursor.y = Borders.bottom;
        }
    }
};

var vga_writer = VgaWriter{
    .interface = .{ .buffer = &.{}, .vtable = &.{ .drain = &VgaWriter.drain } },
};

pub fn initPrinter() void {
    vga.clearScreen();
    vga_writer.cursor = .{};
    vga.Cursor.enable(14, 15);
    vga.Cursor.set(0, 0);
}

pub fn getWriter() *std.Io.Writer {
    return &vga_writer.interface;
}
