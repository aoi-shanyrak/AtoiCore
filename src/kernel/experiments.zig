const std = @import("std");
const cpu = @import("cpu");
const drivers = @import("drivers");
const printer = @import("printer.zig");

const USER_STACK_SIZE = 16 * 1024;

pub const Experiment = enum {
    exp1_user_hang,
    exp2_user_print_hang,
    exp3_user_global_inc_print,
    exp4_user_print_esp,
    exp5_user_privileged_gp,
    exp6_timer_print_esp_hang,
    exp7_timer_zero_global_one,
    exp8_timer_zero_catch_zero,
    exp9_corrupt_kernel_gdt,
    exp10_syscall_print_global,
};

pub fn run(allocator: std.mem.Allocator, comptime exp: Experiment) !noreturn {
    const user_stack = try allocator.alignedAlloc(u8, .@"16", USER_STACK_SIZE);
    const user_stack_top = @intFromPtr(user_stack.ptr) + user_stack.len;

    printer.update_cursor = false;

    switch (exp) {
        .exp1_user_hang => {
            cpu.interrupts.pic.mask(.timer);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userHang), user_stack_top);
        },

        .exp2_user_print_hang => {
            cpu.interrupts.pic.mask(.timer);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userPrintfAndHang), user_stack_top);
        },

        .exp3_user_global_inc_print => {
            cpu.interrupts.pic.mask(.timer);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userGlobalIncPrint), user_stack_top);
        },

        .exp4_user_print_esp => {
            cpu.interrupts.pic.mask(.timer);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userPrintEsp), user_stack_top);
        },

        .exp5_user_privileged_gp => {
            cpu.interrupts.pic.mask(.timer);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userGp), user_stack_top);
        },

        .exp6_timer_print_esp_hang => {
            cpu.interrupts.handler.register(.timer, timerPrintEspAndHang);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userGlobalIncPrint), user_stack_top);
        },

        .exp7_timer_zero_global_one => {
            cpu.interrupts.handler.register(.timer, timerZeroGlobal);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userGlobalIncPrint), user_stack_top);
        },

        .exp8_timer_zero_catch_zero => {
            cpu.interrupts.handler.register(.timer, timerZeroGlobal);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userGlobalCatchZero), user_stack_top);
        },

        .exp9_corrupt_kernel_gdt => {
            cpu.interrupts.handler.register(.timer, timerEmpty);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userCorruptKernelCodeDesc), user_stack_top);
        },

        .exp10_syscall_print_global => {
            cpu.interrupts.handler.register(.timer, timerZeroGlobal);
            cpu.interrupts.handler.register(@fromBackingInt(@intCast(0x80)), syscallPrintNumber);
            cpu.userspace.jumpToUserMode(@intFromPtr(&userSyscallPrintGlobal), user_stack_top);
        },
    }
}

var global_counter: u32 = 0;

fn userHang() noreturn {
    while (true) {
        asm volatile ("");
    }
}

fn userPrintfAndHang() noreturn {
    const writer = printer.getWriter();
    writer.print("usersapce 6767667", .{}) catch {};
    while (true) {
        asm volatile ("");
    }
}

fn userGlobalIncPrint() noreturn {
    const writer = printer.getWriter();
    while (true) {
        global_counter += 1;
        writer.print("{d} ", .{global_counter}) catch {};
    }
}

fn userPrintEsp() noreturn {
    const esp = asm volatile ("mov %%esp, %[ret]"
        : [ret] "=r" (-> u32),
    );
    const writer = printer.getWriter();
    writer.print("0x{x:0>8}", .{esp}) catch {};
    while (true) {
        asm volatile ("");
    }
}

fn userGp() noreturn {
    asm volatile ("cli");
    while (true) {
        asm volatile ("");
    }
}

fn timerPrintEspAndHang(_: *cpu.interrupts.Context) void {
    const esp = asm volatile ("mov %%esp, %[ret]"
        : [ret] "=r" (-> u32),
    );
    const writer = printer.getWriter();
    writer.print("\n\n0x{x:0>8}\n\n", .{esp}) catch {};

    while (true) {
        asm volatile ("");
    }
}

fn timerZeroGlobal(_: *cpu.interrupts.Context) void {
    global_counter = 0;
}

fn userGlobalCatchZero() noreturn {
    const writer = printer.getWriter();
    const counter_ptr: *volatile u32 = @ptrCast(&global_counter);
    counter_ptr.* = 1;

    while (true) {
        var i: u32 = 0;
        while (i < 50_000) : (i += 1) {
            asm volatile ("");
        }

        const val = counter_ptr.*;
        if (val == 0) {
            writer.print("[CAUGHT 0!] ", .{}) catch {};
        } else {
            writer.print("{d} ", .{val}) catch {};
        }

        counter_ptr.* += 1;
    }
}

fn timerEmpty(_: *cpu.interrupts.Context) void {}

fn userCorruptKernelCodeDesc() noreturn {
    const Gdtr = packed struct {
        limit: u16,
        base: u32,
    };
    var gdtr: Gdtr = undefined;
    asm volatile ("sgdt %[gdtr]"
        : [gdtr] "=m" (gdtr),
    );
    const kernel_code_access: *volatile u8 = @ptrFromInt(gdtr.base + 8 + 5);
    kernel_code_access.* &= ~@as(u8, 0x80);

    while (true) {
        asm volatile ("");
    }
}

fn userSyscallPrintGlobal() noreturn {
    const counter_ptr: *volatile u32 = @ptrCast(&global_counter);
    while (true) {
        counter_ptr.* += 1;
        const val = counter_ptr.*;
        asm volatile ("int $0x80"
            :
            : [arg] "{eax}" (val),
        );
    }
}

fn syscallPrintNumber(ctx: *cpu.interrupts.Context) void {
    const writer = printer.getWriter();
    writer.print("{d} ", .{ctx.eax}) catch {};
}
