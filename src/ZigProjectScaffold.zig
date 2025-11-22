const std = @import("std");
const fs = std.fs;
const mem = std.mem;

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();
    const allocator = gpa.allocator();

    var cwd_buf: [std.fs.max_path_bytes]u8 = undefined;
    const cwd = try std.process.getCwd(&cwd_buf);
    const project_name = fs.path.basename(cwd);

    std.debug.print("Creating game project: {s}\n", .{project_name});

    try createDirectoryStructure();
    try createSourceFiles(allocator, project_name);
    try createBuildFile(allocator, project_name);

    const fingerprint_fixed = try fixFingerprint(allocator);
    if (!fingerprint_fixed) {
        std.debug.print("\n⚠ WARNING: Could not auto-fix fingerprint\n", .{});
        std.debug.print("Please run 'zig build' and update build.zig.zon with the suggested fingerprint value\n", .{});
    }

    const fetch_success = try fetchRaylib(allocator);
    if (!fetch_success) {
        std.debug.print("\n⚠ WARNING: Raylib fetch failed!\n", .{});
        std.debug.print("Please run this command manually in your project directory:\n", .{});
        std.debug.print("  zig fetch --save git+https://github.com/raylib-zig/raylib-zig#devel\n\n", .{});
    }

    std.debug.print("\n✓ Project '{s}' created successfully!\n", .{project_name});
    std.debug.print("\nNext steps:\n", .{});
    std.debug.print("  1. zig build run\n", .{});
    std.debug.print("  2. grab new fingerprint value\n", .{});
    std.debug.print("  3. update value in build.zig.zon\n", .{});
    std.debug.print("\nProject structure created:\n", .{});
    std.debug.print("  src/\n", .{});
    std.debug.print("    main.zig\n", .{});
    std.debug.print("    game.zig\n", .{});
    std.debug.print("    entities/\n", .{});
    std.debug.print("    systems/\n", .{});
    std.debug.print("  assets/\n", .{});
    std.debug.print("  build.zig\n", .{});
    std.debug.print("  build.zig.zon\n", .{});
}

fn createDirectoryStructure() !void {
    const cwd = fs.cwd();
    try cwd.makeDir("src");
    try cwd.makeDir("src/entities");
    try cwd.makeDir("src/systems");
    try cwd.makeDir("assets");

    std.debug.print("✓ Created directory structure\n", .{});
}

fn createSourceFiles(allocator: mem.Allocator, project_name: []const u8) !void {
    const cwd = fs.cwd();

    const main_content = try std.fmt.allocPrint(allocator,
        \\const std = @import("std");
        \\const rl = @import("raylib");
        \\const game = @import("game.zig");
        \\
        \\pub fn main() !void {{
        \\    rl.initWindow(800, 600, "{s}");
        \\    defer rl.closeWindow();
        \\    
        \\    rl.setTargetFPS(60);
        \\    
        \\    var gpa = std.heap.GeneralPurposeAllocator(.{{}}){{ }};
        \\    defer _ = gpa.deinit();
        \\    const allocator = gpa.allocator();
        \\    
        \\    var game_state = try game.GameState.init(allocator);
        \\    defer game_state.deinit();
        \\    
        \\    while (!rl.windowShouldClose()) {{
        \\        game_state.update();
        \\        
        \\        rl.beginDrawing();
        \\        defer rl.endDrawing();
        \\        
        \\        rl.clearBackground(rl.Color.ray_white);
        \\        game_state.render();
        \\    }}
        \\}}
        \\
    , .{project_name});
    defer allocator.free(main_content);

    const main_file = try cwd.createFile("src/main.zig", .{});
    defer main_file.close();
    try main_file.writeAll(main_content);
    const game_content =
        \\const std = @import("std");
        \\const rl = @import("raylib");
        \\
        \\pub const GameState = struct {
        \\    allocator: std.mem.Allocator,
        \\    frame_count: u32,
        \\    
        \\    pub fn init(allocator: std.mem.Allocator) !GameState {
        \\        return GameState{
        \\            .allocator = allocator,
        \\            .frame_count = 0,
        \\        };
        \\    }
        \\    
        \\    pub fn deinit(self: *GameState) void {
        \\        _ = self;
        \\        // Clean up game resources here
        \\    }
        \\    
        \\    pub fn update(self: *GameState) void {
        \\        self.frame_count += 1;
        \\        
        \\        // Update game logic here
        \\    }
        \\    
        \\    pub fn render(self: *GameState) void {
        \\        _ = self;
        \\        
        \\        // Render game here
        \\        rl.drawText("Welcome to your new game!", 200, 280, 20, rl.Color.dark_gray);
        \\        rl.drawFPS(10, 10);
        \\    }
        \\};
        \\
    ;

    const game_file = try cwd.createFile("src/game.zig", .{});
    defer game_file.close();
    try game_file.writeAll(game_content);

    std.debug.print("✓ Created source files\n", .{});
}

