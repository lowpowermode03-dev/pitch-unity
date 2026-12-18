struct Camera { eye: vec4f, view: vec4f };
@group(0) @binding(0) var<uniform> camera: Camera;
struct VertexOutput { @builtin(position) position: vec4f, @location(0) color: vec3f };
@vertex fn vertex_main(@location(0) position: vec3f, @location(1) color: vec3f) -> VertexOutput {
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
  return out;
}
@fragment fn fragment_main(in: VertexOutput) -> @location(0) vec4f { return vec4f(in.color, 1.0); }
