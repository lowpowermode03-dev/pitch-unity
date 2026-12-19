const std = @import("std");
const Ball = @import("ball.zig").Ball;
const collision = @import("collision.zig");
const Player = @import("movement.zig").Player;
const animation = @import("animation.zig");
const Camera = @import("camera.zig").Camera;
const head_data = @embedFile("data/makehuman-head.bin");
const rules = @import("rules.zig");
const Vertex = extern struct { x: f32, y: f32, z: f32, r: f32, g: f32, b: f32, material: f32, u: f32, v: f32 };
const max_vertices = 65536;
const dt: f32 = 1.0 / 60.0;
var vertices: [max_vertices]Vertex = undefined;
var count: u32 = 0;
var material_override: f32 = 0;
var players: [22]Player = undefined;
var ticks: u32 = 0;
var home_score: u32 = 0;
var away_score: u32 = 0;
var ball = Ball{};
var last_touch: ?rules.Side = null;
var restart_timer: u32 = 0;
var restart_side: rules.Side = .home;
var match_event: rules.Decision = .none;
var celebration_ticks: u32 = 0;
var carrier: i32 = -1;
var selected: u32 = 10;
var input_x: f32 = 0;
var input_z: f32 = 0;
var action: u32 = 0;
var sprint_held: bool = false;
var cooldown: u32 = 0;
var kicker: i32 = -1;
var broadcast_camera = Camera{};
var camera_mode: u32 = 0; // 0: sideline, 1: first person
var camera_yaw: f32 = 0;
var camera_pitch: f32 = -0.28;
const slots = [11][2]f32{ .{ 0, -48 }, .{ -23, -33 }, .{ -8, -36 }, .{ 8, -36 }, .{ 23, -33 }, .{ -22, -15 }, .{ -7, -18 }, .{ 7, -18 }, .{ 22, -15 }, .{ -9, -4 }, .{ 9, -4 } };
fn length(x: f32, z: f32) f32 {
    return @sqrt(x * x + z * z);
}
fn clamp(x: f32, lo: f32, hi: f32) f32 {
    return @max(lo, @min(hi, x));
}
fn setup(fresh: bool) void {
    for (0..22) |i| {
        const side: f32 = if (i < 11) 1 else -1;
        const stamina: f32 = if (fresh) 100 else @max(55, players[i].stamina);
        players[i] = .{ .x = slots[i % 11][0] * side, .z = slots[i % 11][1] * side, .home_x = slots[i % 11][0] * side, .home_z = slots[i % 11][1] * side, .stamina = stamina };
    }
    ball.reset(.{ .y = 0.11 });
    carrier = -1;
    selected = 10;
    cooldown = 60;
    restart_timer = 0;
    last_touch = null;
}
fn nearest(start: usize, end: usize) usize {
    var best = start;
    var distance: f32 = 1e10;
    for (start..end) |i| {
        const d = length(players[i].x - ball.position.x, players[i].z - ball.position.z);
        if (d < distance) {
            distance = d;
            best = i;
        }
    }
    return best;
}
fn move(i: usize, tx: f32, tz: f32, sprint: bool) void {
    players[i].steer(tx, tz, sprint);
}
fn kick(dx: f32, dz: f32, speed: f32) void {
    const d = length(dx, dz);
    if (d < 0.001) return;
    kicker = carrier;
    ball.kick(.{ .x = dx / d * speed, .z = dz / d * speed, .y = if (speed > 25) 1.5 else 0.1 }, .{});
    carrier = -1;
    cooldown = 22;
}
fn pass(i: usize) void {
    const team_start: usize = if (i < 11) 0 else 11;
    const direction: f32 = if (i < 11) 1 else -1;
    var best: usize = i;
    var best_score: f32 = -1e10;
    for (team_start..team_start + 11) |j| {
        if (j == i or j % 11 == 0) continue;
        const dx = players[j].x - players[i].x;
        const dz = players[j].z - players[i].z;
        const d = length(dx, dz);
        if (d < 1 or d > 40) continue;
        const score = dz * direction * 0.65 - d * 0.35;
        if (score > best_score) {
            best_score = score;
            best = j;
        }
    }
    if (best != i) kick(players[best].x - ball.position.x, players[best].z - ball.position.z, 19);
}
fn triangle(a: Vertex, b: Vertex, c: Vertex) void {
    std.debug.assert(count + 3 <= max_vertices);
    vertices[count] = a;
    vertices[count + 1] = b;
    vertices[count + 2] = c;
    count += 3;
}
fn v(x: f32, y: f32, z: f32, r: f32, g: f32, b: f32) Vertex {
    return .{ .x = x, .y = y, .z = z, .r = r, .g = g, .b = b, .material = if (material_override > 0) material_override else if (y == 0 and r == 0.075) 1 else 0, .u = 0, .v = 0 };
}
fn quad(a: Vertex, b: Vertex, c: Vertex, d: Vertex) void {
    triangle(a, b, c);
    triangle(a, c, d);
}
fn ground(x1: f32, z1: f32, x2: f32, z2: f32, y: f32, r: f32, g: f32, b: f32) void {
    quad(v(x1, y, z1, r, g, b), v(x2, y, z1, r, g, b), v(x2, y, z2, r, g, b), v(x1, y, z2, r, g, b));
}
// Small procedural meshes; colours are baked per face, not physically based lighting.
fn prism(x1: f32, y1: f32, z1: f32, x2: f32, y2: f32, z2: f32, r: f32, g: f32, b: f32) void {
    quad(v(x1, y1, z1, r * 0.8, g * 0.8, b * 0.8), v(x2, y1, z1, r * 0.8, g * 0.8, b * 0.8), v(x2, y2, z1, r * 0.8, g * 0.8, b * 0.8), v(x1, y2, z1, r * 0.8, g * 0.8, b * 0.8));
    quad(v(x2, y1, z2, r * 0.9, g * 0.9, b * 0.9), v(x1, y1, z2, r * 0.9, g * 0.9, b * 0.9), v(x1, y2, z2, r * 0.9, g * 0.9, b * 0.9), v(x2, y2, z2, r * 0.9, g * 0.9, b * 0.9));
    quad(v(x1, y1, z2, r * 0.7, g * 0.7, b * 0.7), v(x1, y1, z1, r * 0.7, g * 0.7, b * 0.7), v(x1, y2, z1, r * 0.7, g * 0.7, b * 0.7), v(x1, y2, z2, r * 0.7, g * 0.7, b * 0.7));
    quad(v(x2, y1, z1, r * 0.7, g * 0.7, b * 0.7), v(x2, y1, z2, r * 0.7, g * 0.7, b * 0.7), v(x2, y2, z2, r * 0.7, g * 0.7, b * 0.7), v(x2, y2, z1, r * 0.7, g * 0.7, b * 0.7));
    quad(v(x1, y2, z1, r, g, b), v(x2, y2, z1, r, g, b), v(x2, y2, z2, r, g, b), v(x1, y2, z2, r, g, b));
}
fn stadium_prism(x1: f32, y1: f32, z1: f32, x2: f32, y2: f32, z2: f32, r: f32, g: f32, b: f32) void {
    material_override = 2;
    prism(x1, y1, z1, x2, y2, z2, r, g, b);
    material_override = 0;
}
fn ring(cx: f32, cz: f32, radius: f32, width: f32, r: f32, g: f32, b: f32) void {
    for (0..32) |i| {
        const a: f32 = @as(f32, @floatFromInt(i)) * 2 * std.math.pi / 32;
        const next: f32 = @as(f32, @floatFromInt(i + 1)) * 2 * std.math.pi / 32;
        quad(v(cx + @cos(a) * (radius - width), 0.03, cz + @sin(a) * (radius - width), r, g, b), v(cx + @cos(a) * radius, 0.03, cz + @sin(a) * radius, r, g, b), v(cx + @cos(next) * radius, 0.03, cz + @sin(next) * radius, r, g, b), v(cx + @cos(next) * (radius - width), 0.03, cz + @sin(next) * (radius - width), r, g, b));
    }
}
// A small, reusable CPU-deformed cloth shell. Displacement follows player speed
// and stride; it is not a physical solver, a skinned mesh, or cloth collision.
fn cloth_depth(p: Player, local_x: f32, y: f32, half_depth: f32) f32 {
    if (!p.moving) return half_depth;
    const intensity = clamp(length(p.vx, p.vz) / 7.0, 0, 1);
    const phase = p.stride * 5.5;
    const folds = 0.65 * @sin(phase + y * 15.0 + local_x * 9.0) + 0.35 * @sin(phase * 1.7 - y * 22.0 + local_x * 13.0);
    return half_depth + intensity * 0.025 * folds;
}
fn cloth_point(p: Player, local_x: f32, y: f32, side: f32, half_depth: f32, r: f32, g: f32, b: f32) Vertex {
    return v(p.x + local_x, y, p.z + side * cloth_depth(p, local_x, y, half_depth), r, g, b);
}
fn garment(p: Player, half_width: f32, bottom: f32, top: f32, half_depth: f32, r: f32, g: f32, b: f32) void {
    const columns = 4;
    const rows = 4;
    for ([_]f32{ -1, 1 }) |side| {
        for (0..rows) |row| {
            const y0 = bottom + (top - bottom) * @as(f32, @floatFromInt(row)) / rows;
            const y1 = bottom + (top - bottom) * @as(f32, @floatFromInt(row + 1)) / rows;
            for (0..columns) |column| {
                const x0 = -half_width + 2 * half_width * @as(f32, @floatFromInt(column)) / columns;
                const x1 = -half_width + 2 * half_width * @as(f32, @floatFromInt(column + 1)) / columns;
                quad(cloth_point(p, x0, y0, side, half_depth, r, g, b), cloth_point(p, x1, y0, side, half_depth, r, g, b), cloth_point(p, x1, y1, side, half_depth, r, g, b), cloth_point(p, x0, y1, side, half_depth, r, g, b));
            }
        }
    }
    // Stitch the sides from the same displaced edge vertices.
    for ([_]f32{ -half_width, half_width }) |x| {
        for (0..rows) |row| {
            const y0 = bottom + (top - bottom) * @as(f32, @floatFromInt(row)) / rows;
            const y1 = bottom + (top - bottom) * @as(f32, @floatFromInt(row + 1)) / rows;
            quad(cloth_point(p, x, y0, -1, half_depth, r * 0.8, g * 0.8, b * 0.8), cloth_point(p, x, y0, 1, half_depth, r * 0.8, g * 0.8, b * 0.8), cloth_point(p, x, y1, 1, half_depth, r * 0.8, g * 0.8, b * 0.8), cloth_point(p, x, y1, -1, half_depth, r * 0.8, g * 0.8, b * 0.8));
        }
    }
}
// Match the exact triangles used by the shirt grid so numbers stay on the surface.
fn shirt_surface_depth(p: Player, x: f32, y: f32) f32 {
    const u = clamp((x + 0.30) / 0.60 * 4.0, 0, 3.9999);
    const w = clamp((y - 0.84) / 0.58 * 4.0, 0, 3.9999);
    const ix = @floor(u);
    const iy = @floor(w);
    const fx = u - ix;
    const fy = w - iy;
    const x0 = -0.30 + ix * 0.15;
    const x1 = x0 + 0.15;
    const y0 = 0.84 + iy * (0.58 / 4.0);
    const y1 = y0 + 0.58 / 4.0;
    const d00 = cloth_depth(p, x0, y0, 0.16);
    const d10 = cloth_depth(p, x1, y0, 0.16);
    const d01 = cloth_depth(p, x0, y1, 0.16);
    const d11 = cloth_depth(p, x1, y1, 0.16);
    return if (fy <= fx) d00 + (d10 - d00) * fx + (d11 - d10) * fy else d00 + (d11 - d01) * fx + (d01 - d00) * fy;
}
fn mark_point(p: Player, x: f32, y: f32, side: f32) Vertex {
    return v(p.x + x, y, p.z + side * (shirt_surface_depth(p, x, y) + 0.003), 0.95, 0.95, 0.88);
}
fn shirt_mark(p: Player, x: f32, y: f32, side: f32, width: f32, height: f32) void {
    quad(mark_point(p, x, y, side), mark_point(p, x + width, y, side), mark_point(p, x + width, y + height, side), mark_point(p, x, y + height, side));
}
fn shirt_digit(p: Player, x: f32, side: f32, n: usize) void {
    const masks = [10]u8{ 0b0111111, 0b0000110, 0b1011011, 0b1001111, 0b1100110, 0b1101101, 0b1111101, 0b0000111, 0b1111111, 0b1101111 };
    const m = masks[n % 10];
    const y: f32 = 1.02;
    const w: f32 = 0.10;
    const h: f32 = 0.17;
    const t: f32 = 0.018;
    if (m & 1 != 0) shirt_mark(p, x, y + h, side, w, t);
    if (m & 2 != 0) shirt_mark(p, x + w - t, y + h / 2, side, t, h / 2);
    if (m & 4 != 0) shirt_mark(p, x + w - t, y, side, t, h / 2);
    if (m & 8 != 0) shirt_mark(p, x, y, side, w, t);
    if (m & 16 != 0) shirt_mark(p, x, y, side, t, h / 2);
    if (m & 32 != 0) shirt_mark(p, x, y + h / 2, side, t, h / 2);
    if (m & 64 != 0) shirt_mark(p, x, y + h / 2, side, w, t);
}
fn skin_point(x: f32, y: f32, z: f32, rx: f32, ry: f32, rz: f32, lat: f32, lon: f32, u: f32, vv: f32, skin: f32) Vertex {
    var point = v(x + rx * @sin(lat) * @cos(lon), y + ry * @cos(lat), z + rz * @sin(lat) * @sin(lon), skin, skin * 0.70, skin * 0.52);
    point.material = 3;
    point.u = u;
    point.v = vv;
    return point;
}
fn skin_ellipsoid(x: f32, y: f32, z: f32, rx: f32, ry: f32, rz: f32, skin: f32) void {
    const rows = 5;
    const columns = 8;
    for (0..rows) |row| {
        const v0 = @as(f32, @floatFromInt(row)) / rows;
        const v1 = @as(f32, @floatFromInt(row + 1)) / rows;
        for (0..columns) |col| {
            const tex_u0 = @as(f32, @floatFromInt(col)) / columns;
            const tex_u1 = @as(f32, @floatFromInt(col + 1)) / columns;
            quad(skin_point(x, y, z, rx, ry, rz, v0 * std.math.pi, tex_u0 * 2 * std.math.pi, tex_u0, v0, skin), skin_point(x, y, z, rx, ry, rz, v1 * std.math.pi, tex_u0 * 2 * std.math.pi, tex_u0, v1, skin), skin_point(x, y, z, rx, ry, rz, v1 * std.math.pi, tex_u1 * 2 * std.math.pi, tex_u1, v1, skin), skin_point(x, y, z, rx, ry, rz, v0 * std.math.pi, tex_u1 * 2 * std.math.pi, tex_u1, v0, skin));
        }
    }
}
// Skin surfaces are generated along a joint segment. Radius changes slightly
// with gait effort; this is not anatomical muscle simulation.
fn limb_point(x: f32, y: f32, z: f32, dy: f32, dz: f32, radius: f32, lat: f32, lon: f32, u: f32, vv: f32, skin: f32) Vertex {
    const len = length(dy, dz);
    const ay = dy / len;
    const az = dz / len;
    const along = @cos(lat) * len * 0.5;
    const around = @sin(lat) * radius;
    var point = v(x + around * @cos(lon), y + along * ay + around * @sin(lon) * az, z + along * az - around * @sin(lon) * ay, skin, skin * 0.70, skin * 0.52);
    point.material = 3;
    point.u = u;
    point.v = vv;
    return point;
}
fn skin_limb(x: f32, y0: f32, z0: f32, y1: f32, z1: f32, radius: f32, skin: f32) void {
    const dy = y1 - y0;
    const dz = z1 - z0;
    if (length(dy, dz) < 0.001) return;
    const rows = 4;
    const columns = 6;
    for (0..rows) |row| {
        const v0 = @as(f32, @floatFromInt(row)) / rows;
        const v1 = @as(f32, @floatFromInt(row + 1)) / rows;
        for (0..columns) |col| {
            const uu0 = @as(f32, @floatFromInt(col)) / columns;
            const uu1 = @as(f32, @floatFromInt(col + 1)) / columns;
            quad(limb_point(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5, dy, dz, radius, v0 * std.math.pi, uu0 * 2 * std.math.pi, uu0, v0, skin), limb_point(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5, dy, dz, radius, v1 * std.math.pi, uu0 * 2 * std.math.pi, uu0, v1, skin), limb_point(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5, dy, dz, radius, v1 * std.math.pi, uu1 * 2 * std.math.pi, uu1, v1, skin), limb_point(x, (y0 + y1) * 0.5, (z0 + z1) * 0.5, dy, dz, radius, v0 * std.math.pi, uu1 * 2 * std.math.pi, uu1, v0, skin));
        }
    }
}
fn head_float(offset: usize) f32 {
    return @bitCast(std.mem.readInt(u32, head_data[offset..][0..4], .little));
}
fn detailed_head(p: Player, i: usize, skin: f32) void {
    const facing: f32 = if (i < 11) 1 else -1;
    var offset: usize = 0;
    while (offset + 60 <= head_data.len) : (offset += 60) {
        var tri: [3]Vertex = undefined;
        for (0..3) |n| {
            const start = offset + n * 20;
            const x = head_float(start);
            const y = head_float(start + 4);
            const z = head_float(start + 8);
            tri[n] = v(p.x + x * facing, y, p.z + z * facing, skin, skin * 0.70, skin * 0.52);
            tri[n].material = 3;
            tri[n].u = head_float(start + 12);
            tri[n].v = head_float(start + 16);
        }
        triangle(tri[0], tri[1], tri[2]);
    }
}
fn figure(p: Player, i: usize, detailed: bool) void {
    const x = p.x;
    const z = p.z;
    const r: f32 = if (i < 11) 0.12 else 0.83;
    const g: f32 = if (i < 11) 0.38 else 0.17;
    const b: f32 = if (i < 11) 0.85 else 0.12;
    const speed: f32 = if (p.moving) length(p.vx, p.vz) else 0;
    const pose = animation.sample(p.stride, speed);
    const skin: f32 = 0.56 + @as(f32, @floatFromInt(i % 4)) * 0.07;
    garment(p, 0.30, 0.84, 1.42, 0.16, r, g, b);
    // Procedural shirt numbers and a neutral, non-official crest.
    const number = i % 11 + 1;
    for ([_]f32{ -1, 1 }) |face| {
        if (number >= 10) shirt_digit(p, -0.115, face, number / 10);
        shirt_digit(p, if (number >= 10) 0.015 else -0.05, face, number % 10);
        shirt_mark(p, -0.23, 1.29, face, 0.075, 0.075);
    }
    garment(p, 0.28, 0.63, 0.85, 0.15, 0.10, 0.12, 0.15);
    // Joint-driven but unskinned limbs, with modest radius change during gait.
    for ([_]animation.Limb{ pose.left, pose.right }, 0..) |limb, leg| {
        const offset: f32 = if (leg == 0) -0.16 else 0.16;
        const lx = x + offset;
        const knee_z = z + limb.knee_z;
        const ankle_z = z + limb.ankle_z;
        skin_limb(lx, 0.65, z, 0.39, knee_z, 0.10 * limb.muscle_scale, skin);
        prism(lx - 0.10, 0.12 + limb.foot_lift, ankle_z - 0.10, lx + 0.10, 0.41, knee_z + 0.10, 0.82, 0.84, 0.78);
        prism(lx - 0.11, 0.02 + limb.foot_lift, ankle_z - 0.15, lx + 0.11, 0.14 + limb.foot_lift, ankle_z + 0.20, 0.08, 0.09, 0.10);
        const arm_x = x + (if (leg == 0) @as(f32, -0.39) else @as(f32, 0.39));
        prism(arm_x - 0.09, 0.96, z + limb.arm_z - 0.12, arm_x + 0.09, 1.35, z + limb.arm_z + 0.12, r, g, b);
        skin_limb(arm_x, 0.98, z + limb.arm_z, 0.58, z + limb.arm_z * 1.3, 0.075 * limb.muscle_scale, skin);
    }
    // Generic procedural heads, not representations of actual players.
    if (detailed) detailed_head(p, i, skin) else skin_ellipsoid(x, 1.60, z, 0.15, 0.20, 0.14, skin);
    const front: f32 = if (i < 11) 1 else -1;
    for ([_]f32{ -0.06, 0.06 }) |eye| prism(x + eye - 0.018, 1.61, z + front * 0.132 - 0.01, x + eye + 0.018, 1.64, z + front * 0.132 + 0.01, 0.08, 0.07, 0.06);
    const hair: f32 = if (i % 3 == 0) 0.25 else 0.09;
    prism(x - 0.16, 1.68, z - 0.15, x + 0.16, 1.79, z + 0.15, hair, hair * 0.72, hair * 0.50);
}
fn ball_vertex(x: f32, y: f32, z: f32, lat: f32, lon: f32, shade: f32) Vertex {
    const radius: f32 = 0.11;
    return v(x + radius * @sin(lat) * @cos(lon), y + radius * @cos(lat), z + radius * @sin(lat) * @sin(lon), shade, shade, shade * 0.97);
}
fn ball_mesh(x: f32, y: f32, z: f32) void {
    // Low-poly spherical ball with alternating panels, not a licensed match ball.
    for (0..10) |row| {
        const a = @as(f32, @floatFromInt(row)) * std.math.pi / 10;
        const b = @as(f32, @floatFromInt(row + 1)) * std.math.pi / 10;
        for (0..16) |col| {
            const c = @as(f32, @floatFromInt(col)) * 2 * std.math.pi / 16;
            const d = @as(f32, @floatFromInt(col + 1)) * 2 * std.math.pi / 16;
            const shade: f32 = if ((row / 2 + col / 3) % 5 == 0) 0.16 else 0.93;
            quad(ball_vertex(x, y, z, a, c, shade), ball_vertex(x, y, z, b, c, shade), ball_vertex(x, y, z, b, d, shade), ball_vertex(x, y, z, a, d, shade));
        }
    }
}
fn stadium() void {
    // Tiered stands and boards are deliberately low-detail procedural geometry.
    for ([_]f32{ -1, 1 }) |side| {
        for (0..10) |tier| {
            const t: f32 = @floatFromInt(tier);
            const x = side * (39 + t * 2.4);
            stadium_prism(@min(x, x + side * 2.2), t * 2.0, -54, @max(x, x + side * 2.2), t * 2.0 + 1.75, 54, 0.23 + t * 0.035, 0.27 + t * 0.035, 0.27 + t * 0.035);
        }
        // Crowd billboards on the sideline tiers. Animated waves intensify after goals.
        for (0..10) |tier| {
            const t: f32 = @floatFromInt(tier);
            const x_crowd = side * (39.35 + t * 2.4);
            const y_base = t * 2.0 + 1.77;
            for (0..48) |seat| {
                const z_crowd = -50.0 + @as(f32, @floatFromInt(seat)) * 2.1;
                const phase = @as(f32, @floatFromInt((seat * 7 + tier * 13) % 29)) * 0.4 + @as(f32, @floatFromInt(ticks % 360)) * 0.045;
                const lift: f32 = if (celebration_ticks > 0) @max(0, @sin(phase)) * 0.28 else @max(0, @sin(phase)) * 0.025;
                const r: f32 = if ((seat + tier) % 3 == 0) 0.16 else 0.70;
                const g: f32 = if ((seat + tier) % 3 == 0) 0.30 else 0.24;
                const b: f32 = if ((seat + tier) % 3 == 0) 0.62 else 0.16;
                quad(v(x_crowd, y_base, z_crowd - 0.32, r, g, b), v(x_crowd, y_base, z_crowd + 0.32, r, g, b), v(x_crowd, y_base + 0.75 + lift, z_crowd + 0.32, r, g, b), v(x_crowd, y_base + 0.75 + lift, z_crowd - 0.32, r, g, b));
                quad(v(x_crowd, y_base + 0.75 + lift, z_crowd - 0.17, 0.70, 0.51, 0.40), v(x_crowd, y_base + 0.75 + lift, z_crowd + 0.17, 0.70, 0.51, 0.40), v(x_crowd, y_base + 1.05 + lift, z_crowd + 0.17, 0.70, 0.51, 0.40), v(x_crowd, y_base + 1.05 + lift, z_crowd - 0.17, 0.70, 0.51, 0.40));
            }
        }
        // Smaller end stands behind each goal, with simplified supporters.
        for (0..10) |tier| {
            const t: f32 = @floatFromInt(tier);
            const z_end = side * (58 + t * 2.1);
            stadium_prism(-35, t * 2.0, @min(z_end, z_end + side * 1.9), 35, t * 2.0 + 1.75, @max(z_end, z_end + side * 1.9), 0.24, 0.28, 0.27);
            for (0..24) |seat| {
                const x_end = -33.0 + @as(f32, @floatFromInt(seat)) * 2.85;
                const phase = @as(f32, @floatFromInt((seat * 11 + tier * 7) % 31)) * 0.4 + @as(f32, @floatFromInt(ticks % 360)) * 0.045;
                const lift: f32 = if (celebration_ticks > 0) @max(0, @sin(phase)) * 0.25 else 0;
                const red: f32 = if ((seat + tier) % 2 == 0) 0.68 else 0.16;
                const blue: f32 = if ((seat + tier) % 2 == 0) 0.15 else 0.60;
                quad(v(x_end - 0.35, t * 2.0 + 1.78, z_end, red, 0.25, blue), v(x_end + 0.35, t * 2.0 + 1.78, z_end, red, 0.25, blue), v(x_end + 0.35, t * 2.0 + 2.53 + lift, z_end, red, 0.25, blue), v(x_end - 0.35, t * 2.0 + 2.53 + lift, z_end, red, 0.25, blue));
                quad(v(x_end - 0.17, t * 2.0 + 2.53 + lift, z_end, 0.70, 0.51, 0.40), v(x_end + 0.17, t * 2.0 + 2.53 + lift, z_end, 0.70, 0.51, 0.40), v(x_end + 0.17, t * 2.0 + 2.83 + lift, z_end, 0.70, 0.51, 0.40), v(x_end - 0.17, t * 2.0 + 2.83 + lift, z_end, 0.70, 0.51, 0.40));
            }
        }
        // Stand canopy, supports, and basic floodlights.
        stadium_prism(@min(side * 38, side * 64), 21.5, -54, @max(side * 38, side * 64), 22.0, 54, 0.30, 0.34, 0.33);
        for ([_]f32{ -46, 0, 46 }) |pz| {
            const px = side * 62;
            prism(px - 0.15, 0, pz - 0.15, px + 0.15, 21.5, pz + 0.15, 0.33, 0.36, 0.36);
            prism(@min(side * 35, side * 37), 22.2, pz - 1, @max(side * 35, side * 37), 22.8, pz + 1, 0.94, 0.91, 0.72);
        }
        // Concourse facade, roof trusses and a dark tunnel opening.
        for ([_]f32{ -44, -22, 0, 22, 44 }) |pz| {
            stadium_prism(@min(side * 57, side * 58), 19.0, pz - 0.30, @max(side * 57, side * 58), 21.5, pz + 0.30, 0.32, 0.34, 0.34);
            prism(@min(side * 39, side * 62), 20.8, pz - 0.10, @max(side * 39, side * 62), 21.15, pz + 0.10, 0.27, 0.30, 0.31);
        }
        const tunnel_x = side * 38.8;
        prism(@min(tunnel_x, tunnel_x + side * 0.12), 0, -4, @max(tunnel_x, tunnel_x + side * 0.12), 3, 4, 0.025, 0.035, 0.04);
        const x = side * 37;
        prism(@min(x, x + side * 0.25), 0, -48, @max(x, x + side * 0.25), 1.05, 48, 0.08, 0.19, 0.18);
        const z = side * 52.5;
        for ([_]f32{ -3.66, 3.66 }) |px| prism(px - 0.08, 0, z - 0.08, px + 0.08, 2.44, z + 0.08, 0.94, 0.94, 0.90);
        prism(-3.74, 2.36, z - 0.08, 3.74, 2.52, z + 0.08, 0.94, 0.94, 0.90);
        // Back of goal and sparse net strands.
        const back = z + side * 2.0;
        for (0..9) |i| {
            const xnet: f32 = -3.66 + @as(f32, @floatFromInt(i)) * 7.32 / 8;
            prism(xnet - 0.025, 0, back - 0.025, xnet + 0.025, 2.35, back + 0.025, 0.52, 0.57, 0.54);
        }
        for (0..4) |i| {
            const y: f32 = 0.3 + @as(f32, @floatFromInt(i)) * 0.65;
            prism(-3.66, y, back - 0.025, 3.66, y + 0.035, back + 0.025, 0.52, 0.57, 0.54);
        }
    }
}
fn scene() void {
    count = 0;
    ground(-38, -57, 38, 57, -0.03, 0.055, 0.15, 0.12);
    for (0..10) |i| {
        const z: f32 = -52.5 + @as(f32, @floatFromInt(i)) * 10.5;
        const light: f32 = if (i % 2 == 0) 0.34 else 0.29;
        ground(-34, z, 34, z + 10.5, 0, 0.075, light, 0.16);
    }
    ground(-34, -52.5, 34, -52.25, 0.02, 0.85, 0.9, 0.8);
    ground(-34, 52.25, 34, 52.5, 0.02, 0.85, 0.9, 0.8);
    ground(-34, -52.5, -33.75, 52.5, 0.02, 0.85, 0.9, 0.8);
    ground(33.75, -52.5, 34, 52.5, 0.02, 0.85, 0.9, 0.8);
    ground(-34, -0.12, 34, 0.12, 0.02, 0.85, 0.9, 0.8);
    for ([_]f32{ -1, 1 }) |side| {
        const z = side * 52.5;
        ground(-3.66, z - 0.15, 3.66, z + 0.15, 0.04, 0.95, 0.95, 0.95);
        ground(-20.16, side * 36, 20.16, side * 36 + 0.2, 0.02, 0.85, 0.9, 0.8);
    }
    ring(0, 0, 9.15, 0.18, 0.85, 0.9, 0.8);
    ground(-0.22, -0.22, 0.22, 0.22, 0.04, 0.9, 0.92, 0.85);
    for ([_]f32{ -1, 1 }) |side| {
        for ([_]f32{ -20.16, 20.16 }) |x| ground(x - 0.1, @min(side * 36, side * 52.5), x + 0.1, @max(side * 36, side * 52.5), 0.03, 0.85, 0.9, 0.8);
    }
    stadium();
    // One nearby player gets the higher-detail CC0 head; others retain the
    // inexpensive procedural LOD while the renderer has no instanced meshes.
    var detailed: ?usize = null;
    var best_distance: f32 = 25;
    for (players, 0..) |p, i| {
        if (i == selected and camera_mode == 1) continue;
        const d = length(p.x - players[selected].x, p.z - players[selected].z);
        if (d < best_distance) {
            best_distance = d;
            detailed = i;
        }
    }
    for (players, 0..) |p, i| {
        if (i != selected or camera_mode == 0) figure(p, i, detailed != null and detailed.? == i);
    }
    ball_mesh(ball.position.x, @max(0.11, ball.position.y), ball.position.z);
}
export fn engine_reset() void {
    ticks = 0;
    home_score = 0;
    away_score = 0;
    input_x = 0;
    input_z = 0;
    action = 0;
    match_event = .none;
    celebration_ticks = 0;
    camera_yaw = 0;
    camera_pitch = -0.28;
    kicker = -1;
    sprint_held = false;
    setup(true);
    camera_mode = 0;
    broadcast_camera.reset(players[selected].z, ball.position.z);
    scene();
}
export fn engine_input(x: f32, z: f32, buttons: u32) void {
    input_x = clamp(x, -1, 1);
    input_z = clamp(z, -1, 1);
    action |= buttons & 3;
    sprint_held = buttons & 4 != 0;
}
export fn engine_look(yaw: f32, pitch: f32) void {
    if (std.math.isFinite(yaw) and std.math.isFinite(pitch)) {
        camera_yaw = @mod(yaw + std.math.pi, 2 * std.math.pi) - std.math.pi;
        camera_pitch = clamp(pitch, -1.1, 0.8);
    }
}
export fn engine_set_camera_mode(mode: u32) void {
    camera_mode = if (mode == 1) 1 else 0;
    scene();
}
export fn engine_camera_mode() u32 {
    return camera_mode;
}
export fn engine_camera_y() f32 {
    return if (camera_mode == 0) 26 else 1.6;
}
export fn engine_stamina() f32 {
    return players[selected].stamina;
}
export fn engine_camera_x() f32 {
    return if (camera_mode == 0) -38 else players[selected].x;
}
export fn engine_camera_z() f32 {
    return if (camera_mode == 0) broadcast_camera.follow_z else players[selected].z;
}
export fn engine_camera_yaw() f32 {
    return if (camera_mode == 0) std.math.pi / 2.0 else camera_yaw;
}
export fn engine_camera_pitch() f32 {
    return if (camera_mode == 0) -0.57 else camera_pitch;
}
fn resolve_players() void {
    for (0..6) |_| for (0..22) |i| for (i + 1..22) |j| {
        var a = collision.Point{ .x = players[i].x, .z = players[i].z };
        var b = collision.Point{ .x = players[j].x, .z = players[j].z };
        collision.separate(&a, &b, 0.34);
        players[i].x = clamp(a.x, -33.5, 33.5);
        players[i].z = clamp(a.z, -52, 52);
        players[j].x = clamp(b.x, -33.5, 33.5);
        players[j].z = clamp(b.z, -52, 52);
    };
}
fn collide_ball() void {
    if (@min(ball.previous.y, ball.position.y) > 1.85) return;
    const start = collision.Point{ .x = ball.previous.x, .z = ball.previous.z };
    const end = collision.Point{ .x = ball.position.x, .z = ball.position.z };
    var best: f32 = 2;
    var hit: ?usize = null;
    for (players, 0..) |p, i| {
        if (cooldown > 0 and kicker == @as(i32, @intCast(i))) continue;
        if (collision.sweep(start, end, .{ .x = p.x, .z = p.z }, 0.45)) |t| {
            const height = ball.previous.y + (ball.position.y - ball.previous.y) * t;
            if (height > 1.85) continue;
            if (t < best) {
                best = t;
                hit = i;
            }
        }
    }
    if (hit) |i| {
        ball.position.x = start.x + (end.x - start.x) * best;
        ball.position.z = start.z + (end.z - start.z) * best;
        var nx = ball.position.x - players[i].x;
        var nz = ball.position.z - players[i].z;
        const d = length(nx, nz);
        if (d < 0.0001) {
            nx = 1;
            nz = 0;
        } else {
            nx /= d;
            nz /= d;
        }
        ball.position.x = players[i].x + nx * 0.451;
        ball.position.z = players[i].z + nz * 0.451;
        const inward = ball.velocity.x * nx + ball.velocity.z * nz;
        if (inward < 0) {
            ball.velocity.x -= 1.5 * inward * nx;
            ball.velocity.z -= 1.5 * inward * nz;
        }
        last_touch = if (i < 11) .home else .away;
    }
}
export fn engine_step() void {
    if (ticks >= 60 * 180) return;
    ticks += 1;
    if (celebration_ticks > 0) celebration_ticks -= 1;
    if (cooldown > 0) cooldown -= 1;
    if (restart_timer > 0) {
        restart_timer -= 1;
        if (restart_timer == 0) {
            const taker = if (restart_side == .home) nearest(1, 11) else nearest(12, 22);
            players[taker].x = clamp(ball.position.x, -33, 33);
            players[taker].z = clamp(ball.position.z + (if (restart_side == .home) @as(f32, -1.1) else @as(f32, 1.1)), -51, 51);
            players[taker].vx = 0;
            players[taker].vz = 0;
            carrier = @intCast(taker);
            last_touch = restart_side;
            cooldown = 45;
        }
        action = 0;
        scene();
        return;
    }
    // Keep the first-person camera attached to the same player.
    for (&players) |*player| player.moving = false;
    const away_chaser = nearest(12, 22);
    for (0..22) |i| {
        if (i == selected) {
            const wx = if (camera_mode == 0) input_z else input_x * @cos(camera_yaw) + input_z * @sin(camera_yaw);
            const wz = if (camera_mode == 0) -input_x else -input_x * @sin(camera_yaw) + input_z * @cos(camera_yaw);
            players[i].manual(wx, wz, sprint_held);
        } else if (@as(i32, @intCast(i)) == carrier) {
            const dir: f32 = if (i < 11) 1 else -1;
            move(i, players[i].x * 0.9, dir * 52, true);
        } else if ((i == away_chaser or (i == nearest(1, 11) and i != selected)) and carrier != @as(i32, @intCast(i))) {
            move(i, ball.position.x, ball.position.z, true);
        } else if (i % 11 == 0) {
            const goal: f32 = if (i < 11) -49 else 49;
            move(i, clamp(ball.position.x * 0.35, -3.5, 3.5), goal, false);
        } else {
            move(i, clamp(players[i].home_x + ball.position.x * 0.22, -30, 30), clamp(players[i].home_z + ball.position.z * 0.28, -48, 48), false);
        }
    }
    resolve_players();
    if (carrier >= 0) {
        const i: usize = @intCast(carrier);
        const dir: f32 = if (i < 11) 1 else -1;
        ball.position.x = players[i].x + (if (i == selected and camera_mode == 1) @sin(camera_yaw) * 0.8 else 0);
        ball.position.z = players[i].z + (if (i == selected and camera_mode == 1) @cos(camera_yaw) * 0.8 else dir * 0.8);
        ball.position.y = 0.11;
        last_touch = if (i < 11) .home else .away;
        // A carried ball that meets another player's body is knocked free.
        for (players, 0..) |p, other| {
            if (other == i) continue;
            const dx = ball.position.x - p.x;
            const dz = ball.position.z - p.z;
            const d = length(dx, dz);
            if (d < 0.45) {
                const nx: f32 = if (d > 0.001) dx / d else 1;
                const nz: f32 = if (d > 0.001) dz / d else 0;
                ball.position.x = p.x + nx * 0.451;
                ball.position.z = p.z + nz * 0.451;
                ball.kick(.{ .x = nx * 3, .y = 0.2, .z = nz * 3 }, .{});
                carrier = -1;
                kicker = @intCast(i);
                cooldown = 10;
                last_touch = if (other < 11) .home else .away;
                break;
            }
        }
        if (carrier >= 0 and i == selected and action & 2 != 0) kick(if (camera_mode == 0) 0 else @sin(camera_yaw), if (camera_mode == 0) 1 else @cos(camera_yaw), 30) else if (carrier >= 0 and i == selected and action & 1 != 0) pass(i) else if (carrier >= 0 and i >= 11 and cooldown == 0) {
            if (ball.position.z < -27) kick(-ball.position.x, -52.5 - ball.position.z, 27) else if (ticks % 150 == 0) pass(i);
        }
        if (carrier >= 0 and cooldown == 0) {
            const other = if (i < 11) nearest(11, 22) else nearest(0, 11);
            if (length(players[other].x - players[i].x, players[other].z - players[i].z) < 1.3) {
                carrier = @intCast(other);
                cooldown = 45;
            }
        }
    } else {
        _ = ball.step(dt);
        collide_ball();
        const decision = rules.classify(ball.previous, ball.position, last_touch);
        if (decision != .none) {
            match_event = decision;
            switch (decision) {
                .home_goal, .away_goal => {
                    if (decision == .home_goal) home_score += 1 else away_score += 1;
                    setup(false);
                    celebration_ticks = 300;
                },
                else => {
                    restart_side = switch (decision) {
                        .home_throw, .home_corner, .home_goal_kick => .home,
                        else => .away,
                    };
                    const x = ball.position.x;
                    const z = ball.position.z;
                    const rx: f32 = switch (decision) {
                        .home_corner, .away_corner => if (x < 0) -34 else 34,
                        .home_goal_kick, .away_goal_kick => clamp(x, -4.16, 4.16),
                        else => if (x < 0) -34 else 34,
                    };
                    const rz: f32 = switch (decision) {
                        .home_corner, .away_corner, .home_goal_kick, .away_goal_kick => if (z < 0) -52.5 else 52.5,
                        else => clamp(z, -52.5, 52.5),
                    };
                    ball.reset(.{ .x = rx, .y = 0.11, .z = rz });
                    carrier = -1;
                    restart_timer = 78;
                    cooldown = 0;
                },
            }
        } else if (cooldown == 0 and ball.position.y < 1.2) {
            const h = nearest(0, 11);
            const a = nearest(11, 22);
            const dh = length(players[h].x - ball.position.x, players[h].z - ball.position.z);
            const da = length(players[a].x - ball.position.x, players[a].z - ball.position.z);
            if (@min(dh, da) < 1.4) {
                carrier = @intCast(if (dh < da) h else a);
                cooldown = 30;
                ball.velocity = .{};
                last_touch = if (dh < da) .home else .away;
            }
        }
    }
    action = 0;
    broadcast_camera.step(players[selected].z, ball.position.z);
    scene();
}
export fn engine_ticks() u32 {
    return ticks;
}
export fn engine_celebration_ticks() u32 {
    return celebration_ticks;
}
export fn engine_restart_ticks() u32 {
    return restart_timer;
}
export fn engine_event() u32 {
    return @intFromEnum(match_event);
}
export fn engine_home_score() u32 {
    return home_score;
}
export fn engine_away_score() u32 {
    return away_score;
}
export fn engine_vertices_ptr() [*]const Vertex {
    return &vertices;
}
export fn engine_vertex_count() u32 {
    return count;
}
export fn engine_vertex_stride() u32 {
    return @sizeOf(Vertex);
}
export fn engine_api_version() u32 {
    return 7;
}
test "match state resets and fixed ticks advance" {
    engine_reset();
    try std.testing.expectEqual(@as(u32, 0), engine_ticks());
    try std.testing.expect(count > 0 and count < max_vertices);
    const z = players[10].z;
    engine_input(1, 0, 0);
    for (0..60) |_| engine_step();
    try std.testing.expectEqual(@as(u32, 60), engine_ticks());
    try std.testing.expect(players[selected].z != z or selected != 10);
    engine_reset();
    try std.testing.expectEqual(@as(u32, 0), home_score);
    try std.testing.expectEqual(@as(u32, 0), engine_ticks());
}
test "goal scoring and reset" {
    engine_reset();
    ball.position.x = 0;
    ball.position.z = 52.4;
    ball.velocity.z = 15;
    cooldown = 1;
    engine_step();
    try std.testing.expectEqual(@as(u32, 1), home_score);
    try std.testing.expectEqual(@as(f32, 0), ball.position.z);
}

