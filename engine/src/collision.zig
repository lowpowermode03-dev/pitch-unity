const std = @import("std");
pub const Point = struct { x: f32, z: f32 };
// Discrete, iterative body separation. Does not model skeletal limbs.
pub fn separate(a: *Point, b: *Point, radius: f32) void {
    var dx = b.x - a.x;
    var dz = b.z - a.z;
    var d = @sqrt(dx * dx + dz * dz);
    if (d >= radius * 2) return;
    if (d < 0.00001) {
        dx = 1;
        dz = 0;
        d = 1;
        const push = radius;
        a.x -= push;
        b.x += push;
        return;
    }
    const push = (radius * 2 - d) * 0.5;
    a.x -= dx / d * push;
    a.z -= dz / d * push;
    b.x += dx / d * push;
    b.z += dz / d * push;
}
// First intersection of a ball's swept centre with a vertical player cylinder.
pub fn sweep(start: Point, end: Point, centre: Point, radius: f32) ?f32 {
    const dx = end.x - start.x;
    const dz = end.z - start.z;
    const ox = start.x - centre.x;
    const oz = start.z - centre.z;
    const c = ox * ox + oz * oz - radius * radius;
    if (c <= 0) return 0;
    const a = dx * dx + dz * dz;
    if (a < 0.0000001) return null;
    const b = 2 * (ox * dx + oz * dz);
    const disc = b * b - 4 * a * c;
    if (disc < 0) return null;
    const t = (-b - @sqrt(disc)) / (2 * a);
    if (t < 0 or t > 1) return null;
    return t;
}
test "body separation and swept ball collision" {
    var a = Point{ .x = 0, .z = 0 };
    var b = Point{ .x = 0.1, .z = 0 };
    separate(&a, &b, 0.34);
    try std.testing.expectApproxEqAbs(@as(f32, 0.68), b.x - a.x, 0.0001);
    try std.testing.expect(sweep(.{ .x = -2, .z = 0 }, .{ .x = 2, .z = 0 }, .{ .x = 0, .z = 0 }, 0.45) != null);
    try std.testing.expect(sweep(.{ .x = -2, .z = 1 }, .{ .x = 2, .z = 1 }, .{ .x = 0, .z = 0 }, 0.45) == null);
}
