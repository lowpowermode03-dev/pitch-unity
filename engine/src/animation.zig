const std = @import("std");
// Kinematic prototype: one gait phase driven by distance travelled. This is
// not scanned motion, skeletal skinning, muscle simulation, or foot IK.
pub const Limb = struct { knee_z: f32, ankle_z: f32, foot_lift: f32, arm_z: f32, muscle_scale: f32 };
pub const Pose = struct { left: Limb, right: Limb };
fn limb(phase: f32, amount: f32) Limb {
    const swing = @sin(phase) * amount;
    return .{
        .knee_z = swing * 0.11,
        .ankle_z = swing * 0.20,
        .foot_lift = @max(0, @sin(phase)) * amount * 0.08,
        .arm_z = -swing * 0.15,
        .muscle_scale = 1.0 + amount * 0.08 * @max(0, @cos(phase)),
    };
}
pub fn sample(stride: f32, speed: f32) Pose {
    const amount = @max(0, @min(1, speed / 6.85));
    const phase = stride * 5.5;
    return .{ .left = limb(phase, amount), .right = limb(phase + std.math.pi, amount) };
}
test "idle is neutral, running varies limbs and stays bounded" {
    const idle = sample(4, 0);
    try std.testing.expectEqual(@as(f32, 0), idle.left.ankle_z);
    try std.testing.expectEqual(@as(f32, 0), idle.right.foot_lift);
    const run = sample(0.25, 7);
    try std.testing.expect(run.left.ankle_z > 0 and run.right.ankle_z < 0);
    try std.testing.expect(run.left.foot_lift >= 0 and run.left.foot_lift <= 0.08);
    try std.testing.expect(run.left.muscle_scale >= 1 and run.left.muscle_scale <= 1.08);
}