test "passing and shooting release the ball" {
    engine_reset();
    carrier = 10;
    selected = 10;
    cooldown = 0;
    ball.position.x = players[10].x;
    ball.position.z = players[10].z;
    engine_input(0, 0, 1);
    engine_step();
    try std.testing.expectEqual(@as(i32, -1), carrier);
    try std.testing.expect(length(ball.velocity.x, ball.velocity.z) > 10);
    carrier = 10;
    selected = 10;
    cooldown = 0;
    engine_input(0, 1, 2);
    engine_step();
    try std.testing.expectEqual(@as(i32, -1), carrier);
    try std.testing.expect(ball.velocity.z > 20);
}
test "full time stops the clock and away goal counts" {
    engine_reset();
    ball.position.x = 0;
    ball.position.z = -52.4;
    ball.velocity.z = -15;
    cooldown = 1;
    engine_step();
    try std.testing.expectEqual(@as(u32, 1), away_score);
    ticks = 60 * 180;
    engine_step();
    try std.testing.expectEqual(@as(u32, 60 * 180), ticks);
}

test "out of play awards a restart to the opposing side" {
    engine_reset();
    last_touch = .home;
    ball.position = .{ .x = 34.05, .y = 0.11 };
    ball.velocity = .{ .x = 8 };
    cooldown = 0;
    engine_step();
    try std.testing.expectEqual(rules.Decision.away_throw, match_event);
    try std.testing.expectEqual(rules.Side.away, restart_side);
    try std.testing.expectEqual(@as(u32, 78), restart_timer);
    for (0..78) |_| engine_step();
    try std.testing.expect(carrier >= 11);
    try std.testing.expectEqual(@as(u32, 0), restart_timer);
}

