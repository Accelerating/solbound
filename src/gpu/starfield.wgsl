fn longitude(d: vec3f) -> f32 {
  return select(atan2(d.x,d.z)/6.2831853 + .5,.5,abs(d.y)>.999999);
}

fn bandUV(u: f32, y: f32) -> vec2f {
  return vec2f(u,.5 + y/1.36);
}
struct Varyings {
  @builtin(position) clip: vec4f,
  @location(0) offset: vec2f,
  @location(1) @interpolate(flat) light: vec3f,
  @location(2) @interpolate(flat) profile: vec2f,
}
var<private> offset: vec2f;
var<private> light: vec3f;
var<private> profile: vec2f;
var<private> direction: vec3f;
var<private> photometric: vec3f;
var<private> vertexId: i32;
var<private> instanceId: i32;
var<private> clipPosition: vec4f;


fn project() {
  let p: vec3f = direction*uFrame.frame;
  if((p.z<=0. || any((abs(p.xy)>uFrame.lens*(p.z + .12))))){
    clipPosition = vec4f(2.,2.,2.,1.);
    return;
  }
  let transmission: f32 = textureSampleLevel(dust,globe,bandUV(longitude(direction),direction.y),0.).a;
  let amount: f32 = photometric.z*(1. - transmission);
  let level: f32 = photometric.x*(1. - amount);
  let t: f32 = photometric.y;
  var colour: vec3f = mix(vec3f(.53,.709,1.),vec3f(.971,.973,1.),smoothstep(.09,.61,t));
  colour = mix(colour,vec3f(1.,.615,.344),smoothstep(.62,.969,t));
  colour *= vec3f(1.,1. - .12*amount,1. - .35*amount);
  let bright: f32 = smoothstep(.45,1.91,level);
  // Keep unresolved cores wider than half a pixel even when the automatic
  // pixel budget drops. Integrate the same footprint at the screen edges.
  let scale: f32 = clamp(uFrame.size.y/965.,.66,1.88);
  let sigma: f32 = sqrt(.254 + scale*scale*(.106 + .57*bright));
  profile = vec2f(.5/(sigma*sigma),bright);
  // At low resolution the same stars share fewer pixels. Reduce the
  // energy of unresolved sources while keeping landmark stars visible.
  let faint: f32 = mix(.56,1.,smoothstep(380.,860.,uFrame.size.y));
  light = colour*level*(1.45 + .32*scale)*mix(faint,1.,bright);
  let corner: vec2f = vec2f(f32(vertexId%2),f32(vertexId/2))*2. - vec2f(1.);
  offset = corner*(3.65*sigma + bright*14.*scale);
  clipPosition = vec4f(p.xy/(p.z*uFrame.lens) + 2.*offset/uFrame.size,0.,1.);
}


fn shade() {
  let r2: f32 = dot(offset,offset)*profile.x;
  let image: f32 = exp(-r2);
  var halo: f32 = profile.y*(.108*exp(-r2*.124) + .019*exp(-r2*.017));
  if(profile.y>.55){
    let p: vec2f = abs(offset)*sqrt(profile.x);
    let streak: f32 = exp(-min(p.x,p.y)*3. - max(p.x,p.y)*.31);
    halo += .068*smoothstep(.55,1.,profile.y)*streak;
  }
  pixel = vec4f(light*(image + halo)*.58,0.);
}

@vertex fn vertex(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32, @location(0) dir: vec3f, @location(1) data: vec3f) -> Varyings {
  vertexId = i32(vid);
  instanceId = i32(iid);
  direction = dir;
  photometric = data;
  project();
  clipPosition.y = -clipPosition.y;
  clipPosition.z = .5*(clipPosition.z + clipPosition.w);
  return Varyings(clipPosition, offset, light, profile);
}

@fragment fn fragment(input: Varyings) -> @location(0) vec4f {
  fragCoord = input.clip;
  offset = input.offset;
  light = input.light;
  profile = input.profile;
  shade();
  return pixel;
}
