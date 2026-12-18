const std = @import("std");
const dt: f32 = 1.0 / 60.0;
fn length(x: f32, z: f32) f32 {
    return @sqrt(x * x + z * z);
}
fn clamp(x: f32, lo: f32, hi: f32) f32 {
    return @max(lo, @min(hi, x));
}
pub const Player = struct {
    x: f32 = 0,
    z: f32 = 0,
    home_x: f32 = 0,
    home_z: f32 = 0,
    vx: f32 = 0,
    vz: f32 = 0,
    stamina: f32 = 100,
    stride: f32 = 0,
    moving: bool = false,
    // Default attributes match PlayerAgent.cs. Attribute variation is not yet ported.
    const pace: f32 = 0.65;
    const acceleration: f32 = 0.65;
    const stamina_rating: f32 = 0.65;
    pub fn sprintSpeed(self: Player) f32 {
        return (5.1 + pace * 2.7) * (0.72 + 0.28 * clamp(self.stamina / 100, 0, 1));
    }
    fn staminaTick(self: *Player, sprinting: bool, resting: bool) void {
        const drain: f32 = (if (sprinting) @as(f32, 0.85) else @as(f32, 0.28)) * (1.25 - stamina_rating * 0.5);
        const recovery: f32 = if (resting) 1.15 else 0.42;
        self.stamina = clamp(self.stamina + (recovery - drain) * dt, 0, 100);
    }
    fn approach(self: *Player, desired_x: f32, desired_z: f32, limit: f32) void {
        var dx = desired_x - self.vx;
        var dz = desired_z - self.vz;
        const d = length(dx, dz);
        if (d > limit) {
            dx = dx / d * limit;
            dz = dz / d * limit;
        }
        self.vx += dx;
        self.vz += dz;
    }
    fn integrate(self: *Player) void {
        const ox = self.x;
        const oz = self.z;
        self.x = clamp(self.x + self.vx * dt, -33.5, 33.5);
        self.z = clamp(self.z + self.vz * dt, -52, 52);
        const travel = length(self.x - ox, self.z - oz);
        self.stride += travel;
        self.moving = travel > 0.001;
    }
    // Mirrors the original MoveManual acceleration and stamina rules.
    pub fn manual(self: *Player, x: f32, z: f32, sprint: bool) void {
        const d = length(x, z);
        const magnitude = @min(1, d);
        const speed = self.sprintSpeed() * (if (sprint) @as(f32, 1) else @as(f32, 0.58)) * magnitude;
        if (d > 0.001) self.approach(x / d * speed, z / d * speed, (7 + acceleration * 9) * dt) else self.approach(0, 0, 18 * dt);
        self.integrate();
        self.staminaTick(sprint and magnitude > 0.5, magnitude < 0.1);
    }
    // AI still chooses simplified targets. Steering now eases in/out like PlayerAgent.
    pub fn steer(self: *Player, tx: f32, tz: f32, sprint: bool) void {
        const dx = tx - self.x;
        const dz = tz - self.z;
        const d = length(dx, dz);
        var speed: f32 = 0;
        if (d > 0.12) speed = self.sprintSpeed() * (if (sprint) @as(f32, 1) else @as(f32, 0.58)) * clamp(d / 1.2, 0, 1);
        const vx = if (d > 0.0001) dx / d * speed else 0;
        const vz = if (d > 0.0001) dz / d * speed else 0;
        self.approach(vx, vz, (6.5 + acceleration * 7.5) * (if (sprint) @as(f32, 1) else @as(f32, 0.8)) * dt);
        self.integrate();
        self.staminaTick(sprint or length(self.vx, self.vz) > self.sprintSpeed() * 0.58 * 0.95, d < 0.4);
    }
};
test "manual movement accelerates, decelerates and sprint drains stamina" {
    var p = Player{};
    p.manual(1, 0, true);
    try std.testing.expect(p.vx > 0 and p.vx < p.sprintSpeed());
    for (0..600) |_| p.manual(1, 0, true);
    try std.testing.expect(p.stamina < 100);
    const before = p.vx;
    p.manual(0, 0, false);
    try std.testing.expect(p.vx < before);
    const tired = p.stamina;
    for (0..600) |_| p.manual(0, 0, false);
    try std.testing.expect(p.stamina > tired);
}
test "steering approaches its target without unbounded overshoot" {
    var p = Player{};
    for (0..300) |_| p.steer(2, 0, false);
    try std.testing.expect(@abs(p.x - 2) < 0.3);
}
