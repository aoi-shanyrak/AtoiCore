const std = @import("std");

const Selectors = enum(u16) {
    kernel_code = 0x08,
    kernel_data = 0x10,
    user_code = 0x18 + 3,
    user_data = 0x20 + 3,
    tss = 0x28,
};

const Descriptor = packed struct(u64) {
    limit_low: u16,
    base_low: u16,
    base_mid: u8,
    access: Access,
    limit_high: u4,
    flags: Flags,
    base_high: u8,

    const Access = packed struct(u8) {
        type: packed union { code_data: packed struct(u4) {
            accessed: bool = false,
            rw: bool,
            dc: bool = false,
            executable: bool,
        }, system: enum(u4) {
            tss_availble_32 = 0x09,
        } },
        descriptor_type: enum(u1) {
            code_data = 1,
            system = 0,
        },
        dpl: u2,
        present: bool = true,
    };

    const Flags = packed struct(u4) {
        avl: u1 = 0, // TODO: 20 bit
        long_mode: bool = false,
        db: enum(u1) {
            bit_32 = 1,
            bit_16_or_tss = 0,
        },
        granularity: enum(u1) {
            bytes = 0,
            pages_4kb = 1,
        },
    };

    pub fn nullDesc() Descriptor {
        return @bitCast(@as(u64, 0));
    }

    pub fn flatSegment(dpl: u2, executable: bool) Descriptor {
        return .{
            .limit_low = 0xFFFF,
            .base_low = 0,
            .base_mid = 0,
            .access = .{
                .type = .{
                    .code_data = .{
                        .rw = true,
                        .executable = executable,
                    },
                },
                .descriptor_type = .code_data,
                .dpl = dpl,
            },
            .limit_high = 0xF,
            .flags = .{
                .db = .bit_32,
                .granularity = .pages_4kb,
            },
            .base_high = 0,
        };
    }

    pub fn tssSegment(base: u32, limit: u20) Descriptor {
        return .{
            .limit_low = @truncate(limit),
            .base_low = @truncate(base),
            .base_mid = @truncate(base >> 16),
            .access = .{
                .type = .{
                    .system = .tss_availble_32,
                },
                .descriptor_type = .system,
                .dpl = 0,
            },
            .limit_high = @truncate(limit >> 16),
            .flags = .{
                .db = .bit_16_or_tss,
                .granularity = .bytes,
            },
            .base_high = @truncate(base >> 24),
        };
    }
};

const Gdtr = packed struct {
    limit: u16,
    base: u32,
};

comptime {
    std.debug.assert(@bitSizeOf(Descriptor) == 64);
    std.debug.assert(@sizeOf(Descriptor) == 8);
    std.debug.assert(@sizeOf(Gdtr) == 6);
}
