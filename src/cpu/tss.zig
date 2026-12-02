const std = @import("std");
const gdt = @import("gdt.zig");

pub const Tss = extern struct {
    prev_tss: u32 = 0,
    esp0: u32 = 0,
    ss0: u32 = 0,
    esp1: u32 = 0,
    ss1: u32 = 0,
    esp2: u32 = 0,
    ss2: u32 = 0,
    cr3: u32 = 0,
    eip: u32 = 0,
    eflags: u32 = 0,
    eax: u32 = 0,
    ecx: u32 = 0,
    edx: u32 = 0,
    ebx: u32 = 0,
    esp: u32 = 0,
    ebp: u32 = 0,
    esi: u32 = 0,
    edi: u32 = 0,
    es: u32 = 0,
    cs: u32 = 0,
    ss: u32 = 0,
    ds: u32 = 0,
    fs: u32 = 0,
    gs: u32 = 0,
    ldt: u32 = 0,
    trap: u16 = 0,
    iomap_base: u16 = @sizeOf(Tss),

    pub fn init(allocator: std.mem.Allocator, kernel_stack_top: u32) !*Tss {
        const self = try allocator.create(Tss);
        self.* = .{
            .ss0 = @backingInt(gdt.Selectors.kernel_data),
            .esp0 = kernel_stack_top,
        };
        return self;
    }
};

comptime {
    std.debug.assert(@sizeOf(Tss) == 104);
}
