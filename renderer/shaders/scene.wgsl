struct Camera { eye: vec4f, view: vec4f };
@group(0) @binding(0) var<uniform> camera: Camera;
@group(0) @binding(1) var ground_sampler: sampler;
@group(0) @binding(2) var grass_color: texture_2d<f32>;
@group(0) @binding(3) var grass_normal: texture_2d<f32>;
@group(0) @binding(4) var stadium_color: texture_2d<f32>;
@group(0) @binding(5) var skin_color: texture_2d<f32>;
struct VertexOutput {
  @builtin(position) position: vec4f,
  @location(0) color: vec3f,
  @location(1) world: vec3f,
  @location(2) @interpolate(flat) material: f32,
  @location(3) uv: vec2f,
};
@vertex fn vertex_main(@location(0) position: vec3f, @location(1) color: vec3f, @location(2) material: f32, @location(3) uv: vec2f) -> VertexOutput {
  let delta = position - camera.eye.xyz;
  let yaw = camera.view.x;
  let pitch = camera.view.y;
  let right = delta.x * cos(yaw) - delta.z * sin(yaw);
  let forward = delta.x * sin(yaw) + delta.z * cos(yaw);
  let up = delta.y * cos(pitch) - forward * sin(pitch);
  let depth = delta.y * sin(pitch) + forward * cos(pitch);
  let near = 0.08;
  let far = 220.0;
  let focal = 1.0 / tan(0.68);
  var out: VertexOutput;
  out.position = vec4f(right * focal / camera.view.z, up * focal, (far * depth - near * far) / (far - near), depth);
  out.color = color;
  out.world = position;
  out.material = material;
  out.uv = uv;
  return out;
}
@fragment fn fragment_main(in: VertexOutput) -> @location(0) vec4f {
  let uv = in.world.xz / 4.0;
  let albedo = textureSample(grass_color, ground_sampler, uv).rgb;
  let mapped = textureSample(grass_normal, ground_sampler, uv).xyz * 2.0 - 1.0;
  let geometric = normalize(cross(dpdx(in.world), dpdy(in.world)));
  let grass_surface = normalize(vec3f(mapped.x * 0.45, max(mapped.z, 0.1), mapped.y * 0.45));
  let abs_normal = abs(geometric);
  let vertical_uv = select(in.world.xy, in.world.zy, abs_normal.x > abs_normal.z) / 4.0;
  let stadium_uv = select(vertical_uv, uv, abs_normal.y > 0.65);
  let masonry = textureSample(stadium_color, ground_sampler, stadium_uv).rgb;
  let is_grass = in.material > 0.5 && in.material < 1.5;
  let is_stadium = in.material > 1.5 && in.material < 2.5;
  let is_skin = in.material > 2.5;
  let photographed_skin = textureSample(skin_color, ground_sampler, in.uv).rgb;
  let skin_detail = clamp(dot(photographed_skin, vec3f(0.2126,0.7152,0.0722)) * 0.35 + 0.88, 0.88, 1.16);
  let normal = select(geometric, grass_surface, is_grass);
  let sunlight = 0.45 + 0.55 * abs(dot(normal, normalize(vec3f(-0.35, 0.85, -0.4))));
  let ground_tint = vec3f(0.7, in.color.g / 0.32, 0.65);
  let base = select(select(select(in.color, albedo * ground_tint, is_grass), masonry * 0.75, is_stadium), in.color * skin_detail, is_skin);
  let lit = base * sunlight;
  let fog = clamp((distance(in.world, camera.eye.xyz) - 65.0) / 150.0, 0.0, 0.40);
  let color = mix(lit, vec3f(0.30, 0.42, 0.46), fog);
  // A simple filmic curve, not bloom, shadows, or a full HDR pipeline.
  let mapped_color = color / (color + vec3f(0.7));
  return vec4f(pow(mapped_color, vec3f(1.0 / 2.2)), 1.0);
}
