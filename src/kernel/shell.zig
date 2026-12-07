const std = @import("std");
const printer = @import("printer.zig");

const LineReader = @import("lineReader.zig").LineReader;

const PROMPT = "kernel > ";

const Command = struct {
    name: []const u8,
    description: []const u8,
    handler: *const fn (shell: *Shell, args: []const u8) void,
};

const COMMANDS = [_]Command{
    .{ .name = "help", .description = "Show available commands", .handler = Shell.cmdHelp },
    .{ .name = "clear", .description = "Clear the screen", .handler = Shell.cmdClear },
    .{ .name = "echo", .description = "Print text to screen", .handler = Shell.cmdEcho },
};

pub const Shell = struct {
    reader: *LineReader,
    writer: *std.Io.Writer,
    running: bool = true,

    pub fn init(allocator: std.mem.Allocator, writer: *std.Io.Writer) !Shell {
        return .{
            .reader = try LineReader.init(allocator, writer),
            .writer = writer,
        };
    }

    pub fn run(self: *Shell) void {
        self.print("Welcome to AtoiCore Shell. Type 'help' for commands.\n\n", .{});

        while (self.running) {
            const raw_line = self.reader.readLine(PROMPT);
            self.execute(raw_line);
        }
    }

    fn execute(self: *Shell, raw_line: []const u8) void {
        const line = std.mem.trim(u8, raw_line, " \t\r\n");
        if (line.len == 0) return;

        const space_idx = std.mem.indexOfScalar(u8, line, ' ');
        const cmd_name = if (space_idx) |idx| line[0..idx] else line;
        const args = if (space_idx) |idx| std.mem.trimStart(u8, line[idx + 1 ..], " ") else "";

        for (COMMANDS) |cmd| {
            if (std.mem.eql(u8, cmd_name, cmd.name)) {
                cmd.handler(self, args);
                return;
            }
        }

        self.print("Unknown command: '{s}'. Type 'help'.\n", .{cmd_name});
    }

    fn print(self: *Shell, comptime fmt: []const u8, args: anytype) void {
        self.writer.print(fmt, args) catch {};
    }

    fn cmdHelp(self: *Shell, _: []const u8) void {
        self.print("Available commands:\n", .{});
        for (COMMANDS) |cmd| {
            self.print("  {s:<10} - {s}\n", .{ cmd.name, cmd.description });
        }
    }

    fn cmdClear(_: *Shell, _: []const u8) void {
        printer.initPrinter();
    }

    fn cmdEcho(self: *Shell, args: []const u8) void {
        self.print("{s}\n", .{args});
    }

    fn cmdUptime(self: *Shell, _: []const u8) void {
        self.print("Kernel is running.\n", .{});
    }
};
