const std = @import("std");
const Vec = @import("ball.zig").Vec;
pub const Side = enum(u32) { home, away };
pub const Decision = enum(u32) { none, home_goal, away_goal, home_throw, away_throw, home_corner, away_corner, home_goal_kick, away_goal_kick };
// Mirrors MatchEngine.HandleGoalAndOut's ordering and thresholds.
pub fn classify(previous: Vec, p: Vec, last_touch: ?Side) Decision {
    const inside = @abs(p.x) < 3.66 - 0.11 * 0.5 and p.y < 2.44;
    if (previous.z > -52.5 and p.z <= -52.5 and inside) return .away_goal;
    if (previous.z < 52.5 and p.z >= 52.5 and inside) return .home_goal;
    if (p.z < -52.61) return if (last_touch != null and last_touch.? == .home) .away_corner else .home_goal_kick;
    if (p.z > 52.61) return if (last_touch != null and last_touch.? == .away) .home_corner else .away_goal_kick;
    if (@abs(p.x) > 34.11) return if (last_touch != null and last_touch.? == .home) .away_throw else .home_throw;
    return .none;
}
test "goal line, touchline and last touch decisions" {
    const t = std.testing;
    try t.expectEqual(Decision.home_goal, classify(.{ .z = 52.4 }, .{ .z = 52.6, .y = 1 }, .home));
    try t.expectEqual(Decision.none, classify(.{ .z = 52.4 }, .{ .z = 52.5, .y = 3 }, .home));
    try t.expectEqual(Decision.away_goal_kick, classify(.{ .z = 52.5 }, .{ .x = 5, .z = 52.7 }, .home));
    try t.expectEqual(Decision.home_corner, classify(.{ .z = 52.5 }, .{ .x = 5, .z = 52.7 }, .away));
    try t.expectEqual(Decision.away_throw, classify(.{}, .{ .x = 34.2 }, .home));
    try t.expectEqual(Decision.home_throw, classify(.{}, .{ .x = -34.2 }, null));
}