test "players are separated on contact" {
    engine_reset();
    players[1].x = 0;
    players[1].z = 0;
    players[2].x = 0.1;
    players[2].z = 0;
    resolve_players();
    try std.testing.expect(length(players[1].x - players[2].x, players[1].z - players[2].z) >= 0.679);
}

test "camera stays on controlled player and view is bounded" {
    engine_reset();
    const original = selected;
    engine_set_camera_mode(1);
    engine_look(0.5, -4);
    engine_step();
    try std.testing.expectEqual(original, selected);
    try std.testing.expectEqual(@as(f32, -1.1), engine_camera_pitch());
}
test "fast ball stops at a player along its path" {
    engine_reset();
    for (&players, 0..) |*p, i| {
        p.x = 20;
        p.z = @as(f32, @floatFromInt(i)) * 2 - 20;
    }
    players[1].x = 0;
    players[1].z = 0;
    kicker = -1;
    cooldown = 0;
    ball.previous = .{ .x = -2, .y = 0.11 };
    ball.position = .{ .x = 2, .y = 0.11 };
    ball.velocity = .{ .x = 30 };
    collide_ball();
    try std.testing.expect(ball.position.x < 0);
    try std.testing.expect(ball.velocity.x < 0);
}
test "kickoff preserves fatigue and reset restores stamina" {
    engine_reset();
    players[10].stamina = 70;
    players[9].stamina = 25;
    setup(false);
    try std.testing.expectEqual(@as(f32, 70), players[10].stamina);
    try std.testing.expectEqual(@as(f32, 55), players[9].stamina);
    engine_reset();
    try std.testing.expectEqual(@as(f32, 100), players[10].stamina);
}

