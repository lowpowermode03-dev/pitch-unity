const std = @import("std");
const Vertex = extern struct { x: f32, y: f32, z: f32, r: f32, g: f32, b: f32 };
const Player = struct { x: f32 = 0, z: f32 = 0, home_x: f32 = 0, home_z: f32 = 0 };
const max_vertices = 4096;
const dt: f32 = 1.0 / 60.0;
var vertices: [max_vertices]Vertex = undefined;
var count: u32 = 0;
var players: [22]Player = undefined;
var ticks: u32 = 0;
var home_score: u32 = 0;
var away_score: u32 = 0;
var ball_x: f32 = 0;
var ball_z: f32 = 0;
var ball_vx: f32 = 0;
var ball_vz: f32 = 0;
var carrier: i32 = -1;
var selected: u32 = 10;
var input_x: f32 = 0;
var input_z: f32 = 0;
var action: u32 = 0;
var cooldown: u32 = 0;
const slots = [11][2]f32{ .{0,-48}, .{-23,-33}, .{-8,-36}, .{8,-36}, .{23,-33}, .{-22,-15}, .{-7,-18}, .{7,-18}, .{22,-15}, .{-9,-4}, .{9,-4} };
fn length(x: f32, z: f32) f32 { return @sqrt(x*x + z*z); }
fn clamp(x: f32, lo: f32, hi: f32) f32 { return @max(lo, @min(hi, x)); }
fn setup() void {
    for (0..22) |i| {
        const side: f32 = if (i < 11) 1 else -1;
        players[i] = .{ .x = slots[i % 11][0] * side, .z = slots[i % 11][1] * side, .home_x = slots[i % 11][0] * side, .home_z = slots[i % 11][1] * side };
    }
    ball_x = 0; ball_z = 0; ball_vx = 0; ball_vz = 0; carrier = -1; selected = 10; cooldown = 60;
}
fn nearest(start: usize, end: usize) usize {
    var best = start; var distance: f32 = 1e10;
    for (start..end) |i| { const d = length(players[i].x-ball_x, players[i].z-ball_z); if (d < distance) { distance = d; best = i; } }
    return best;
}
fn move(i: usize, tx: f32, tz: f32, speed: f32) void {
    const dx = tx - players[i].x; const dz = tz - players[i].z; const d = length(dx,dz);
    if (d > 0.01) { const step = @min(d, speed * dt); players[i].x = clamp(players[i].x + dx/d*step, -33.5,33.5); players[i].z = clamp(players[i].z + dz/d*step, -52,52); }
}
fn kick(dx: f32, dz: f32, speed: f32) void {
    const d = length(dx,dz); if (d < 0.001) return;
    ball_vx = dx / d * speed; ball_vz = dz / d * speed; carrier = -1; cooldown = 22;
}
fn pass(i: usize) void {
    const team_start: usize = if (i < 11) 0 else 11;
    const direction: f32 = if (i < 11) 1 else -1;
    var best: usize = i; var best_score: f32 = -1e10;
    for (team_start..team_start+11) |j| {
        if (j == i or j % 11 == 0) continue;
        const dx = players[j].x - players[i].x; const dz = players[j].z - players[i].z;
        const d = length(dx,dz); if (d < 1 or d > 40) continue;
        const score = dz * direction * 0.65 - d * 0.35;
        if (score > best_score) { best_score = score; best = j; }
    }
    if (best != i) kick(players[best].x - ball_x, players[best].z - ball_z, 19);
}
fn triangle(a: Vertex, b: Vertex, c: Vertex) void { std.debug.assert(count + 3 <= max_vertices); vertices[count]=a; vertices[count+1]=b; vertices[count+2]=c; count+=3; }
fn v(x:f32,y:f32,z:f32,r:f32,g:f32,b:f32) Vertex { return .{.x=x,.y=y,.z=z,.r=r,.g=g,.b=b}; }
fn quad(a:Vertex,b:Vertex,c:Vertex,d:Vertex) void { triangle(a,b,c); triangle(a,c,d); }
fn ground(x1:f32,z1:f32,x2:f32,z2:f32,y:f32,r:f32,g:f32,b:f32) void { quad(v(x1,y,z1,r,g,b),v(x2,y,z1,r,g,b),v(x2,y,z2,r,g,b),v(x1,y,z2,r,g,b)); }
fn box(x:f32,z:f32,w:f32,h:f32,r:f32,g:f32,b:f32) void {
    quad(v(x-w,0,z-w,r,g,b),v(x+w,0,z-w,r,g,b),v(x+w,h,z-w,r,g,b),v(x-w,h,z-w,r,g,b));
    quad(v(x+w,0,z-w,r*0.8,g*0.8,b*0.8),v(x+w,0,z+w,r*0.8,g*0.8,b*0.8),v(x+w,h,z+w,r*0.8,g*0.8,b*0.8),v(x+w,h,z-w,r*0.8,g*0.8,b*0.8));
    quad(v(x-w,h,z-w,r,g,b),v(x+w,h,z-w,r,g,b),v(x+w,h,z+w,r,g,b),v(x-w,h,z+w,r,g,b));
}
fn scene() void {
    count=0; ground(-38,-57,38,57,-0.03,0.055,0.15,0.12);
    for (0..10) |i| { const z: f32 = -52.5 + @as(f32,@floatFromInt(i))*10.5; const light: f32 = if(i%2==0) 0.34 else 0.29; ground(-34,z,34,z+10.5,0,0.075,light,0.16); }
    ground(-34,-52.5,34,-52.25,0.02,0.85,0.9,0.8); ground(-34,52.25,34,52.5,0.02,0.85,0.9,0.8);
    ground(-34,-52.5,-33.75,52.5,0.02,0.85,0.9,0.8); ground(33.75,-52.5,34,52.5,0.02,0.85,0.9,0.8); ground(-34,-0.12,34,0.12,0.02,0.85,0.9,0.8);
    for ([_]f32{-1,1}) |side| { const z=side*52.5; ground(-3.66,z-0.15,3.66,z+0.15,0.04,0.95,0.95,0.95); ground(-20.16,side*36,20.16,side*36+0.2,0.02,0.85,0.9,0.8); }
    for (players,0..) |p,i| {
        if (i == selected) ground(p.x-1.5,p.z-1.5,p.x+1.5,p.z+1.5,0.03,0.95,0.8,0.15);
        if (i < 11) box(p.x,p.z,0.75,2.3,0.18,0.48,0.95) else box(p.x,p.z,0.75,2.3,0.96,0.35,0.22);
    }
    box(ball_x,ball_z,0.45,0.9,0.96,0.96,0.86);
}
export fn engine_reset() void { ticks=0; home_score=0; away_score=0; input_x=0; input_z=0; action=0; setup(); scene(); }
export fn engine_input(x:f32,z:f32,buttons:u32) void { input_x=clamp(x,-1,1); input_z=clamp(z,-1,1); action |= buttons; }
export fn engine_step() void {
    if (ticks >= 60*180) return;
    ticks += 1; if (cooldown>0) cooldown-=1;
    selected=if (carrier >= 0 and carrier < 11) @intCast(carrier) else @intCast(nearest(1,11));
    const away_chaser=nearest(12,22);
    for (0..22) |i| {
        if (i == selected) {
            const d=length(input_x,input_z); if(d>0.05) move(i,players[i].x+input_x/d*10,players[i].z+input_z/d*10,8);
        } else if (@as(i32,@intCast(i)) == carrier) {
            const dir: f32 = if(i<11) 1 else -1; move(i,players[i].x*0.9,dir*52,6.4);
        } else if ((i==away_chaser or (i==nearest(1,11) and i!=selected)) and carrier != @as(i32,@intCast(i))) {
            move(i,ball_x,ball_z,6.8);
        } else if (i%11==0) {
            const goal: f32 = if(i<11) -49 else 49; move(i,clamp(ball_x*0.35,-3.5,3.5),goal,5);
        } else {
            move(i,clamp(players[i].home_x+ball_x*0.22,-30,30),clamp(players[i].home_z+ball_z*0.28,-48,48),4.8);
        }
    }
    if (carrier >= 0) {
        const i: usize=@intCast(carrier); const dir: f32=if(i<11) 1 else -1;
        ball_x=players[i].x; ball_z=players[i].z+dir*1.1;
        if(i==selected and action & 2 != 0) kick(input_x*12, if(@abs(input_z)>0.1) input_z*25 else 25, 30)
        else if(i==selected and action & 1 != 0) pass(i)
        else if(i>=11 and cooldown==0) {
            if(ball_z < -27) kick(-ball_x,-52.5-ball_z,27) else if(ticks%150==0) pass(i);
        }
        if(carrier>=0 and cooldown==0) {
            const other=if(i<11) nearest(11,22) else nearest(0,11);
            if(length(players[other].x-players[i].x,players[other].z-players[i].z)<1.3) { carrier=@intCast(other); cooldown=45; }
        }
    } else {
        ball_x+=ball_vx*dt; ball_z+=ball_vz*dt; ball_vx*=0.992; ball_vz*=0.992;
        if (@abs(ball_x)>33.7) { ball_x=clamp(ball_x,-33.7,33.7); ball_vx *= -0.7; }
        if (@abs(ball_z)>52.5) {
            if (@abs(ball_x)<3.66) { if(ball_z>0) home_score+=1 else away_score+=1; setup(); }
            else { ball_z=clamp(ball_z,-52.4,52.4); ball_vz *= -0.7; }
        }
        if(cooldown==0) { const h=nearest(0,11); const a=nearest(11,22); const dh=length(players[h].x-ball_x,players[h].z-ball_z); const da=length(players[a].x-ball_x,players[a].z-ball_z); if(@min(dh,da)<1.4) { carrier=@intCast(if(dh<da) h else a); cooldown=30; ball_vx=0; ball_vz=0; } }
    }
    action=0; scene();
}
export fn engine_ticks() u32 { return ticks; }
export fn engine_home_score() u32 { return home_score; }
export fn engine_away_score() u32 { return away_score; }
export fn engine_vertices_ptr() [*]const Vertex { return &vertices; }
export fn engine_vertex_count() u32 { return count; }
export fn engine_vertex_stride() u32 { return @sizeOf(Vertex); }
export fn engine_api_version() u32 { return 2; }
test "match state resets and fixed ticks advance" {
    engine_reset(); try std.testing.expectEqual(@as(u32,0),engine_ticks()); try std.testing.expect(count > 0 and count < max_vertices);
    const x=players[10].x; engine_input(1,0,0); for(0..60) |_| engine_step(); try std.testing.expectEqual(@as(u32,60),engine_ticks());
    try std.testing.expect(players[selected].x != x or selected != 10); engine_reset(); try std.testing.expectEqual(@as(u32,0),home_score); try std.testing.expectEqual(@as(u32,0),engine_ticks());
}
test "goal scoring and reset" { engine_reset(); ball_x=0; ball_z=52.6; cooldown=1; engine_step(); try std.testing.expectEqual(@as(u32,1),home_score); try std.testing.expectEqual(@as(f32,0),ball_z); }

test "passing and shooting release the ball" {
    engine_reset(); carrier = 10; selected = 10; cooldown = 0; ball_x = players[10].x; ball_z = players[10].z;
    engine_input(0, 0, 1); engine_step();
    try std.testing.expectEqual(@as(i32, -1), carrier); try std.testing.expect(length(ball_vx, ball_vz) > 10);
    carrier = 10; selected = 10; cooldown = 0; engine_input(0, 1, 2); engine_step();
    try std.testing.expectEqual(@as(i32, -1), carrier); try std.testing.expect(ball_vz > 20);
}
test "full time stops the clock and away goal counts" {
    engine_reset(); ball_x=0; ball_z=-52.6; cooldown=1; engine_step();
    try std.testing.expectEqual(@as(u32,1),away_score);
    ticks=60*180; engine_step(); try std.testing.expectEqual(@as(u32,60*180),ticks);
}
