const std = @import("std");
// Translation of Core/BallPhysics.cs. Keep constants and operation order visible
// for future differential tests against the C# reference.
pub const radius: f32 = 0.11;
pub const Vec = struct {
    x: f32 = 0,
    y: f32 = 0,
    z: f32 = 0,
    fn add(a: Vec, b: Vec) Vec {
        return .{ .x = a.x + b.x, .y = a.y + b.y, .z = a.z + b.z };
    }
    fn scale(a: Vec, s: f32) Vec {
        return .{ .x = a.x * s, .y = a.y * s, .z = a.z * s };
    }
    fn len(a: Vec) f32 {
        return @sqrt(a.x * a.x + a.y * a.y + a.z * a.z);
    }
    fn cross(a: Vec, b: Vec) Vec {
        return .{ .x = a.y * b.z - a.z * b.y, .y = a.z * b.x - a.x * b.z, .z = a.x * b.y - a.y * b.x };
    }
    fn reflect(a: Vec, n: Vec) Vec {
        return a.add(n.scale(-2 * (a.x * n.x + a.y * n.y + a.z * n.z)));
    }
};
pub const Result = struct { bounced: bool = false, post: bool = false, crossbar: bool = false };
pub const Ball = struct {
    position: Vec = .{ .y = radius },
    previous: Vec = .{ .y = radius },
    velocity: Vec = .{},
    spin: Vec = .{},
    grounded: bool = true,
    pub fn reset(self: *Ball, p: Vec) void {
        self.* = .{ .position = p, .previous = p };
    }
    pub fn kick(self: *Ball, velocity: Vec, spin: Vec) void {
        self.velocity = velocity;
        self.spin = spin;
        self.grounded = false;
    }
    pub fn step(self: *Ball, dt: f32) Result {
        var result = Result{};
        if (dt <= 0) return result;
        self.previous = self.position;
        var accel = Vec{ .y = -9.81 };
        const speed = self.velocity.len();
        if (speed > 0.01) {
            accel = accel.add(self.velocity.scale(-0.0032 * speed));
            accel = accel.add(Vec.cross(self.spin, self.velocity).scale(0.00055));
        }
        self.velocity = self.velocity.add(accel.scale(dt));
        self.position = self.position.add(self.velocity.scale(dt));
        if (self.position.y <= radius) {
            self.position.y = radius;
            if (self.velocity.y < -0.35) {
                result.bounced = true;
                self.velocity.y = -self.velocity.y * 0.62;
                const flat = @sqrt(self.velocity.x * self.velocity.x + self.velocity.z * self.velocity.z);
                if (flat > 0.1) {
                    self.spin = self.spin.add(.{ .x = self.velocity.z / flat * flat * 0.35, .z = -self.velocity.x / flat * flat * 0.35 });
                    self.velocity.x *= 0.86;
                    self.velocity.z *= 0.86;
                }
            } else {
                self.velocity.y = 0;
                self.grounded = true;
            }
            if (self.grounded) {
                const flat = @sqrt(self.velocity.x * self.velocity.x + self.velocity.z * self.velocity.z);
                if (flat > 0.001) {
                    const new_flat = @max(0, flat - (0.42 + flat * 0.055) * dt);
                    self.velocity.x = self.velocity.x / flat * new_flat;
                    self.velocity.z = self.velocity.z / flat * new_flat;
                } else {
                    self.velocity = .{};
                }
                const new_flat = @sqrt(self.velocity.x * self.velocity.x + self.velocity.z * self.velocity.z);
                if (new_flat > 0.01) {
                    const rolling = Vec{ .x = self.velocity.z / radius, .z = -self.velocity.x / radius };
                    self.spin = self.spin.scale(0.65).add(rolling.scale(0.35));
                }
            }
        } else self.grounded = false;
        self.spin = self.spin.scale(@max(0, 1 - 1.1 * dt));
        // Preserve the reference's frame collision, including its crossbar
        // approximation near the posts. Do not silently claim a full cylinder.
        for ([_]f32{ -52.5, 52.5 }) |line| {
            if (@abs(self.position.z - line) > radius + 0.06 + 0.4) continue;
            for ([_]f32{ -3.66, 3.66 }) |post| {
                const dx = self.position.x - post;
                const dz = self.position.z - line;
                const d = @sqrt(dx * dx + dz * dz);
                const combined = radius + 0.06;
                if (d < combined and self.position.y < 2.44 + radius) {
                    const normal = if (d > 0.00001) Vec{ .x = dx / d, .z = dz / d } else Vec{ .z = 1 };
                    self.position.x = post + normal.x * combined;
                    self.position.z = line + normal.z * combined;
                    self.velocity = self.velocity.reflect(normal).scale(0.74);
                    self.spin = self.spin.scale(0.7);
                    result.post = true;
                }
                const bx = self.position.x - post;
                const by = self.position.y - 2.44;
                const radial = @sqrt(bx * bx + by * by);
                if (radial < combined and @abs(self.position.z - line) < combined) {
                    const normal = if (radial > 0.00001) Vec{ .x = bx / radial, .y = by / radial } else Vec{ .y = 1 };
                    self.position.x = post + normal.x * combined;
                    self.position.y = 2.44 + normal.y * combined;
                    self.velocity = self.velocity.reflect(normal).scale(0.72);
                    result.crossbar = true;
                    result.post = true;
                }
            }
        }
        return result;
    }
};
test "reference scenarios: settle bounce spin and post" {
    var rolling = Ball{};
    rolling.kick(.{ .x = 12, .y = 0.5 }, .{});
    for (0..1800) |_| _ = rolling.step(1.0 / 60.0);
    try std.testing.expect(@abs(rolling.velocity.x) < 0.25);
    try std.testing.expectApproxEqAbs(radius, rolling.position.y, 0.02);
    var drop = Ball{ .position = .{ .y = 2 } };
    var bounced = false;
    for (0..90) |_| {
        const r = drop.step(1.0 / 60.0);
        bounced = bounced or r.bounced;
    }
    try std.testing.expect(bounced);
    var straight = Ball{};
    var curled = Ball{};
    straight.kick(.{ .x = 20, .y = 2 }, .{});
    curled.kick(.{ .x = 20, .y = 2 }, .{ .y = 30 });
    for (0..60) |_| {
        _ = straight.step(1.0 / 60.0);
        _ = curled.step(1.0 / 60.0);
    }
    try std.testing.expect(@abs(curled.position.z - straight.position.z) > 0.05);
    var post = Ball{ .position = .{ .x = 3.63, .y = 0.6, .z = 52.3 }, .velocity = .{ .z = 8 } };
    try std.testing.expect(post.step(1.0 / 60.0).post);
}
