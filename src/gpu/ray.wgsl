// All offscreen passes store row zero at the negative Y edge. This keeps
// projections, elevation samples and temporal reprojection in the same frame.
fn ray() -> vec3f {
  let jitter = vec2f(2.,-2.)*uFrame.subpixel;
  let plane = (screen*uFrame.size+jitter)*(uFrame.fov/uFrame.size.y);
  return normalize(uFrame.view*vec3f(plane,1.));
}

const satRange = 158.;
const titanCeiling = 94.;
fn localMoon() -> bool {
  return uFrame.nearID>=10 && uFrame.alt<select(satRange,titanCeiling,uFrame.nearID==12);
}
