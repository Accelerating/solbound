const worldCount: i32 = 14;
const PI: f32 = 3.14159265;
// Longitude and latitude (radians) on the cylindrical Jupiter map.
// Both the generated map and the orbital flow use this same ellipse.
const spotCenter: vec2f = vec2f(-.1338*2.*PI,-.354);
fn spotPosition(q: vec3f) -> vec2f {
  return q.xy*vec2f(8.6,13.4);
}

fn sat(a: f32) -> f32 {
  return clamp(a,0.,1.);
}

// Apparent radii at the shaded point. A moon's daylight footprint
// softens into a partial eclipse as its umbra falls short of the deck.
fn occlusion(point: vec3f, light: vec3f, caster: i32) -> f32 {
  let toBody: vec3f = uFrame.center[caster]*radii[caster] - point;
  let along: f32 = dot(light,toBody);
  if(along<=0.){
    return 0.;
  }
  let spread: f32 = max(1.,along*696340./length(uFrame.sun - point));
  let d: f32 = length(toBody - light*along);
  let r: f32 = radii[caster];
  let sizeRatio: f32 = min(1.,r/spread);
  return sizeRatio*sizeRatio*(1. - smoothstep(abs(r - spread),r + spread,d));
}

fn parentLight(id: i32, point: vec3f) -> f32 {
  let light: vec3f = normalize(uFrame.sun - point);
  if(id==9){
    return 1. - occlusion(point,light,3);
  }
  return 1. - occlusion(point,light,select(6,5,id<12));
}

fn relief(sampleValue: vec4f) -> f32 {
  // RG encodes the upper eight and lower four bits, respectively.
  return dot(sampleValue.rg,vec2f(4080.,15.))/4095.;
}

fn hasElevation(atlas: texture_2d<f32>) -> bool {
  let dim: vec2i = vec2i(textureDimensions(atlas,0));
  return dim.x==dim.y;
}

// The shared 2:1 preview contains only albedo.
fn atlasSample(atlas: texture_2d<f32>, uv: vec2f, lod: f32, layer: f32) -> f32 {
  // Keep bilinear taps in the same half even at a pole and between mips.
  let edge: f32 = min(.5,exp2(ceil(lod))/f32(vec2i(textureDimensions(atlas,0)).x));
  return textureSampleLevel(atlas,globe,vec2f(uv.x,.5*(clamp(uv.y,edge,1. - edge) + layer)),lod).r;
}

fn noise(p: vec3f) -> f32 {
  let i: vec3f = floor(p);
  var u: vec3f = fract(p);
  u = u*u*(vec3f(3.) - 2.*u);
  let uv: vec2f = i.xy + vec2f(37,17)*i.z + u.xy;
  var n: vec2f = textureSampleLevel(randMap,tiled,(uv + vec2f(.5))/vec2f(256.),0.).rg;
  return mix(n.x,n.y,u.z);
}

fn fbm(in_p: vec3f) -> f32 {
  var p = in_p;
  var n: f32 = 0.;
  var a: f32 = .52;
  for(var i=0; i<5; i++){
    n += a*noise(p);
    p = p.yzx*2.08 + vec3f(17.2);
    a *= .49;
  }
  return n;
}

fn rot(a: f32) -> mat2x2f {
  return mat2x2f(cos(a),sin(a),-sin(a),cos(a));
}

fn sphereUV(n: vec3f) -> vec2f {
  return vec2f(atan2(n.x,n.z)/6.2831853 + .5,.5 - asin(clamp(n.y,-1.,1.))/PI);
}

fn hash(p: vec2f) -> f32 {
  var q: vec3f = fract(p.xyx*vec3f(.1031,.1030,.0973));
  q += vec3f(dot(q,q.yzx + vec3f(33.33)));
  return fract((q.x + q.y)*q.z);
}

fn glare(rd: vec3f, s: vec3f, radius: f32) -> vec3f {
  let dist: f32 = length(rd - s);
  var a: f32 = dist/max(radius,.002);
  let line: f32 = abs(dot(rd - s,uFrame.view[1]));
  return vec3f(1.,.73,.43)*(.61*exp(-a*2.4) + .13*exp(-a*.86) + .1*exp(-a*.47)) + vec3f(1.,.88,.71)*exp(-line*240.)*.25*exp(-dist*4.);
}

// Apply once, either in the 8-bit scene fallback or after HDR reconstruction.
// Preserve the existing display-authored midtones and the black sky. Blend
// hue-preserving and channel-wise shoulders so hot cores approach white.
fn film(in_c: vec3f) -> vec3f {
  var c = in_c;
  c = max(c,vec3f(0.));
  let peak: f32 = max(c.r,max(c.g,c.b));
  let contrast: f32 = 1. + .10*smoothstep(.034,.25,peak)*(2.*smoothstep(.21,.71,peak) - 1.);
  c *= contrast;
  let over: vec3f = max(c - vec3f(.72),vec3f(0.));
  let mapped: vec3f = min(c,vec3f(.72)) + over/(vec3f(1.) + over/vec3f(.28));
  let white: f32 = max(mapped.r,max(mapped.g,mapped.b));
  let scaled: vec3f = c*(white/max(.00001,peak*contrast));
  return mix(mapped,scaled,.34*(1. - smoothstep(1.,2.8,peak)));
}

// GGX dielectric lobe with Schlick Fresnel and correlated Smith visibility.
// The roughness floor represents the unresolved facets in a terrain pixel.
// Convert the reflected contribution into the shaders' light-value space.
fn mineralGlint(n: vec3f, rd: vec3f, light: vec3f, roughness: f32) -> f32 {
  let nl: f32 = sat(dot(n,light));
  let nv: f32 = sat(dot(n,-rd));
  var h: vec3f = light - rd;
  h *= inverseSqrt(max(.00001,dot(h,h)));
  let nh: f32 = sat(dot(n,h));
  let lh: f32 = sat(dot(light,h));
  var a: f32 = max(.055,roughness*roughness);
  let a2: f32 = a*a;
  let k: f32 = 1. - nh*nh*(1. - a2);
  let distribution: f32 = a2/(PI*k*k);
  let v: f32 = nl*sqrt(a2 + (1. - a2)*nv*nv) + nv*sqrt(a2 + (1. - a2)*nl*nl);
  let fresnel: f32 = .034 + .966*pow(1. - lh,5.);
  return sqrt(nl*distribution*fresnel*.5/max(.025,v));
}

// A diffuse sphere reflects less than its illuminated area at quadrature.
fn diffusePhase(toParent: vec3f, light: vec3f) -> f32 {
  var c: f32 = clamp(-dot(toParent,light),-1.,1.);
  return (sqrt(max(0.,1. - c*c)) + (PI - acos(c))*c)/PI;
}
