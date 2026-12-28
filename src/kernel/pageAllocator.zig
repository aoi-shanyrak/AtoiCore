const PAGE_SIZE: u32 = 4096;
const ARENA_START: u32 = 0x400000;
const ARENA_END: u32 = 0x40000000;

const FIRST_FRAME_INDEX: usize = ARENA_START / PAGE_SIZE;
const FRAME_COUNT: usize = ARENA_END / PAGE_SIZE;
const BITMAP_BYTES: usize = FRAME_COUNT / 8;

pub const Allocator = struct {
    used: [BITMAP_BYTES]u8 = undefined,
    next_hint: usize = FIRST_FRAME_INDEX,
    free_pages: usize = 0,

    pub const Error = error{
        OutOfMemory,
        InvalidFrame,
        FrameAlreadyFree,
    };

    pub fn init(self: *Allocator) void {
        @memset(&self.used, 0xff);
        for (FIRST_FRAME_INDEX..FRAME_COUNT) |index| {
            self.setUsed(index, false);
        }
        self.next_hint = FIRST_FRAME_INDEX;
        self.free_pages = FRAME_COUNT - FIRST_FRAME_INDEX;
    }

    pub fn allocFrame(self: *Allocator) Error!u32 {
        if (self.free_pages == 0) return error.OutOfMemory;

        var index = self.next_hint;
        while (index < FRAME_COUNT) : (index += 1) {
            if (!self.isUsed(index)) return self.claim(index);
        }
        index = FIRST_FRAME_INDEX;
        while (index < self.next_hint) : (index += 1) {
            if (!self.isUsed(index)) return self.claim(index);
        }
        unreachable;
    }

    pub fn freeFrame(self: *Allocator, frame: u32) Error!void {
        if (frame < ARENA_START or frame >= ARENA_END or frame % PAGE_SIZE != 0) {
            return error.InvalidFrame;
        }
        const index: usize = frame / PAGE_SIZE;
        if (!self.isUsed(index)) return error.FrameAlreadyFree;

        self.setUsed(index, false);
        self.free_pages += 1;
        if (index < self.next_hint) self.next_hint = index;
    }

    fn claim(self: *Allocator, index: usize) u32 {
        self.setUsed(index, true);
        self.free_pages -= 1;
        self.next_hint = if (index + 1 == FRAME_COUNT) FIRST_FRAME_INDEX else index + 1;
        return .{ .base = @intCast(index * PAGE_SIZE) };
    }

    fn isUsed(self: *const Allocator, index: usize) bool {
        const mask = @as(u8, 1) << @intCast(index % 8);
        return (self.used[index / 8] & mask) != 0;
    }

    fn setUsed(self: *Allocator, index: usize, used: bool) void {
        const mask = @as(u8, 1) << @intCast(index % 8);
        if (used) {
            self.used[index / 8] |= mask;
        } else {
            self.used[index / 8] &= ~mask;
        }
    }
};
