const std = @import("std");

// The first vertical slice owns its geometry in Zig. Coordinates are metres,
// matching PitchSpec (+Z towards the away goal, Y up).
const Vertex = extern struct { x: f32, y: f32, z: f32, r: f32, g: f32, b: f32 };
const max_vertices = 512;
var vertices: [max_vertices]Vertex = undefined;
var count: u32 = 0;
var ticks: u32 = 0;

fn triangle(a: Vertex, b: Vertex, c: Vertex) void {
    std.debug.assert(count + 3 <= max_vertices);
    vertices[count] = a;
    vertices[count + 1] = b;
    vertices[count + 2] = c;
    count += 3;
}
fn v(x: f32, y: f32, z: f32, r: f32, g: f32, b: f32) Vertex {
    return .{ .x = x, .y = y, .z = z, .r = r, .g = g, .b = b };
}
fn quad(a: Vertex, b: Vertex, c: Vertex, d: Vertex) void {
    triangle(a, b, c); triangle(a, c, d);
}
fn ground(x1: f32, z1: f32, x2: f32, z2: f32, y: f32, r: f32, g: f32, b: f32) void {
    quad(v(x1,y,z1,r,g,b), v(x2,y,z1,r,g,b), v(x2,y,z2,r,g,b), v(x1,y,z2,r,g,b));
}
fn scene() void {
    count = 0;
    ground(-38,-57,38,57,-0.03,0.055,0.15,0.12);
    for (0..10) |i| {
        const z: f32 = -52.5 + @as(f32, @floatFromInt(i)) * 10.5;
        const light: f32 = if (i % 2 == 0) 0.34 else 0.29;
        ground(-34,z,34,z+10.5,0,0.075,light,0.16);
    }
    // Markings are thin rectangles, raised slightly to avoid z fighting.
    ground(-34,-52.5,34,-52.25,0.02,0.85,0.9,0.8);
    ground(-34,52.25,34,52.5,0.02,0.85,0.9,0.8);
    ground(-34,-52.5,-33.75,52.5,0.02,0.85,0.9,0.8);
    ground(33.75,-52.5,34,52.5,0.02,0.85,0.9,0.8);
    ground(-34,-0.12,34,0.12,0.02,0.85,0.9,0.8);
    // A moving 3D calibration marker, not a football player.
    const offset: f32 = @sin(@as(f32, @floatFromInt(ticks % 1440)) / 60.0) * 12.0;
    const x = offset; const z: f32 = 0; const h: f32 = 4;
    quad(v(x-1,0,z-1,0.25,0.55,0.95),v(x+1,0,z-1,0.25,0.55,0.95),v(x+1,h,z-1,0.25,0.55,0.95),v(x-1,h,z-1,0.25,0.55,0.95));
    quad(v(x+1,0,z-1,0.16,0.38,0.75),v(x+1,0,z+1,0.16,0.38,0.75),v(x+1,h,z+1,0.16,0.38,0.75),v(x+1,h,z-1,0.16,0.38,0.75));
    quad(v(x-1,h,z-1,0.55,0.75,1),v(x+1,h,z-1,0.55,0.75,1),v(x+1,h,z+1,0.55,0.75,1),v(x-1,h,z+1,0.55,0.75,1));
}
export fn engine_reset() void { ticks = 0; scene(); }
// One call is exactly one 1/60-second simulation tick.
export fn engine_step() void { ticks +%= 1; scene(); }
export fn engine_ticks() u32 { return ticks; }
export fn engine_vertices_ptr() [*]const Vertex { return &vertices; }
export fn engine_vertex_count() u32 { return count; }
export fn engine_vertex_stride() u32 { return @sizeOf(Vertex); }
export fn engine_api_version() u32 { return 1; }

test "fixed ticks rebuild bounded vertex data and reset deterministically" {
    engine_reset();
    try std.testing.expectEqual(@as(u32, 0), engine_ticks());
    try std.testing.expect(count > 0 and count <= max_vertices and count % 3 == 0);
    const initial = vertices[count - 1].x;
    engine_step();
    try std.testing.expectEqual(@as(u32, 1), engine_ticks());
    try std.testing.expect(vertices[count - 1].x != initial);
    engine_reset();
    try std.testing.expectEqual(initial, vertices[count - 1].x);
    try std.testing.expectEqual(@as(u32, 24), engine_vertex_stride());
}
