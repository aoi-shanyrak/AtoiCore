const io = @import("io");
const std = @import("std");
const lib = @import("lib");

pub const MASTER_VECTOR_OFFSET: u8 = 32;
pub const SLAVE_VECTOR_OFFSET: u8 = 40;

pub const IRQ_COUNT: u8 = 16;
pub const LINES_PER_PIC: u8 = 8;

const CASCADE_LINE: u4 = @intCast(@backingInt(Irq.cascade));
const MASTER_CASCADE_MASK: u8 = @as(u8, 1) << CASCADE_LINE;
const SLAVE_CASCADE_ID: u8 = CASCADE_LINE;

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

    const toU16 = lib.bits.makeToU16(@This());

    inline fn send(self: Ports, val: u8) void {
        const p = self.toU16();
        io.outb(p, val);
        io.wait();
    }
};

const Icw1 = packed struct(u8) {
    icw4_needed: bool = true,
    single: bool = false,
    _mcs80: u1 = 0,
    level_triggered: bool = false,
    init: bool = true,
    _mcs80_3: u3 = 0,

    const toByte = lib.bits.makeToByte(@This());
};

const Icw4 = packed struct(u8) {
    fnm_0: u1 = 1,
    aeoi: bool = false,
    fnm_234: u3 = 0,
    _res3: u3 = 0,

    const toByte = lib.bits.makeToByte(@This());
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

    const toByte = lib.bits.makeToByte(@This());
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

    const toByte = lib.bits.makeToByte(@This());
};

pub const Config = struct {
    irq_mask: u16 = 0,
    aeoi: bool = false,
};

var cur_cfg: Config = .{};

pub fn init(cfg: Config) void {
    cur_cfg = cfg;

    const icw1 = (Icw1{}).toByte();
    const icw4 = (Icw4{ .aeoi = cur_cfg.aeoi }).toByte();

    Ports.master_cmd.send(icw1);
    Ports.slave_cmd.send(icw1);

    Ports.master_data.send(MASTER_VECTOR_OFFSET);
    Ports.slave_data.send(SLAVE_VECTOR_OFFSET);

    Ports.master_data.send(MASTER_CASCADE_MASK);
    Ports.slave_data.send(SLAVE_CASCADE_ID);

    Ports.master_data.send(icw4);
    Ports.slave_data.send(icw4);

    var irq_mask: u16 = ~cfg.irq_mask;
    if ((cfg.irq_mask & 0xFF00) != 0)
        irq_mask &= ~(@as(u16, 1) << 2);
    Ports.master_data.send(@truncate(irq_mask));
    Ports.slave_data.send(@truncate(irq_mask >> 8));
}

pub fn sendEOI(irq: u8) void {
    if (cur_cfg.aeoi) return;

    const eoi = (Ocw2{ .cmd = .non_specific_eoi }).toByte();

    if (irq >= LINES_PER_PIC)
        Ports.slave_cmd.send(eoi);
    Ports.master_cmd.send(eoi);
}

fn sendEoiMaster() void {
    if (cur_cfg.aeoi) return;
    const eoi = (Ocw2{ .cmd = .non_specific_eoi }).toByte();
    Ports.master_cmd.send(eoi);
}

pub fn isSpurious(irq: Irq) bool {
    switch (irq) {
        .spurious_master => {
            return (getISR() & (1 << @backingInt(Irq.spurious_master))) == 0;
        },

        .spurious_slave => {
            if (getISR() & (1 << @backingInt(Irq.spurious_slave)) == 0) {
                sendEoiMaster();
                return true;
            }
            return false;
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
    const cmd = (Ocw3{ .read_reg = reg }).toByte();
    Ports.master_cmd.send(cmd);
    Ports.slave_cmd.send(cmd);

    const master: u16 = io.inb(Ports.master_cmd.toU16());
    const slave: u16 = io.inb(Ports.slave_cmd.toU16());
    return (slave << 8) | master;
}

pub fn mask(irq: Irq) void {
    const line = @backingInt(irq);
    if (line < LINES_PER_PIC) {
        const bit: u8 = @as(u8, 1) << @intCast(line);
        Ports.master_data.send(io.inb(Ports.master_data.toU16()) | bit);
    } else {
        const bit: u8 = @as(u8, 1) << @intCast(line - LINES_PER_PIC);
        Ports.slave_data.send(io.inb(Ports.slave_data.toU16()) | bit);
    }
}

pub fn unmask(irq: Irq) void {
    const line = @backingInt(irq);
    if (line < LINES_PER_PIC) {
        const bit: u8 = @as(u8, 1) << @intCast(line);
        Ports.master_data.send(io.inb(Ports.master_data.toU16()) & ~bit);
    } else {
        Ports.master_data.send(io.inb(Ports.master_data.toU16()) & ~MASTER_CASCADE_MASK);

        const bit: u8 = @as(u8, 1) << @intCast(line - LINES_PER_PIC);
        Ports.slave_data.send(io.inb(Ports.slave_data.toU16()) & ~bit);
    }
}