fn createBuildFile(allocator: mem.Allocator, project_name: []const u8) !void {
    const cwd = fs.cwd();
    const build_content = try std.fmt.allocPrint(allocator,
        \\const std = @import("std");
        \\
        \\pub fn build(b: *std.Build) void {{
        \\    const target = b.standardTargetOptions(.{{}});
        \\    const optimize = b.standardOptimizeOption(.{{}});
        \\
        \\    const exe = b.addExecutable(.{{
        \\        .name = "{s}",
        \\        .root_module = b.createModule(.{{
        \\            .root_source_file = b.path("src/main.zig"),
        \\            .target = target,
        \\            .optimize = optimize,
        \\        }}),
        \\    }});
        \\
        \\    // Add Raylib dependency
        \\    const raylib_dep = b.dependency("raylib_zig", .{{
        \\        .target = target,
        \\        .optimize = optimize,
        \\    }});
        \\
        \\    const raylib = raylib_dep.module("raylib");
        \\    const raylib_artifact = raylib_dep.artifact("raylib");
        \\
        \\    exe.linkLibrary(raylib_artifact);
        \\    exe.root_module.addImport("raylib", raylib);
        \\
        \\    b.installArtifact(exe);
        \\
        \\    const run_cmd = b.addRunArtifact(exe);
        \\    run_cmd.step.dependOn(b.getInstallStep());
        \\
        \\    if (b.args) |args| {{
        \\        run_cmd.addArgs(args);
        \\    }}
        \\
        \\    const run_step = b.step("run", "Run the app");
        \\    run_step.dependOn(&run_cmd.step);
        \\}}
        \\
    , .{project_name});
    defer allocator.free(build_content);

    const build_file = try cwd.createFile("build.zig", .{});
    defer build_file.close();
    try build_file.writeAll(build_content);

    const safe_name = try sanitizeProjectName(allocator, project_name);
    defer allocator.free(safe_name);

    const zon_content = try std.fmt.allocPrint(allocator,
        \\.{{
        \\    .name = .{s},
        \\    .version = "0.1.0",
        \\    .fingerprint = 0xf9eb20ad71d35ccb,
        \\    .dependencies = .{{
        \\    }},
        \\    .paths = .{{
        \\        "build.zig",
        \\        "build.zig.zon",
        \\        "src",
        \\    }},
        \\}}
        \\
    , .{safe_name});
    defer allocator.free(zon_content);

    const zon_file = try cwd.createFile("build.zig.zon", .{});
    defer zon_file.close();
    try zon_file.writeAll(zon_content);

    std.debug.print("✓ Created build files\n", .{});
}

