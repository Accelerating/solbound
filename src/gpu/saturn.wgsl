// Camera in the ring frame in km. In particular, do the cancellation for
// the height above the plane in double precision, even at interplanetary range.
var<private> ringRange: f32 = 1.e12;
const saturnRadius: f32 = 58232.;
fn polarStretch(v: vec3f, factor: f32) -> vec3f {
  let axis: vec3f = uFrame.saturnAxes[1];
  return v + axis*(factor - 1.)*dot(v,axis);
}

fn cloudRadius(q: vec3f) -> f32 {
  return uFrame.saturnSize.x/length(q*vec3f(1.,uFrame.saturnSize.x/uFrame.saturnSize.y,1.));
}

fn saturnNormal(n: vec3f) -> vec3f {
  let ratio: f32 = uFrame.saturnSize.x/uFrame.saturnSize.y;
  return normalize(polarStretch(n,ratio*ratio));
}

fn strip(r: f32, a: f32, b: f32, w: f32) -> f32 {
  return smoothstep(a - w,a + w,r)*(1. - smoothstep(b - w,b + w,r));
}
