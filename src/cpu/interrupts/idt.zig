const std = @import("std");
const trampolines = @import("trampolines.zig");

const InterruptVector = @import("interruptVector.zig").InterruptVector;

var kernel_cs: u16 = 0;

const IdtGate = packed struct(u64) {
    offset_low: u16,
    segment_selector: u16,
    zero1: u8,
    type: u3,
    D: u1,
    zero2: u1,
    dpl: u2,
    present: u1,
    offset_high: u16,
};

const IdtPtr = packed struct {
    limit: u16,
    base: u32,
};

const Idt = struct {
    entries: [InterruptVector.num_vectors]IdtGate align(16),

    fn setGate(self: *Idt, vec: u8, handler_addr: usize, dpl: u2) void {
        const vector: InterruptVector = @fromBackingInt(@intCast(vec));
        self.entries[vec] = .{
            .offset_low = @truncate(handler_addr),
            .segment_selector = kernel_cs,
            .zero1 = 0,
            .type = @backingInt(vector.gateType()),
            .D = 1,
            .zero2 = 0,
            .dpl = dpl,
            .present = 1,
            .offset_high = @truncate(handler_addr >> 16),
        };
    }

    fn load(self: *Idt) void {
        const ptr = IdtPtr{
            .limit = @sizeOf(@TypeOf(self.entries)) - 1,
            .base = @intFromPtr(&self.entries),
        };
        asm volatile ("lidt (%[ptr])"
            :
            : [ptr] "r" (&ptr),
            : .{ .memory = true });
    }
};

pub fn init(allocator: std.mem.Allocator, code_selector: u16) !void {
    kernel_cs = code_selector;
    const tramps = try trampolines.Trampolines.init(allocator);
    const idt_ptr = try allocator.create(Idt);
    for (0..InterruptVector.num_vectors) |i| {
        const dpl: u2 = if (i == 0x80) 3 else 0;
        idt_ptr.setGate(@intCast(i), tramps.vectorAddr(i), dpl);
    }
    idt_ptr.load();
}

comptime {
    std.debug.assert(@sizeOf(Idt) == 2048);
    std.debug.assert(@bitSizeOf(IdtGate) == 64);
}