fn fetchRaylib(allocator: mem.Allocator) !bool {
    std.debug.print("Fetching Raylib dependency...\n", .{});
    var child = std.process.Child.init(&[_][]const u8{ "zig", "fetch", "--save=raylib_zig", "git+https://github.com/raylib-zig/raylib-zig#devel" }, allocator);
    child.stdout_behavior = .Inherit;
    child.stderr_behavior = .Inherit;

    const result = child.spawnAndWait() catch |err| {
        std.debug.print("Warning: Failed to fetch Raylib automatically: {}\n", .{err});
        std.debug.print("You may need to run: zig fetch --save git+https://github.com/raylib-zig/raylib-zig#devel\n", .{});
        return false;
    };

    if (result != .Exited or result.Exited != 0) {
        std.debug.print("Warning: Fetch command failed. You may need to run it manually.\n", .{});
        return false;
    }

    std.debug.print("✓ Fetched Raylib\n", .{});
    return true;
}

fn sanitizeProjectName(allocator: mem.Allocator, name: []const u8) ![]u8 {
    var result = try allocator.alloc(u8, name.len);
    var i: usize = 0;

    for (name) |c| {
        if ((c >= 'a' and c <= 'z') or
            (c >= 'A' and c <= 'Z') or
            (c >= '0' and c <= '9') or
            c == '_')
        {
            result[i] = if (c >= 'A' and c <= 'Z') c + 32 else c;
            i += 1;
        } else if (c == ' ' or c == '-') {
            result[i] = '_';
            i += 1;
        }
    }

    if (i == 0) {
        allocator.free(result);
        return try allocator.dupe(u8, "game_project");
    }

    return allocator.realloc(result, i);
}
fn fixFingerprint(allocator: mem.Allocator) !bool {
    std.debug.print("Calculating project fingerprint...\n", .{});

    var child = std.process.Child.init(&[_][]const u8{ "zig", "build" }, allocator);

    child.stdout_behavior = .Ignore;
    child.stderr_behavior = .Pipe;

    child.spawn() catch |err| {
        std.debug.print("Warning: Could not spawn zig build: {}\n", .{err});
        return false;
    };

    if (child.stderr) |stderr_pipe| {
        const stderr_data = stderr_pipe.readToEndAlloc(allocator, 1024 * 1024) catch {
            _ = child.wait() catch {};
            return false;
        };
        defer allocator.free(stderr_data);

        _ = child.wait() catch {};

        if (mem.indexOf(u8, stderr_data, "suggested value: 0x")) |index| {
            const start = index + 17; // Length of "suggested value: 0x"
            var end = start;
            while (end < stderr_data.len and
                ((stderr_data[end] >= '0' and stderr_data[end] <= '9') or
                    (stderr_data[end] >= 'a' and stderr_data[end] <= 'f'))) : (end += 1)
            {}

            const fingerprint_hex = stderr_data[start..end];

            const cwd = fs.cwd();
            const zon_content = cwd.readFileAlloc(allocator, "build.zig.zon", 1024 * 1024) catch |err| {
                std.debug.print("Could not read build.zig.zon: {}\n", .{err});
                return false;
            };
            defer allocator.free(zon_content);

            const search_str = ".fingerprint = 0x0000000000000000,";
            const replace_str = try std.fmt.allocPrint(allocator, ".fingerprint = 0x{s},", .{fingerprint_hex});
            defer allocator.free(replace_str);

            if (mem.indexOf(u8, zon_content, search_str)) |_| {
                const new_content = try mem.replaceOwned(u8, allocator, zon_content, search_str, replace_str);
                defer allocator.free(new_content);

                const zon_file = cwd.createFile("build.zig.zon", .{}) catch |err| {
                    std.debug.print("Could not write build.zig.zon: {}\n", .{err});
                    return false;
                };
                defer zon_file.close();
                zon_file.writeAll(new_content) catch |err| {
                    std.debug.print("Could not write build.zig.zon: {}\n", .{err});
                    return false;
                };

                std.debug.print("✓ Fixed project fingerprint to 0x{s}\n", .{fingerprint_hex});
                return true;
            }
        }
    }

    return false;
}
