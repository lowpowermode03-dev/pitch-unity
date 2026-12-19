const std = @import("std");

// Fixed-step sideline camera. It follows the action along the touchline and
// does not depend on render frame rate. This is not a broadcast director.
pub const Camera = struct {
    follow_z: f32 = 0,
    pub fn reset(self: *Camera, player_z: f32, ball_z: f32) void {
        self.follow_z = target(player_z, ball_z);
    }
    pub fn step(self: *Camera, player_z: f32, ball_z: f32) void {
        self.follow_z += (target(player_z, ball_z) - self.follow_z) * 0.025;
    }
    fn target(player_z: f32, ball_z: f32) f32 {
        return std.math.clamp(player_z * 0.35 + ball_z * 0.65, -38, 38);
    }
};

test "sideline tracking is bounded, smooth, and deterministic" {
    var a = Camera{};
    var b = Camera{};
    a.reset(0, 0);
    b.reset(0, 0);
    a.step(50, 50);
    b.step(50, 50);
    try std.testing.expect(a.follow_z > 0 and a.follow_z < 38);
    try std.testing.expectEqual(a.follow_z, b.follow_z);
    for (0..1000) |_| a.step(1000, 1000);
    try std.testing.expect(a.follow_z <= 38);
}
