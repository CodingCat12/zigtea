const std = @import("std");
const posix = std.posix;

pub fn enableRawMode(handle: posix.fd_t) !RawTerm {
    const original_termios = try posix.tcgetattr(handle);

    var termios = original_termios;

    termios.iflag.BRKINT = false;
    termios.iflag.ICRNL = false;
    termios.iflag.INPCK = false;
    termios.iflag.ISTRIP = false;
    termios.iflag.IXON = false;

    // termios.oflag.OPOST = false;

    termios.lflag.ECHO = false;
    termios.lflag.ICANON = false;
    termios.lflag.IEXTEN = false;
    termios.lflag.ISIG = false;

    termios.cflag.CSIZE = .CS8;

    termios.cc[@intFromEnum(posix.V.MIN)] = 1;
    termios.cc[@intFromEnum(posix.V.TIME)] = 0;

    // apply changes
    try posix.tcsetattr(handle, .FLUSH, termios);

    return RawTerm{
        .context = original_termios,
        .handle = handle,
    };
}

pub const RawTerm = struct {
    context: posix.termios,
    handle: std.fs.File.Handle,

    const Self = @This();

    pub fn disableRawMode(self: *Self) !void {
        try posix.tcsetattr(self.handle, .FLUSH, self.context);
    }
};

pub fn getCursorPosition() !struct { u16, u16 } {
    const stdout = std.io.getStdOut();
    const stdin = std.io.getStdIn();

    try stdout.writeAll("\x1b[6n");

    var buffer: [64]u8 = undefined;

    const len = try stdin.read(&buffer);
    const cursor_position_start = std.mem.indexOf(u8, buffer[0..len], &[_]u8{0x1b});
    if (cursor_position_start == null) {
        return error.NoESCFound;
    }

    const cursor_position = buffer[cursor_position_start.? + 2 .. len - 1];
    var parts = std.mem.splitScalar(u8, cursor_position, ';');

    const row_str = parts.next() orelse return error.ParseFailed;
    const col_str = parts.next() orelse return error.ParseFailed;

    const row = try std.fmt.parseInt(u16, row_str, 10);
    const col = try std.fmt.parseInt(u16, col_str, 10);

    return .{ row, col };
}

pub const KeyCode = union(enum) {
    char: u8,
    up_arrow,
    down_arrow,
    left_arrow,
    right_arrow,
    backspace,
    enter,
    tab,
    f: u8,
    esc,
    home,
    end,

};

pub fn parseKeyCode(buffer: []u8, bytes_read: usize) ?KeyCode {
    if (bytes_read == 0) return null;
    return switch (buffer[0]) {
        '\x1B' => if (bytes_read == 1) null else switch (buffer[1]) {
            '[', 'O' => if (bytes_read == 2) null else switch (buffer[2]) {
                'D' => .left_arrow,
                'C' => .right_arrow,
                'A' => .up_arrow,
                'B' => .down_arrow,
                'H' => .home,
                'F' => .end,
                'P'...'S' => |val| .{ .f = 1 + val - 'P' },
                else => null,
            },
            '\x1B' => .esc,
            else => null,
        },
        '\r' => .enter,
        '\t' => .tab,
        '\x7F' => .backspace,
        else => |char| .{ .char = char },
    };
}
