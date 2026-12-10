// SPDX-License-Identifier: MIT OR Apache-2.0
const std = @import("std");

pub fn build(b: *std.Build) void {
    const target = b.standardTargetOptions(.{});
    const optimize = b.standardOptimizeOption(.{});

    // The library: a single file with no dependencies. Consumers add this package to
    // their build.zig.zon and do  exe.root_module.addImport("emt", dep.module("emt")).
    const mod = b.addModule("emt", .{
        .root_source_file = b.path("src/emt.zig"),
        .target = target,
    });

    // The command-line tool (uses libc for I/O).
    const exe = b.addExecutable(.{
        .name = "emt",
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/main.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
            .imports = &.{.{ .name = "emt", .module = mod }},
        }),
    });
    b.installArtifact(exe);

    // The test suite reads ../../vectors/vectors.json (or $EMT_VECTORS) at run time,
    // through libc, so it must be run from this directory.
    const tests = b.addTest(.{
        .root_module = b.createModule(.{
            .root_source_file = b.path("src/tests.zig"),
            .target = target,
            .optimize = optimize,
            .link_libc = true,
        }),
    });
    const run_tests = b.addRunArtifact(tests);
    run_tests.setCwd(b.path("."));
    const test_step = b.step("test", "Run the test suite against the shared vectors");
    test_step.dependOn(&run_tests.step);
}
