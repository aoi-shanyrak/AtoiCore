const std = @import("std");
const pic = @import("pic.zig");
const panic = @import("panic");

const Context = @import("context.zig").Context;
const InterruptVector = @import("interruptVector.zig").InterruptVector;

pub const HandlerFn = *const fn (ctx: *Context) void;

pub const HandlerTable = struct {
    entries: [InterruptVector.num_vectors]?HandlerFn,

    fn init(allocator: std.mem.Allocator) !*HandlerTable {
        const self = try allocator.create(HandlerTable);
        @memset(&self.entries, null);
        return self;
    }

    pub fn register(self: *HandlerTable, vec: InterruptVector, handler: HandlerFn) void {
        self.entries[@backingInt(vec)] = handler;
    }

    pub fn get(self: *HandlerTable, vec: InterruptVector) ?HandlerFn {
        return self.entries[@backingInt(vec)];
    }
};

var table: ?*HandlerTable = null;

pub fn init(alloc: std.mem.Allocator) !void {
    table = try HandlerTable.init(alloc);
}

pub fn register(vec: InterruptVector, handler: HandlerFn) void {
    if (table) |t| {
        t.register(vec, handler);
    }
}

export fn universal_handler(ctx: *Context) callconv(.c) void {
    const vec: u8 = @truncate(ctx.vector);
    const vector: InterruptVector = @fromBackingInt(@intCast(vec));

    if (vector.toPicIrq()) |irq| {
        if (pic.isSpurious(irq)) return;
    }
    if (table) |t| {
        if (t.get(vector)) |handler| {
            handler(ctx);
            if (vector.toPicIrq()) |irq| {
                pic.sendEOI(@backingInt(irq));
            }
            return;
        }
    }
    @call(.never_inline, onUnhandledInterrupt, .{ vector, ctx });
}

fn onUnhandledInterrupt(vector: InterruptVector, ctx: *Context) void {
    @branchHint(.cold);
    const vec = @backingInt(vector);
    if (panic.beginPanic()) |w| {
        var name_buf: [4]u8 = undefined;
        const int_name = vector.mnemonic() orelse
            (std.fmt.bufPrint(&name_buf, "#{d}", .{vec}) catch "ERR");

        w.print(
            \\unhandled interrupt {s} at 0x{x:0>4}:0x{x:0>8}
            \\
            \\{f}
        , .{
            int_name,
            ctx.cs,
            ctx.eip,
            ctx,
        }) catch {};
    }
    panic.halt();
}
