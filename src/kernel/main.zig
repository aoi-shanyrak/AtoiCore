const std = @import("std");
const kpanic = @import("panic");
const setup = @import("setup.zig");
const printer = @import("printer.zig");

const Shell = @import("shell.zig").Shell;

pub const panic = std.debug.FullPanic(kpanic.zigPanic);

export fn kernelEntry() callconv(.c) noreturn {
    const allocator = setup.kernelSetup();
    main(allocator);
}

fn main(allocator: std.mem.Allocator) noreturn {
    const writer = printer.getWriter();
    var shell = Shell.init(allocator, writer) catch unreachable;

    shell.run();

    writer.writeAll("System halted.\n") catch {};
    while (true) {
        asm volatile ("hlt");
    }
}
