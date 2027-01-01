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

// Filtering the packed RG bytes on some GPUs rounds highland heights
// into metre-high terraces. Match the landing sampler at texel centres,
// including the wrap across negative tile coordinates.
fn highland(field: texture_2d<f32>, uv: vec2f) -> f32 {
  let dim: vec2i = vec2i(textureDimensions(field,0));
  let q: vec2f = fract(uv)*vec2f(dim) - vec2f(.5);
  let f: vec2f = fract(q);
  var a: vec2i = vec2i(floor(q));
  var b: vec2i = a + vec2i(1);
  a += vec2i((a<vec2i(0)))*dim;
  b -= vec2i((b>=dim))*dim;
  let top: vec2f = mix(textureLoad(field,a,0).rg,textureLoad(field,vec2i(b.x,a.y),0).rg,f.x);
  let bottom: vec2f = mix(textureLoad(field,vec2i(a.x,b.y),0).rg,textureLoad(field,b,0).rg,f.x);
  return dot(mix(top,bottom,f.y),vec2f(4080.,15.))/4095.;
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

// On some GPUs filtering a packed height quantizes the result. A small
// step on the 256 km tile casts long false shadows. Interpolate decoded
// heights in high precision, explicitly wrapping the four texels at seams.
fn localTexel(uv: vec2f) -> vec4f {
  let dim: vec2i = vec2i(textureDimensions(terrainMap,0));
  let q: vec2f = fract(uv)*vec2f(dim) - vec2f(.5);
  let f: vec2f = fract(q);
  var a: vec2i = vec2i(floor(q));
  var b: vec2i = a + vec2i(1);
  a += vec2i((a<vec2i(0)))*dim;
  b -= vec2i((b>=dim))*dim;
  let top: vec4f = mix(textureLoad(terrainMap,a,0),textureLoad(terrainMap,vec2i(b.x,a.y),0),f.x);
  let bottom: vec4f = mix(textureLoad(terrainMap,vec2i(a.x,b.y),0),textureLoad(terrainMap,b,0),f.x);
  return mix(top,bottom,f.y);
}

fn localHeight(uv: vec2f) -> f32 {
  return relief(localTexel(uv));
}
