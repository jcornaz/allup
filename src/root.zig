const builtin = @import("builtin");
const std = @import("std");

pub const Config = struct {
    endpoints: []const Endpoint,
};

pub const Endpoint = struct {
    name: []const u8,
    url: []const u8,
    timeout: u32 = 5_000,
    max_redirect: u8 = 3,
};

pub const ProbeResult = struct {
    endpoint_name: []const u8,
    duration: u128,
    @"error": Error,
};

pub const Error = error{
    /// Did not respond fast enough
    timeout,
    /// Returned 404
    not_found,
    /// Returned 4xx (but not 404)
    client_error,
    /// Returned 5xx
    server_error,
    /// Returned a redirect too many times
    too_many_redirects,
    /// Failed to contact the endpoint
    network_error,
};

comptime {
    if (builtin.is_test) {
        _ = std.testing.refAllDecls(@This());
    }
}
