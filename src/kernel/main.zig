const std = @import("std");
const kpanic = @import("panic");
const setup = @import("setup.zig");
const printer = @import("printer.zig");
const experiments = @import("experiments.zig");

const Shell = @import("shell.zig").Shell;

pub const panic = std.debug.FullPanic(kpanic.zigPanic);

export fn kernelEntry() callconv(.c) noreturn {
    const allocator = setup.kernelSetup();
    main(allocator);
}

fn main(allocator: std.mem.Allocator) noreturn {
    experiments.run(allocator, .exp10_syscall_print_global) catch |e| @panic(@errorName(e));
}
