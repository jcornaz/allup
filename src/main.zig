const builtin = @import("builtin");

const std = @import("std");
const http = std.http;
const log = std.log.scoped(.main);
const Io = std.Io;
const Writer = Io.Writer;
const Progress = std.Progress;

const allup = @import("allup");
const Endpoint = allup.Endpoint;
const ProbeError = allup.ProbeError;
const ProbeResult = allup.ProbeResult;

const toml = @import("toml");

pub const Config = struct {
    endpoints: []const Endpoint,
};

pub fn main(init: std.process.Init) !u8 {
    const gpa = init.gpa;
    const io = init.io;

    var argIter = try init.minimal.args.iterateAllocator(gpa);
    _ = argIter.next();

    const file_path = if (argIter.next()) |file| file else blk: {
        break :blk init.environ_map.get("ALLUP_FILE") orelse {
            const msg = "Usage: allup <CONFIG_FILE>\n";
            var stderr_buf: [msg.len]u8 = undefined;
            var stderr_writer = Io.File.stderr().writer(io, &stderr_buf);
            const stderr = &stderr_writer.interface;
            try stderr.print(msg, .{});
            try stderr.flush();
            return 1;
        };
    };

    const config = config: {
        var parser = toml.Parser(Config).init(gpa);
        defer parser.deinit();
        break :config try parser.parseFile(io, file_path);
    };
    defer config.deinit();

    const root_progress = Progress.start(io, .{
        .root_name = "sending probes...",
        .estimated_total_items = config.value.endpoints.len,
    });
    defer root_progress.end();

    const endpoints = config.value.endpoints;
    for (endpoints) |endpoint| {
        _ = std.Uri.parse(endpoint.url) catch {
            log.err("invalid url: '{s}'", .{endpoint.url});
        };
    }

    var http_client: http.Client = .{
        .allocator = gpa,
        .io = io,
    };
    defer http_client.deinit();

    var group: Io.Group = .init;
    defer group.cancel(io);

    const results = try gpa.alloc(ProbeError!ProbeResult, endpoints.len);
    defer gpa.free(results);

    for (endpoints, results) |endpoint, *res| {
        group.async(io, probe, .{ &http_client, root_progress, endpoint, res });
    }

    try group.await(io);
    root_progress.end();

    var stdout_buf: [1024]u8 = undefined;
    var stdout_writer = Io.File.stdout().writer(io, &stdout_buf);
    const stdout = &stdout_writer.interface;
    try display(stdout, endpoints, results, try Io.File.isTty(Io.File.stdout(), io));
    try stdout.flush();

    return 0;
}

fn probe(client: *http.Client, parent_progress: Progress.Node, endpoint: Endpoint, out: *ProbeError!ProbeResult) void {
    const pg = parent_progress.start(endpoint.name, 0);
    defer pg.end();
    out.* = allup.probe(client, endpoint);
}

fn display(out: *Writer, endpoints: []const Endpoint, results: []const ProbeError!ProbeResult, color: bool) !void {
    var left_pad: usize = 0;
    for (endpoints) |e| left_pad = @max(left_pad, e.name.len);
    left_pad += 2;
    for (endpoints, results) |endpoint, result| {
        const res = try result;
        if (color) {
            if (res.status == .up) {
                try out.print("\x1b[1;32m", .{});
            } else {
                try out.print("\x1b[1;31m", .{});
            }
        }
        try out.print("{s}:", .{endpoint.name});
        try out.splatByteAll(' ', left_pad - endpoint.name.len);
        switch (res.status) {
            .up => try out.print("up ({f})", .{res.duration}),
            .@"unreachable" => try out.print("unreachable", .{}),
            .invalid_uri => try out.print("invalid uri ('{s}')", .{endpoint.url}),
            .timeout => try out.print("timeout ({f})", .{Io.Duration.fromMilliseconds(endpoint.timeout)}),
            .too_many_redirects => try out.print("too many redirects ({d}+)", .{endpoint.max_redirects + 1}),
            .unexpected_status => |code| {
                try out.print("{d}", .{code});
                if (code.phrase()) |p| try out.print(" ({s})", .{p});
            },
        }
        if (color) try out.print("\x1b[0m", .{});
        try out.print("\n", .{});
    }
}

comptime {
    if (builtin.is_test) {
        _ = std.testing.refAllDecls(@This());
    }
}
