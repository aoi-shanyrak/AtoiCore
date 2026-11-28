const std = @import("std");
const drivers = @import("drivers");
const printer = @import("printer");
const interrupts = @import("interrupts");

pub const Experiment = enum {
    exp1_hang,
    exp2_timer_panic,
    exp3_keyboard_panic,
    exp4_timer_aeoi_print,
    exp5_timer_zeroing_print,
    exp6_timer_inc_print_art,
    exp7_timer_non_aeoi,
    exp8_timer_manual_eoi,
    exp9_nested_irq_overflow,
    exp10_nested_limit_int_gate,
    exp11_nested_limit_trap_gate,
    exp12_nested_limit_aeoi,
    exp13_kbd_scancodes,
    exp14_timer_and_kbd,
    exp15_timer_hang_blocks_kbd,
    exp16_kbd_hang_blocks_timer,
    exp17_kbd_sti_hang_allows_timer,
    exp18_trap_timer_hang_blocks_kbd,
    exp19_trap_kbd_hang_allows_timer,
    exp20_delayed_irq_latch,
};

pub fn run(allocator: std.mem.Allocator, comptime exp: Experiment) !noreturn {
    switch (exp) {
        .exp1_hang => {
            interrupts.setup(allocator, .{ .aeoi = false }) catch unreachable;
            StiAndHalt();
        },

        .exp2_timer_panic => {
            interrupts.setup(allocator, .{ .aeoi = false }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, null);

            StiAndHalt();
        },

        .exp3_keyboard_panic => {
            interrupts.setup(allocator, .{ .aeoi = false }) catch unreachable;

            drivers.ps2.init() catch unreachable;
            drivers.keyboard.init(allocator) catch unreachable;
            interrupts.handler.register(.keyboard, null);

            StiAndHalt();
        },

        .exp4_timer_aeoi_print => {
            interrupts.setup(allocator, .{ .aeoi = true }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerPrintHandler);

            StiAndHalt();
        },

        .exp5_timer_zeroing_print => {
            interrupts.setup(allocator, .{ .aeoi = true }) catch unreachable;

            drivers.pit.init(100000) catch unreachable;
            interrupts.handler.register(.timer, timerZeroHandler);

            asm volatile ("sti");

            timerIncPrintEndless();
        },

        .exp6_timer_inc_print_art => {
            interrupts.setup(allocator, .{ .aeoi = true }) catch unreachable;

            drivers.pit.init(1000) catch unreachable;
            interrupts.handler.register(.timer, timerPrintHandler);

            asm volatile ("sti");

            timerIncPrintEndless();
        },

        .exp7_timer_non_aeoi => {
            interrupts.setup(allocator, .{ .aeoi = false, .should_send_eoi = false }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerPrintHandler);

            StiAndHalt();
        },

        .exp8_timer_manual_eoi => {
            interrupts.setup(allocator, .{ .aeoi = false, .should_send_eoi = false }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerPrintEoiHandler);

            StiAndHalt();
        },

        .exp9_nested_irq_overflow => {
            interrupts.setup(allocator, .{ .aeoi = false, .should_send_eoi = false }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerNestedOverflowHandler);

            StiAndHalt();
        },

        .exp10_nested_limit_int_gate => {
            interrupts.setup(allocator, .{ .aeoi = false, .should_send_eoi = false }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerNestedLimitIntHandler);

            StiAndHalt();
        },

        .exp11_nested_limit_trap_gate => {
            interrupts.setup(allocator, .{
                .aeoi = false,
                .force_trap = true,
                .should_send_eoi = false,
            }) catch unreachable;
            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerNestedLimitTrapHandler);

            StiAndHalt();
        },

        .exp12_nested_limit_aeoi => {
            interrupts.setup(allocator, .{ .aeoi = true }) catch unreachable;

            drivers.pit.init(100) catch unreachable;
            interrupts.handler.register(.timer, timerNestedLimitAeoiHandler);

            StiAndHalt();
        },

        .exp13_kbd_scancodes => {
            interrupts.setup(allocator, .{ .aeoi = true }) catch unreachable;

            drivers.ps2.init() catch unreachable;
            drivers.keyboard.init(allocator) catch unreachable;
            interrupts.handler.register(.keyboard, kbdRawPrintHandler);

            StiAndHalt();
        },

        .exp14_timer_and_kbd => {
            interrupts.setup(allocator, .{ .aeoi = true }) catch unreachable;

            try drivers.pit.init(100);
            drivers.ps2.init() catch unreachable;
            drivers.keyboard.init(allocator) catch unreachable;

            interrupts.handler.register(.timer, timerPrintHandler);
            interrupts.handler.register(.keyboard, kbdRawPrintHandler);

            StiAndHalt();
        },

        .exp15_timer_hang_blocks_kbd => {
            try interrupts.setup(allocator, .{ .aeoi = true });

            try drivers.pit.init(100);
            try drivers.ps2.init();
            try drivers.keyboard.init(allocator);

            interrupts.handler.register(.timer, timerPrintAndHangHandler);
            interrupts.handler.register(.keyboard, kbdRawPrintHandler);

            StiAndHalt();
        },

        .exp16_kbd_hang_blocks_timer => {
            try interrupts.setup(allocator, .{ .aeoi = true });

            try drivers.pit.init(100);
            try drivers.ps2.init();
            try drivers.keyboard.init(allocator);

            interrupts.handler.register(.timer, timerPrintHandler);
            interrupts.handler.register(.keyboard, kbdRawAndHangHandler);

            StiAndHalt();
        },

        .exp17_kbd_sti_hang_allows_timer => {
            try interrupts.setup(allocator, .{ .aeoi = true });

            try drivers.pit.init(100);
            try drivers.ps2.init();
            try drivers.keyboard.init(allocator);

            interrupts.handler.register(.timer, timerPrintHandler);
            interrupts.handler.register(.keyboard, kbdRawStiAndHangHandler);

            StiAndHalt();
        },

        .exp18_trap_timer_hang_blocks_kbd => {
            try interrupts.setup(allocator, .{ .aeoi = false, .force_trap = true, .should_send_eoi = false });

            try drivers.pit.init(100);
            try drivers.ps2.init();
            try drivers.keyboard.init(allocator);

            interrupts.handler.register(.timer, timerPrintAndHangHandler);
            interrupts.handler.register(.keyboard, kbdRawEoiHandler);

            StiAndHalt();
        },

        .exp19_trap_kbd_hang_allows_timer => {
            try interrupts.setup(allocator, .{ .aeoi = false, .force_trap = true, .should_send_eoi = false });

            try drivers.pit.init(100);
            try drivers.ps2.init();
            try drivers.keyboard.init(allocator);

            interrupts.handler.register(.timer, timerPrintEoiHandler);
            interrupts.handler.register(.keyboard, kbdRawAndHangHandler);

            StiAndHalt();
        },

        .exp20_delayed_irq_latch => {
            try interrupts.setup(allocator, .{ .aeoi = true });

            try drivers.pit.init(100);
            try drivers.ps2.init();
            try drivers.keyboard.init(allocator);

            interrupts.handler.register(.timer, timerMaskAndDelayHandler);
            interrupts.handler.register(.keyboard, kbdRawAndHangHandler);

            StiAndHalt();
        },
    }
}

