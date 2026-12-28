const std = @import("std");
const @"asm" = @import("asm.zig");
const config = @import("config.zig");

pub fn buildKernel(ctx: config.Context) *std.Build.Step.Compile {
    const kernel_mod = createKernelModules(ctx);
    const os_elf = ctx.b.addExecutable(.{
        .name = config.kernel_elf_name,
        .root_module = kernel_mod,
    });
    os_elf.entry = .disabled;
    os_elf.setLinkerScript(ctx.b.path(config.linker_script));
    @"asm".addAssemblyObjects(ctx.b, os_elf);
    return os_elf;
}

fn createKernelModules(ctx: config.Context) *std.Build.Module {
    const lib_mod = module(ctx, "src/lib/lib.zig", null, &.{});

    const io_mod = module(ctx, "src/cpu/io.zig", lib_mod, &.{});
    const panic_mod = module(ctx, "src/kernel/panic.zig", lib_mod, &.{});

    const int_mod = module(ctx, "src/cpu/interrupts/interrupts.zig", lib_mod, &.{
        .{ .name = "io", .module = io_mod },
        .{ .name = "panic", .module = panic_mod },
    });

    const cpu_mod = module(ctx, "src/cpu/cpu.zig", lib_mod, &.{
        .{ .name = "io", .module = io_mod },
        .{ .name = "interrupts", .module = int_mod },
    });

    const drivers_mod = module(ctx, "src/drivers/drivers.zig", lib_mod, &.{
        .{ .name = "io", .module = io_mod },
        .{ .name = "cpu", .module = cpu_mod },
    });

    return module(ctx, "src/kernel/main.zig", lib_mod, &.{
        .{ .name = "cpu", .module = cpu_mod },
        .{ .name = "panic", .module = panic_mod },
        .{ .name = "drivers", .module = drivers_mod },
    });
}

fn module(
    ctx: config.Context,
    root_source: []const u8,
    lib_mod: ?*std.Build.Module,
    imports: []const std.Build.Module.Import,
) *std.Build.Module {
    const mod = ctx.b.createModule(.{
        .root_source_file = ctx.b.path(root_source),
        .target = ctx.target,
        .optimize = ctx.optimize,
        .code_model = .kernel,
        .strip = ctx.strip,
        .imports = imports,
    });
    if (lib_mod) |l| mod.addImport("lib", l);
    return mod;
}
