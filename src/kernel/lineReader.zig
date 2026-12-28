const std = @import("std");
const keyboard = @import("drivers").keyboard;

const MAX_LINE_LEN = 256;
const BACKSPACE = '\x08';

pub const LineReader = struct {
    buf: [MAX_LINE_LEN]u8 = undefined,
    len: usize = 0,
    writer: *std.Io.Writer,

    pub fn init(allocator: std.mem.Allocator, writer: *std.Io.Writer) !*LineReader {
        const self = try allocator.create(LineReader);
        self.* = .{ .writer = writer };
        return self;
    }

    pub fn readLine(self: *LineReader, prompt: []const u8) []const u8 {
        self.len = 0;
        self.write(prompt);

        while (true) {
            const event = waitKeyPress();
            if (self.processKey(event, prompt)) {
                return self.finishLine();
            }
        }
    }

    fn waitKeyPress() keyboard.KeyEvent {
        while (true) {
            const event = keyboard.pollEvent() orelse {
                asm volatile ("hlt");
                continue;
            };
            if (event.pressed) return event;
        }
    }

    fn processKey(self: *LineReader, event: keyboard.KeyEvent, prompt: []const u8) bool {
        if (event.modifiers.ctrl) {
            self.processCtrlKey(event.key, prompt);
            return false;
        }

        switch (event.key) {
            .enter, .kp_enter => return true,
            .backspace => self.deleteLastChar(),
            else => {
                if (event.char) |ch| {
                    self.appendChar(ch);
                }
            },
        }
        return false;
    }

    fn processCtrlKey(self: *LineReader, key: keyboard.KeyCode, prompt: []const u8) void {
        switch (key) {
            .c => self.handleInterrupt(prompt),
            .u => self.clearLine(),
            else => {},
        }
    }

    fn clearLine(self: *LineReader) void {
        while (self.len > 0) {
            self.deleteLastChar();
        }
    }

    fn deleteLastChar(self: *LineReader) void {
        if (self.len == 0) return;
        self.len -= 1;
        self.writeByte(BACKSPACE);
    }

    fn handleInterrupt(self: *LineReader, prompt: []const u8) void {
        self.write("^C\n");
        self.len = 0;
        self.write(prompt);
    }

    fn appendChar(self: *LineReader, ch: u8) void {
        const has_space = self.len < self.buf.len - 1;
        if (!std.ascii.isPrint(ch) or !has_space) return;

        self.buf[self.len] = ch;
        self.len += 1;
        self.writeByte(ch);
    }

    fn finishLine(self: *LineReader) []const u8 {
        self.writeByte('\n');
        const result = self.buf[0..self.len];
        self.len = 0;
        return result;
    }

    fn write(self: *LineReader, text: []const u8) void {
        self.writer.writeAll(text) catch {};
    }

    fn writeByte(self: *LineReader, byte: u8) void {
        self.writer.writeByte(byte) catch {};
    }
};
