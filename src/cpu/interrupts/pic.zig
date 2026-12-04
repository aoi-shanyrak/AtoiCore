const io = @import("io");
const std = @import("std");

pub const MASTER_VECTOR_OFFSET: u8 = 32;
pub const SLAVE_VECTOR_OFFSET: u8 = 40;

pub const IRQ_COUNT: u8 = 16;
pub const LINES_PER_PIC: u8 = 8;

pub const Irq = enum(u4) {
    timer = 0,
    keyboard = 1,
    cascade = 2,
    spurious_master = 7,
    spurious_slave = 15,
    _,
};

const Ports = enum(u16) {
    master_cmd = 0x20,
    master_data = 0x21,
    slave_cmd = 0xA0,
    slave_data = 0xA1,
};

const Icw1 = packed struct(u8) {
    icw4_needed: bool = true,
    single: bool = false,
    _mcs80: u1 = 0,
    level_triggered: bool = false,
    init: bool = true,
    _mcs80_3: u3 = 0,
};

const Icw4 = packed struct(u8) {
    fnm_0: u1 = 1,
    aeoi: bool = false,
    fnm_234: u3 = 0,
    _res3: u3 = 0,
};

const Ocw2 = packed struct(u8) {
    level: u3 = 0,
    _id: u2 = 0b00,
    cmd: Ocw2Cmd,

    const Ocw2Cmd = enum(u3) {
        non_specific_eoi = 0b001,
        specific_eoi = 0b011,
        _,
    };
};

const Ocw3 = packed struct(u8) {
    read_reg: ReadRegCmd = .no_op,
    poll: bool = false,
    _id: u2 = 0b01,
    special_mask: bool = false,
    enable_smm: bool = false,
    _res: u1 = 0,

    const ReadRegCmd = enum(u2) {
        no_op = 0b00,
        no_op_1 = 0b01,
        irr = 0b10,
        isr = 0b11,
    };
};

pub const Config = struct {
    irq_mask: u16 = 0,
    aeoi: bool = true,
};

var cur_cfg: Config = .{};

pub fn init(cfg: Config) void {
    cur_cfg = cfg;

    const icw1: u8 = @bitCast(Icw1{});
    const icw4: u8 = @bitCast(Icw4{ .aeoi = cur_cfg.aeoi });

    send(Ports.master_cmd, icw1);
    send(Ports.slave_cmd, icw1);

    send(Ports.master_data, 0x20);
    send(Ports.slave_data, 0x28);

    send(Ports.master_data, 1 << 2);
    send(Ports.slave_data, 2);

    send(Ports.master_data, icw4);
    send(Ports.slave_data, icw4);

    var irq_mask: u16 = ~cfg.irq_mask;
    if ((cfg.irq_mask & 0xFF00) != 0)
        irq_mask &= ~(@as(u16, 1) << 2);
    send(Ports.master_data, @truncate(irq_mask));
    send(Ports.slave_data, @truncate(irq_mask >> 8));
}

inline fn send(port: Ports, val: u8) void {
    const p = @backingInt(port);
    io.outb(p, val);
    io.wait();
}

pub fn sendEOI(irq: u8) void {
    if (cur_cfg.aeoi) return;

    const eoi: u8 = @bitCast(Ocw2{ .cmd = .non_specific_eoi });

    if (irq >= LINES_PER_PIC)
        send(Ports.slave_cmd, eoi);
    send(Ports.master_cmd, eoi);
}

fn sendEoiMaster() void {
    if (cur_cfg.aeoi) return;
    const eoi: u8 = @bitCast(Ocw2{ .cmd = .non_specific_eoi });
    send(Ports.master_cmd, eoi);
}

fn sendSpecificEoi(irq: u8) void {
    if (cur_cfg.aeoi) return;

    if (irq < LINES_PER_PIC) {
        send(Ports.master_cmd, @bitCast(Ocw2{
            .cmd = .specific_eoi,
            .level = @intCast(irq),
        }));
    } else {
        const slave_eoi: u8 = @bitCast(Ocw2{
            .cmd = .specific_eoi,
            .level = @intCast(irq - LINES_PER_PIC),
        });
        const master_cascade_eoi: u8 = @bitCast(Ocw2{
            .cmd = .specific_eoi,
            .level = @intCast(Irq.cascade),
        });
        send(Ports.slave_cmd, slave_eoi);
        send(Ports.master_cmd, master_cascade_eoi);
    }
}

pub fn isSpurious(irq: Irq) bool {
    switch (irq) {
        .spurious_master => {
            return (getISR() & (1 << @backingInt(Irq.spurious_master))) == 0;
        },

        .spurious_slave => {
            if (getISR() & (1 << @backingInt(Irq.spurious_slave)) == 0) {
                sendEoiMaster();
                return false;
            }
            return true;
        },

        else => {
            return false;
        },
    }
}

fn getISR() u16 {
    return readReg(.isr);
}

fn readReg(reg: Ocw3.ReadRegCmd) u16 {
    const cmd: u8 = @bitCast(Ocw3{ .read_reg = reg });
    send(Ports.master_cmd, cmd);
    send(Ports.slave_cmd, cmd);

    const master: u16 = io.inb(@backingInt(Ports.master_cmd));
    const slave: u16 = io.inb(@backingInt(Ports.slave_cmd));
    return (slave << 8) | master;
}

pub fn mask(irq: Irq) void {
    const line = @backingInt(irq);
    if (line < LINES_PER_PIC) {
        const bit: u8 = @as(u8, 1) << @intCast(line);
        send(Ports.master_data, io.inb(@backingInt(Ports.master_data)) | bit);
    } else {
        const bit: u8 = @as(u8, 1) << @intCast(line - LINES_PER_PIC);
        send(Ports.slave_data, io.inb(@backingInt(Ports.slave_data)) | bit);
    }
}

pub fn unmask(irq: Irq) void {
    const line = @backingInt(irq);
    if (line < LINES_PER_PIC) {
        const bit: u8 = @as(u8, 1) << @intCast(line);
        send(Ports.master_data, io.inb(@backingInt(Ports.master_data)) & ~bit);
    } else {
        const cascade_bit: u8 = @as(u8, 1) << @backingInt(Irq.cascade);
        send(Ports.master_data, io.inb(@backingInt(Ports.master_data)) & ~cascade_bit);

        const bit: u8 = @as(u8, 1) << @intCast(line - LINES_PER_PIC);
        send(Ports.slave_data, io.inb(@backingInt(Ports.slave_data) & ~bit));
    }
}
