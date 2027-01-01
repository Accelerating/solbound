// The length of the normal encodes id + 1, with zero reserved for empty
// sky. Use full precision for both the local normal and distance in km.
struct Hit { id: i32, normal: vec3f, km: f32 }
fn surfaceHitAtPixel() -> Hit {
  let g = textureLoad(intersections,vec2i(fragCoord.xy),0);
  let index = round(length(g.xyz));
  return Hit(i32(index)-1,g.xyz/max(1.,index),g.w);
}
fn direct(id: i32) -> vec3f {
  return normalize(uFrame.sun-uFrame.center[id]*radii[id]);
}
