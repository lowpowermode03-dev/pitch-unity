const std = @import("std");
const Ball = @import("ball.zig").Ball;
const collision = @import("collision.zig");
const Player = @import("movement.zig").Player;
const rules = @import("rules.zig");
const Vertex = extern struct { x: f32, y: f32, z: f32, r: f32, g: f32, b: f32, material: f32 };
const max_vertices = 16384;
const dt: f32 = 1.0 / 60.0;
var vertices: [max_vertices]Vertex = undefined;
var count: u32 = 0;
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
    return .{ .x = x, .y = y, .z = z, .r = r, .g = g, .b = b, .material = if (y == 0 and r == 0.075) 1 else 0 };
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
fn ring(cx: f32, cz: f32, radius: f32, width: f32, r: f32, g: f32, b: f32) void {
    for (0..32) |i| {
        const a: f32 = @as(f32, @floatFromInt(i)) * 2 * std.math.pi / 32;
        const next: f32 = @as(f32, @floatFromInt(i + 1)) * 2 * std.math.pi / 32;
        quad(v(cx + @cos(a) * (radius - width), 0.03, cz + @sin(a) * (radius - width), r, g, b), v(cx + @cos(a) * radius, 0.03, cz + @sin(a) * radius, r, g, b), v(cx + @cos(next) * radius, 0.03, cz + @sin(next) * radius, r, g, b), v(cx + @cos(next) * (radius - width), 0.03, cz + @sin(next) * (radius - width), r, g, b));
    }
}
fn shirt_mark(x: f32, y: f32, z: f32, width: f32, height: f32) void {
    quad(v(x, y, z, 0.95, 0.95, 0.88), v(x + width, y, z, 0.95, 0.95, 0.88), v(x + width, y + height, z, 0.95, 0.95, 0.88), v(x, y + height, z, 0.95, 0.95, 0.88));
}
fn shirt_digit(x: f32, z: f32, n: usize) void {
    const masks = [10]u8{ 0b0111111, 0b0000110, 0b1011011, 0b1001111, 0b1100110, 0b1101101, 0b1111101, 0b0000111, 0b1111111, 0b1101111 };
    const m = masks[n % 10];
    const y: f32 = 1.02;
    const w: f32 = 0.10;
    const h: f32 = 0.17;
    const t: f32 = 0.018;
    if (m & 1 != 0) shirt_mark(x, y + h, z, w, t);
    if (m & 2 != 0) shirt_mark(x + w - t, y + h / 2, z, t, h / 2);
    if (m & 4 != 0) shirt_mark(x + w - t, y, z, t, h / 2);
    if (m & 8 != 0) shirt_mark(x, y, z, w, t);
    if (m & 16 != 0) shirt_mark(x, y, z, t, h / 2);
    if (m & 32 != 0) shirt_mark(x, y + h / 2, z, t, h / 2);
    if (m & 64 != 0) shirt_mark(x, y + h / 2, z, w, t);
}
fn figure(p: Player, i: usize) void {
    const x = p.x;
    const z = p.z;
    const r: f32 = if (i < 11) 0.12 else 0.83;
    const g: f32 = if (i < 11) 0.38 else 0.17;
    const b: f32 = if (i < 11) 0.85 else 0.12;
    // A simple distance-driven gait moves rigid body parts. This is not cloth simulation or a rig.
    const swing: f32 = if (p.moving) @sin(p.stride * 4.5) * 0.18 else 0;
    prism(x - 0.30, 0.84, z - 0.16, x + 0.30, 1.42, z + 0.16, r, g, b);
    // Procedural shirt numbers and a neutral, non-official crest.
    const number = i % 11 + 1;
    for ([_]f32{ z - 0.162, z + 0.162 }) |face| {
        if (number >= 10) shirt_digit(x - 0.115, face, number / 10);
        shirt_digit(if (number >= 10) x + 0.015 else x - 0.05, face, number % 10);
        shirt_mark(x - 0.23, 1.29, face, 0.075, 0.075);
    }
    prism(x - 0.28, 0.63, z - 0.15, x + 0.28, 0.85, z + 0.15, 0.10, 0.12, 0.15);
    prism(x - 0.26, 0.08, z - 0.11 + swing, x - 0.06, 0.64, z + 0.11 + swing, 0.82, 0.84, 0.78);
    prism(x + 0.06, 0.08, z - 0.11 - swing, x + 0.26, 0.64, z + 0.11 - swing, 0.82, 0.84, 0.78);
    prism(x - 0.48, 0.92, z - 0.12 - swing, x - 0.30, 1.35, z + 0.12 - swing, r, g, b);
    prism(x + 0.30, 0.92, z - 0.12 + swing, x + 0.48, 1.35, z + 0.12 + swing, r, g, b);
    // Generic procedural heads, not representations of actual players.
    const skin: f32 = 0.56 + @as(f32, @floatFromInt(i % 4)) * 0.07;
    prism(x - 0.15, 1.43, z - 0.14, x + 0.15, 1.73, z + 0.14, skin, skin * 0.70, skin * 0.52);
    const hair: f32 = if (i % 3 == 0) 0.25 else 0.09;
    prism(x - 0.16, 1.68, z - 0.15, x + 0.16, 1.79, z + 0.15, hair, hair * 0.72, hair * 0.50);
}
fn ball_mesh(x: f32, y: f32, z: f32) void {
    const r: f32 = 0.28;
    const top = v(x, y + r, z, 1, 1, 0.96);
    const bottom = v(x, y - r, z, 0.56, 0.58, 0.55);
    const a = v(x - r, y, z, 0.85, 0.86, 0.82);
    const b = v(x, y, z - r, 0.72, 0.74, 0.71);
    const c = v(x + r, y, z, 0.9, 0.91, 0.86);
    const d = v(x, y, z + r, 0.78, 0.8, 0.76);
    triangle(top, a, b);
    triangle(top, b, c);
    triangle(top, c, d);
    triangle(top, d, a);
    triangle(bottom, b, a);
    triangle(bottom, c, b);
    triangle(bottom, d, c);
    triangle(bottom, a, d);
}
fn stadium() void {
    // Tiered stands and boards are deliberately low-detail procedural geometry.
    for ([_]f32{ -1, 1 }) |side| {
        for (0..3) |tier| {
            const t: f32 = @floatFromInt(tier);
            const x = side * (39 + t * 2.4);
            prism(@min(x, x + side * 2.2), t * 1.0, -54, @max(x, x + side * 2.2), t * 1.0 + 0.8, 54, 0.23 + t * 0.035, 0.27 + t * 0.035, 0.27 + t * 0.035);
        }
        // Crowd billboards on the sideline tiers. Animated waves intensify after goals.
        for (0..3) |tier| {
            const t: f32 = @floatFromInt(tier);
            const x_crowd = side * (39.35 + t * 2.4);
            const y_base = t + 0.82;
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
        for (0..3) |tier| {
            const t: f32 = @floatFromInt(tier);
            const z_end = side * (58 + t * 2.1);
            prism(-35, t * 0.9, @min(z_end, z_end + side * 1.9), 35, t * 0.9 + 0.75, @max(z_end, z_end + side * 1.9), 0.24, 0.28, 0.27);
            for (0..24) |seat| {
                const x_end = -33.0 + @as(f32, @floatFromInt(seat)) * 2.85;
                const phase = @as(f32, @floatFromInt((seat * 11 + tier * 7) % 31)) * 0.4 + @as(f32, @floatFromInt(ticks % 360)) * 0.045;
                const lift: f32 = if (celebration_ticks > 0) @max(0, @sin(phase)) * 0.25 else 0;
                const red: f32 = if ((seat + tier) % 2 == 0) 0.68 else 0.16;
                const blue: f32 = if ((seat + tier) % 2 == 0) 0.15 else 0.60;
                quad(v(x_end - 0.35, t * 0.9 + 0.78, z_end, red, 0.25, blue), v(x_end + 0.35, t * 0.9 + 0.78, z_end, red, 0.25, blue), v(x_end + 0.35, t * 0.9 + 1.53 + lift, z_end, red, 0.25, blue), v(x_end - 0.35, t * 0.9 + 1.53 + lift, z_end, red, 0.25, blue));
                quad(v(x_end - 0.17, t * 0.9 + 1.53 + lift, z_end, 0.70, 0.51, 0.40), v(x_end + 0.17, t * 0.9 + 1.53 + lift, z_end, 0.70, 0.51, 0.40), v(x_end + 0.17, t * 0.9 + 1.83 + lift, z_end, 0.70, 0.51, 0.40), v(x_end - 0.17, t * 0.9 + 1.83 + lift, z_end, 0.70, 0.51, 0.40));
            }
        }
        // Stand canopy, supports, and basic floodlights.
        prism(@min(side * 38, side * 47), 6.6, -54, @max(side * 38, side * 47), 7.0, 54, 0.30, 0.34, 0.33);
        for ([_]f32{ -46, 0, 46 }) |pz| {
            const px = side * 46;
            prism(px - 0.15, 0, pz - 0.15, px + 0.15, 6.6, pz + 0.15, 0.33, 0.36, 0.36);
            prism(@min(side * 35, side * 37), 7.2, pz - 1, @max(side * 35, side * 37), 7.8, pz + 1, 0.94, 0.91, 0.72);
        }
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
    for (players, 0..) |p, i| {
        if (i != selected) figure(p, i);
    }
    ball_mesh(ball.position.x, @max(0.28, ball.position.y), ball.position.z);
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
export fn engine_stamina() f32 {
    return players[selected].stamina;
}
export fn engine_camera_x() f32 {
    return players[selected].x;
}
export fn engine_camera_z() f32 {
    return players[selected].z;
}
export fn engine_camera_yaw() f32 {
    return camera_yaw;
}
export fn engine_camera_pitch() f32 {
    return camera_pitch;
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
            const wx = input_x * @cos(camera_yaw) + input_z * @sin(camera_yaw);
            const wz = -input_x * @sin(camera_yaw) + input_z * @cos(camera_yaw);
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
        ball.position.x = players[i].x + (if (i == selected) @sin(camera_yaw) * 0.8 else 0);
        ball.position.z = players[i].z + (if (i == selected) @cos(camera_yaw) * 0.8 else dir * 0.8);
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
        if (carrier >= 0 and i == selected and action & 2 != 0) kick(@sin(camera_yaw), @cos(camera_yaw), 30) else if (carrier >= 0 and i == selected and action & 1 != 0) pass(i) else if (carrier >= 0 and i >= 11 and cooldown == 0) {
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
    return 4;
}
test "match state resets and fixed ticks advance" {
    engine_reset();
    try std.testing.expectEqual(@as(u32, 0), engine_ticks());
    try std.testing.expect(count > 0 and count < max_vertices);
    const x = players[10].x;
    engine_input(1, 0, 0);
    for (0..60) |_| engine_step();
    try std.testing.expectEqual(@as(u32, 60), engine_ticks());
    try std.testing.expect(players[selected].x != x or selected != 10);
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
