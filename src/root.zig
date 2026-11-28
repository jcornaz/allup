const builtin = @import("builtin");

const std = @import("std");
const log = std.log.scoped(.root);
const http = std.http;
const Io = std.Io;
const Clock = Io.Clock;

pub const Endpoint = struct {
    name: []const u8,
    url: []const u8,
    timeout: u32 = 5_000,
    max_redirects: u8 = 3,
};

pub const ProbeResult = struct {
    name: []const u8,
    duration: Io.Duration,
    status: Status,
};

pub const Status = union(enum) {
    up,
    timeout,
    @"unreachable",
    too_many_redirects,
    unexpected_status: http.Status,
    invalid_uri,
};

pub const ProbeError = std.Io.ConcurrentError || std.Io.Cancelable || std.mem.Allocator.Error;

pub fn probe(client: *http.Client, endpoint: Endpoint) ProbeError!ProbeResult {
    const uri = std.Uri.parse(endpoint.url) catch return .{
        .name = endpoint.name,
        .duration = .zero,
        .status = .invalid_uri,
    };
    const io = client.io;
    const clock: Clock = .awake;

    const TimeoutOrResponse = union(enum) {
        timeout: std.Io.Cancelable!void,
        status: ProbeError!Status,
    };
    var select_buf: [2]TimeoutOrResponse = undefined;
    var select: Io.Select(TimeoutOrResponse) = .init(io, &select_buf);
    defer select.cancelDiscard();

    try select.concurrent(.timeout, Io.Timeout.sleep, .{ Io.Timeout{
        .duration = .{
            .raw = .fromMilliseconds(endpoint.timeout),
            .clock = clock,
        },
    }, io });

    const started = clock.now(io);
    try select.concurrent(.status, doProbe, .{ client, uri, endpoint.max_redirects });

    const res = try select.await();
    const duration = started.durationTo(clock.now(io));

    return .{
        .name = endpoint.name,
        .duration = duration,
        .status = switch (res) {
            .timeout => .timeout,
            .status => |s| try s,
        },
    };
}

fn doProbe(client: *http.Client, uri: std.Uri, max_redirect: u16) !Status {
    log.debug("GET {f}", .{uri});
    var req = client.request(.GET, uri, .{
        .redirect_behavior = .init(max_redirect),
    }) catch |err| {
        switch (err) {
            error.OutOfMemory, error.Canceled => |e| return e,
            error.Timeout => return .timeout,
            else => return .@"unreachable",
        }
    };
    defer req.deinit();
    req.sendBodiless() catch return .@"unreachable";
    var redirect_buf: [1024]u8 = undefined;
    const resp = req.receiveHead(&redirect_buf) catch |err| {
        switch (err) {
            error.OutOfMemory, error.Canceled => |e| return e,
            error.Timeout => return .timeout,
            else => return .@"unreachable",
        }
    };
    log.debug("GET {f} = {t}", .{ uri, resp.head.status });

    // Work around https://codeberg.org/ziglang/zig/issues/36830
    if (resp.head.status == .no_content and resp.request.response_content_length == null) {
        resp.request.response_content_length = 0;
    }

    const status: Status = switch (resp.head.status.class()) {
        .success => .up,
        .redirect => .too_many_redirects,
        .informational, .server_error, .client_error => .{ .unexpected_status = resp.head.status },
    };
    return status;
}

comptime {
    if (builtin.is_test) {
        _ = std.testing.refAllDecls(@This());
    }
}