fn StiAndHalt() noreturn {
    asm volatile ("sti");
    while (true) {
        asm volatile ("");
    }
}

fn timerIncPrintEndless() noreturn {
    var val: u32 = 0;
    const w = printer.getWriter();
    while (true) : (val = global_ticks.fetchAdd(1, .monotonic)) {
        w.print("{d} ", .{val}) catch {};
    }
}

const NESTED_LIMIT: u32 = 15;

var global_ticks = std.atomic.Value(u32).init(0);

fn timerPrintHandler(_: *interrupts.Context) void {
    const val = global_ticks.fetchAdd(1, .monotonic) +% 1;
    printer.getWriter().print("{d} ", .{val}) catch {};
}

fn timerZeroHandler(_: *interrupts.Context) void {
    global_ticks.store(0, .monotonic);
}

fn timerPrintEoiHandler(ctx: *interrupts.Context) void {
    timerPrintHandler(ctx);
    sendEoiToTimer();
}

fn sendEoiToTimer() void {
    if (interrupts.InterruptVector.timer.toPicIrq()) |irq| {
        interrupts.pic.sendEOI(@backingInt(irq));
    }
}

fn timerNestedOverflowHandler(ctx: *interrupts.Context) void {
    timerPrintEoiHandler(ctx);
    StiAndHalt();
}

fn timerNestedLimitIntHandler(_: *interrupts.Context) void {
    const val = global_ticks.fetchAdd(1, .monotonic) +% 1;
    printer.getWriter().print("{d} ", .{val}) catch {};
    if (val < NESTED_LIMIT) {
        sendEoiToTimer();
        asm volatile ("sti");
    }
    while (true) {
        asm volatile ("");
    }
}

fn timerNestedLimitTrapHandler(_: *interrupts.Context) void {
    const val = global_ticks.fetchAdd(1, .monotonic) +% 1;
    printer.getWriter().print("{d} ", .{val}) catch {};
    if (val < NESTED_LIMIT) {
        sendEoiToTimer();
    }
    while (true) {
        asm volatile ("");
    }
}

fn timerNestedLimitAeoiHandler(_: *interrupts.Context) void {
    const val = global_ticks.fetchAdd(1, .monotonic) +% 1;
    printer.getWriter().print("{d} ", .{val}) catch {};
    if (val < NESTED_LIMIT) {
        asm volatile ("sti");
    }
    while (true) {
        asm volatile ("");
    }
}

fn kbdRawPrintHandler(_: *interrupts.Context) void {
    const scancode = drivers.ps2.readData() catch return;
    printer.getWriter().print("[0x{x:0>2}] ", .{scancode}) catch {};
}

fn timerPrintAndHangHandler(ctx: *interrupts.Context) void {
    timerPrintHandler(ctx);
    while (true) {
        asm volatile ("");
    }
}

fn kbdRawAndHangHandler(ctx: *interrupts.Context) void {
    kbdRawPrintHandler(ctx);
    while (true) {
        asm volatile ("");
    }
}

fn kbdRawStiAndHangHandler(ctx: *interrupts.Context) void {
    kbdRawPrintHandler(ctx);
    StiAndHalt();
}

fn kbdRawEoiHandler(ctx: *interrupts.Context) void {
    kbdRawPrintHandler(ctx);
    if (interrupts.InterruptVector.keyboard.toPicIrq()) |irq| {
        interrupts.pic.sendEOI(@backingInt(irq));
    }
}

fn delay() void {
    const w = printer.getWriter();
    for (0..10) |i| {
        for (0..10_000_000) |_| {
            drivers.io.outb(0x80, 0x80);
        }
        w.print("{d} ", .{i}) catch {};
    }
    w.print("\n", .{}) catch {};
}

fn timerMaskAndDelayHandler(_: *interrupts.Context) void {
    interrupts.pic.mask(.timer);
    delay();
    asm volatile ("sti");
    delay();
}