test "goal triggers and decays crowd celebration" {
    engine_reset();
    ball.position.x = 0;
    ball.position.z = 52.4;
    ball.velocity.z = 15;
    cooldown = 1;
    engine_step();
    try std.testing.expectEqual(@as(u32, 300), engine_celebration_ticks());
    engine_step();
    try std.testing.expectEqual(@as(u32, 299), engine_celebration_ticks());
    engine_reset();
    try std.testing.expectEqual(@as(u32, 0), engine_celebration_ticks());
}
test "stadium geometry fits the reusable vertex buffer across reaction frames" {
    engine_reset();
    celebration_ticks = 300;
    for (0..120) |_| {
        engine_step();
        try std.testing.expect(count > 0 and count <= max_vertices and count % 3 == 0);
    }
}

test "garments deform only while moving and remain bounded" {
    const idle = Player{};
    const moving = Player{ .moving = true, .vx = 6, .stride = 0.7 };
    const first = cloth_depth(moving, 0.05, 1.13, 0.16);
    const next = cloth_depth(Player{ .moving = true, .vx = 6, .stride = 1.1 }, 0.05, 1.13, 0.16);
    try std.testing.expectApproxEqAbs(@as(f32, 0.16), cloth_depth(idle, 0.05, 1.13, 0.16), 0.00001);
    try std.testing.expect(@abs(first - next) > 0.001);
    try std.testing.expect(@abs(first - 0.16) <= 0.0251);
    try std.testing.expect(@abs(cloth_depth(moving, -0.1, 0.7, 0.15) - 0.15) <= 0.0251);
}

