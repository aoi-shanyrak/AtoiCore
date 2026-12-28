const std = @import("std");
const cpu = @import("cpu");
const kpanic = @import("panic");
const drivers = @import("drivers");
const printer = @import("printer.zig");

const allocator_undead = @import("arena.zig");

extern var __bss_start: u8;
extern var __bss_end: u8;

var kernel_arena: allocator_undead.Arena = undefined;

pub fn kernelSetup() std.mem.Allocator {
    clearBss();

    kernel_arena.init();
    const allocator = kernel_arena.allocator();

    printer.initPrinter();
    const writer = printer.getWriter();
    kpanic.setWriter(writer);

    cpu.init(allocator) catch unreachable;

    initDrivers(allocator) catch @panic("drivers initialization fault");

    asm volatile ("sti");

    return allocator;
}

fn clearBss() void {
    const start: [*]u8 = @ptrCast(&__bss_start);
    const end: [*]u8 = @ptrCast(&__bss_end);
    const len = @intFromPtr(end) - @intFromPtr(start);
    @memset(start[0..len], 0);
}

fn initDrivers(allocator: std.mem.Allocator) !void {
    try drivers.pit.init(100);
    try drivers.ps2.init();
    try drivers.keyboard.init(allocator);
}
