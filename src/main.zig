const std = @import("std");
const zigtea = @import("zigteaforreal_lib");

pub fn main() !void {
    try zigtea.runApp(DataViewer{});
}

const DataViewer = struct {
    data: ?[]const u8 = null,

    pub const Command = union(enum) {
        fetch: []const u8,
        clearAfter: u64,
        quit,

        pub fn exec(self: Command) ?Message {
            switch (self) {
                .fetch => |url| {
                    var client = std.http.Client{
                        .allocator = std.heap.page_allocator,
                    };
                    var response_body = std.ArrayList(u8).init(std.heap.page_allocator);
                    defer client.deinit();
                    _ = client.fetch(.{
                        .method = .GET,
                        .location = .{ .url = url },
                        .response_storage = .{ .dynamic = &response_body },
                    }) catch {};
                    return .{ .dataFetched = response_body };
                },
                .clearAfter => |nanoSecs| {
                    std.Thread.sleep(nanoSecs);
                    return .clearData;
                },
                else => {},
            }

            return null;
        }
    };

    pub const Message = union(enum) {
        keyCode: zigtea.KeyCode,
        dataFetched: std.ArrayList(u8),
        clearData,
    };

    pub fn update(self: *DataViewer, message: Message) ?Command {
        switch (message) {
            .dataFetched => |data| self.data = data.items,
            .clearData => self.data = null,
            .keyCode => |code| switch (code) {
                .enter => return .{ .fetch = "https://httpbin.org/get" },
                .char => |ch| switch (ch) {
                    ' ' => return .{ .clearAfter = std.time.ms_per_s * 1 },
                    'q' => return .quit,
                    else => {},
                },
                else => {},
            },
        }

        return null;
    }

    pub fn view(self: *const DataViewer, writer: anytype) !void {
        try writer.writeAll(self.data orelse return);
    }
};

const Model = struct {
    choices: [3][]const u8,
    cursor: usize,
    selected: std.AutoHashMap(usize, void),

    pub fn update(self: *Model, message: zigtea.BuiltinMessage) ?zigtea.BuiltinMessage {
        switch (message) {
            .keyCode => |code| switch (code) {
                .up_arrow => self.cursor -|= 1,
                .down_arrow => self.cursor = @min(3, self.cursor + 1),
                .enter => if (!self.selected.remove(self.cursor)) {
                    _ = self.selected.put(self.cursor, {}) catch {};
                },
                .char => |ch| if (ch == 'q') return .quit,
                else => {},
            },
            else => {},
        }

        return null;
    }

    pub fn view(self: *const Model, writer: anytype) !void {
        try writer.writeAll("What should we buy at the market?\n\n");
        for (self.choices, 0..) |choice, i| {
            const cursor = if (self.cursor == i) ">" else " ";
            const checked = if (self.selected.contains(i)) "x" else " ";

            try writer.print("{s} [{s}] {s}\n", .{ cursor, checked, choice });
        }
        try writer.writeAll("\nPress q to quit.\n");
    }
};

const Counter = struct {
    value: u8 = 0,

    pub const Message = union(enum) {
        keyCode: zigtea.KeyCode,
        quit,
    };

    pub fn update(self: *Counter, message: Message) ?Message {
        switch (message) {
            .keyCode => |code| switch (code) {
                .up_arrow => self.value = self.value +% 1,
                .down_arrow => self.value = self.value -% 1,
                .char => |ch| if (ch == 'q') return .quit,
                else => {},
            },
            else => {},
        }

        return null;
    }

    pub fn view(self: *const Counter, writer: anytype) !void {
        try std.fmt.format(writer, "Value: {}\n", .{self.value});
        try std.fmt.format(writer, "Controls:\n\tuse up to increment and down to decrement,\n\tuse q to quit", .{});
    }
};
