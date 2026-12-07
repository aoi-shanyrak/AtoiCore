pub const io = @import("io");
pub const userspace = @import("userspace.zig");
pub const interrupts = @import("interrupts");

const std = @import("std");
const gdt = @import("gdt.zig");
const tss = @import("tss.zig");

const kernel_stack_top = @extern(*const anyopaque, .{ .name = "CODE_OFFSET" });

var kernel_tss: *tss.Tss = undefined;

pub fn init(allocator: std.mem.Allocator) !void {
    try initSegmentation(allocator);
    userspace.initSyscall(@intFromPtr(kernel_stack_top));
    try interrupts.init(allocator, @backingInt(gdt.Selectors.kernel_code));
}

fn initSegmentation(allocator: std.mem.Allocator) !void {
    kernel_tss = try tss.Tss.init(allocator, @intFromPtr(kernel_stack_top));
    gdt.init(@intFromPtr(kernel_tss), @sizeOf(tss.Tss) - 1);
}
