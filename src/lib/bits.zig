const std = @import("std");

pub fn makeToByte(comptime Self: type) fn (Self) u8 {
    comptime std.debug.assert(BackingInt(Self) == u8);
    return makeToInt(Self);
}

pub fn makeToU16(comptime Self: type) fn (Self) u16 {
    comptime std.debug.assert(BackingInt(Self) == u16);
    return makeToInt(Self);
}

pub fn makeToU32(comptime Self: type) fn (Self) u32 {
    comptime std.debug.assert(BackingInt(Self) == u32);
    return makeToInt(Self);
}

fn makeToInt(comptime Self: type) fn (Self) BackingInt(Self) {
    const Int = BackingInt(Self);
    return switch (@typeInfo(Self)) {
        .@"struct", .@"enum" => struct {
            fn toInt(self: Self) Int {
                return @backingInt(self);
            }
        }.toInt,
        else => unreachable,
    };
}

fn BackingInt(comptime T: type) type {
    const Int = switch (@typeInfo(T)) {
        .@"struct" => |s| blk: {
            if (s.layout != .@"packed") {
                @compileError(@typeName(T) ++ " must be a packed struct");
            }
            break :blk s.backing_integer orelse {
                @compileError(@typeName(T) ++ " must specify an explicit backing integer, e.g. packed struct(u8)");
            };
        },
        .@"enum" => |e| e.tag_type,

        else => @compileError("Expected a packed struct or enum, got " ++ @typeName(T)),
    };

    switch (Int) {
        u8, u16, u32 => return Int,
        else => @compileError(@typeName(T) ++ " backing integer must be u8, u16 or u32, got " ++ @typeName(Int)),
    }
}
