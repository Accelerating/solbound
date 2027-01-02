// Flight supplies true ground clearance. The tracer restores the exact
// local datum once, independent of camera resolution and pixel footprint.
// Interpolate the final sign change. Choosing the end of the interval
// makes a slow descent advance in visible steps, especially at low detail.
fn surfaceHit(a: f32, b: f32, above: f32, below: f32) -> f32 {
  return mix(a,b,clamp(above/max(1.e-9,above - below),0.,1.));
}

// Shared by the orbit and local ray tests. Reduce the relief itself to
// zero at the outer boundary, keeping one opaque intersection per ray.
fn sphereDrop(d2: f32, radius: f32) -> f32 {
  return d2/(radius + sqrt(max(0.,radius*radius - d2)));
}

// Gather at the centre of the four texels, never at a rounded edge.
// WGSL orders them bottom left, bottom right, top right, top left.
// Retain full precision weights for the 12-bit collision height.
fn patchHeight(v: vec4f, f: vec2f) -> f32 {
  let rows = mix(v.wx,v.zy,f.x);
  return mix(rows.x,rows.y,f.y);
}

fn highland(field: texture_2d<f32>, uv: vec2f) -> f32 {
  let dim = vec2f(textureDimensions(field,0));
  let q = fract(uv)*dim-vec2f(.5);
  let center = (floor(q)+vec2f(1.))/dim;
  let hi = textureGather(0,field,tiled,center);
  let lo = textureGather(1,field,tiled,center);
  return patchHeight(hi*4080.+lo*15.,fract(q))/4095.;
}

fn preciseHeight(field: texture_2d<f32>, uv: vec3f, weights: vec3f) -> f32 {
  var h: f32 = 0.;
  if(weights.x>0.){
    h += weights.x*highland(field,uv.zy);
  }
  if(weights.y>0.){
    h += weights.y*highland(field,uv.xz);
  }
  if(weights.z>0.){
    h += weights.z*highland(field,uv.yx);
  }
  return h;
}

fn localHeight(uv: vec2f) -> f32 {
  return highland(terrainMap,uv);
}