test "garment mesh vertex positions change with player movement" {
    const saved_count = count;
    count = 0;
    garment(Player{}, 0.3, 0.84, 1.42, 0.16, 0.1, 0.4, 0.8);
    const idle_z = vertices[0].z;
    const vertex_count = count;
    count = 0;
    garment(Player{ .moving = true, .vx = 6, .stride = 0.7 }, 0.3, 0.84, 1.42, 0.16, 0.1, 0.4, 0.8);
    try std.testing.expectEqual(vertex_count, count);
    try std.testing.expect(@abs(vertices[0].z - idle_z) > 0.0001);
    count = saved_count;
}
test "limb mesh radius changes with pose muscle scale" {
    const saved_count = count;
    count = 0;
    skin_limb(0, 0.65, 0, 0.39, 0.02, 0.10, 0.6);
    const relaxed_x = vertices[1].x;
    const vertex_count = count;
    count = 0;
    skin_limb(0, 0.65, 0, 0.39, 0.02, 0.108, 0.6);
    try std.testing.expectEqual(vertex_count, count);
    try std.testing.expect(@abs(vertices[1].x) > @abs(relaxed_x));
    count = saved_count;
}

test "embedded detailed head is bounded and produces skin vertices" {
    try std.testing.expect(head_data.len > 0 and head_data.len % 60 == 0);
    const saved_count = count;
    count = 0;
    detailed_head(Player{}, 0, 0.7);
    try std.testing.expectEqual(@as(u32, @intCast(head_data.len / 20)), count);
    try std.testing.expect(count < 7000);
    for (vertices[0..count]) |vertex| {
        try std.testing.expect(std.math.isFinite(vertex.x) and std.math.isFinite(vertex.y) and std.math.isFinite(vertex.z));
        try std.testing.expect(vertex.material == 3 and vertex.u >= 0 and vertex.u <= 1 and vertex.v >= 0 and vertex.v <= 1);
    }
    count = saved_count;
}
