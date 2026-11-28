const std = @import("std");

const allup = @import("allup");
const toml = @import("toml");

pub fn main(init: std.process.Init) !u8 {
    var argIter = try init.minimal.args.iterateAllocator(init.gpa);
    _ = argIter.next();

    const file_path = if (argIter.next()) |file| file else {
        return error.MissingArgument;
    };

    const config = config: {
        var parser = toml.Parser(allup.Config).init(init.gpa);
        defer parser.deinit();
        break :config try parser.parseFile(init.io, file_path);
    };
    defer config.deinit();

    for (config.value.endpoints) |endpoint| {
        std.debug.print("{s}: {s}\n", .{ endpoint.name, endpoint.url });
    }

    return 0;
}
