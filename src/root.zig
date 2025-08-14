const std = @import("std");
const term = @import("term.zig");

pub const KeyCode = term.KeyCode;

pub const BuiltinMessage = union(enum) {
    keyCode: KeyCode,
};

pub const BuiltinCommand = union(enum) {
    quit,
};

pub fn runApp(app: anytype) !void {
    const stdout = std.io.getStdOut().writer();
    const stdin = std.io.getStdIn().reader();

    const allocator = std.heap.page_allocator;

    var rawterm = try term.enableRawMode(stdin.handle);
    defer rawterm.disableRawMode() catch {};

    const Model = @TypeOf(app);
    const Message = if (@hasDecl(Model, "Message")) Model.Message else BuiltinMessage;
    const Command = if (@hasDecl(Model, "Command")) Model.Command else BuiltinCommand;

    var appMut = app;

    var input_buffer: [16]u8 = undefined;

    const original_cursor_position = try term.getCursorPosition();

    var messages = std.fifo.LinearFifo(Message, .Dynamic).init(allocator);
    main_loop: while (true) {
        try stdout.print("\x1b[{};{}H", original_cursor_position);
        try stdout.writeAll("\x1b[K\x1b[J");

        try appMut.view(stdout);

        const n = try stdin.read(&input_buffer);
        const key_code = term.parseKeyCode(&input_buffer, n) orelse continue;

        if (@hasField(Message, "keyCode")) {
            try messages.writeItem(.{ .keyCode = key_code });
        }

        while (messages.readItem()) |message| {
            if (appMut.update(message)) |command| {
                if (@hasField(Command, "quit")) {
                    if (command == .quit) {
                        break :main_loop;
                    }
                }

                const new_msg = command.exec() orelse continue;
                try messages.writeItem(new_msg);
            }
        }
    }
}
