pub const pic = @import("pic.zig");
pub const handler = @import("handler.zig");

pub const Context = @import("context.zig").Context;
pub const InterruptVector = @import("interruptVector.zig").InterruptVector;

const std = @import("std");
const idt = @import("idt.zig");

pub fn setup(allocator: std.mem.Allocator, code_selector: u16) !void {
    try handler.init(allocator);
    try idt.init(allocator, code_selector);
    pic.init(.{ .aeoi = true });
}
