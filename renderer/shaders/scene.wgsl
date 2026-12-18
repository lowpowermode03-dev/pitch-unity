struct VertexOutput {
  @builtin(position) position: vec4f,
  @location(0) color: vec3f,
};

@vertex fn vertex_main(@location(0) position: vec3f, @location(1) color: vec3f) -> VertexOutput {
  var out: VertexOutput;
  // Orthographic elevated camera; depth stays in WebGPU's 0..1 clip range.
  out.position = vec4f(position.x / 48.0, (position.z * 0.60 + position.y) / 49.0,
                       0.5 + position.z * 0.003 - position.y * 0.008, 1.0);
  out.color = color;
  return out;
}
@fragment fn fragment_main(in: VertexOutput) -> @location(0) vec4f {
  return vec4f(in.color, 1.0);
}
