struct Varyings {
  @builtin(position) clip: vec4f,
  @location(0) @interpolate(flat) offset: vec3f,
  @location(1) @interpolate(flat) seed: vec3f,
  @location(2) @interpolate(flat) radius: f32,
}
var<private> offset: vec3f;
var<private> seed: vec3f;
var<private> radius: f32;
var<private> vertexId: i32;
var<private> instanceId: i32;
var<private> clipPosition: vec4f;
var<private> fragDepth: f32;
struct IcePixel { @location(0) color: vec4f, @builtin(frag_depth) depth: f32 }

// Each instance covers the angular extent of one piece of ring ice.
// Its surface is intersected in three dimensions, including at the edge of
// the cockpit. Only the nearest few cells require the full relief shader.
fn random3(id: vec3i) -> vec3f {
  var p: vec3u = (vec3u(id) & vec3u(1023u));
  p = p*1664525u + vec3u(1013904223u);
  p += p.yzx*p.zxy;
  p ^= (p >> vec3u(16u));
  p += p.zxy*p.yzx;
  return vec3f((p >> vec3u(8u)))/vec3f(16777216.);
}

fn project() {
  let span: i32 = i32(uFrame.region.y);
  let width: i32 = span*2 + 1;
  let i: i32 = instanceId;
  let sheet: bool = uFrame.region.x>1.;
  let cell: vec3i = vec3i(i%width - span,uFrame.firstRow + i/(width*width),i/width%width - span);
  var id: vec3i = vec3i(floor(uFrame.gridEye)) + cell;
  if(sheet){
    id.y = 91;
  }else{
    if(uFrame.region.x>.5){
      id += vec3i(30);
    }
  }
  // Independent seed for large aggregates
  let jitter: vec3f = random3(id);
  seed = random3(id + vec3i(37,87,227));
  offset = (vec3f(cell) + vec3f(.024) + .952*jitter - fract(uFrame.gridEye))*uFrame.region.x;
  if(sheet){
    offset.y = (jitter.y - .5)*1.34 - uFrame.altitude;
  }
  let distanceKm: f32 = length(offset);
  var z: f32 = offset.y + uFrame.altitude;
  var visibility: f32 = 1. - smoothstep(.64,1.,distanceKm/(uFrame.region.x*uFrame.region.y));
  visibility *= 1. - smoothstep(.24,1.35,abs(z));
  if(sheet){
    visibility *= smoothstep(4.,15.,distanceKm);
  }
  // A few large porous aggregates, many more chips. Keep cells fixed in
  // the ring frame as the camera moves, even when a grid wraps.
  var r: f32 = .022 + (.192 + .088*smoothstep(.1,.7,uFrame.region.x))*pow(seed.x,4.);
  if(sheet){
    r = .025 + .118*seed.x*seed.x;
  }
  radius = uFrame.region.x*r*visibility*uFrame.region.z;
  // At crossing speed a small chip metres from the eye can sweep across
  // the entire window in one frame. Dissolve the near field before that.
  radius *= smoothstep(.045,.127,distanceKm);
  radius *= smoothstep(1.,2.35,distanceKm/max(radius,.000001));
  let pos: vec3f = offset*uFrame.frame;
  if(((radius<.00042*distanceKm || pos.z<.22*radius) || any((abs(pos.xy)>pos.z*uFrame.lens + vec2f(radius*1.66))))){
    clipPosition = vec4f(2.,2.,2.,1.);
    return;
  }
  let corner: vec2f = vec2f(f32(vertexId%2),f32(vertexId/2))*2. - vec2f(1.);
  let extent: vec2f = radius*(vec2f(1.) + abs(pos.xy)/vec2f(pos.z))/vec2f(max(.02,1. - radius/pos.z));
  let point: vec2f = (pos.xy + corner*extent)/uFrame.lens;
  clipPosition = vec4f(point,pos.z - .003,pos.z);
}

// Each instance covers the angular extent of one piece of ring ice.
// Its surface is intersected in three dimensions, including at the edge of
// the cockpit. Only the nearest few cells require the full relief shader.
fn iceNoise(p: vec3f) -> f32 {
  var u: vec3f = fract(p);
  let i: vec3f = floor(p);
  u = u*u*(vec3f(3.) - 2.*u);
  let rg: vec2f = textureSampleLevel(randomMap,tiled,(i.xy + vec2f(37.,17.)*i.z + u.xy + vec2f(.5))/vec2f(256.),0.).rg;
  return mix(rg.x,rg.y,u.z);
}

fn shape(p: vec3f) -> f32 {
  let a: vec3f = abs(p);
  let crystal: f32 = max(max(a.x,a.z),a.y);
  let angled: f32 = max(dot(a,vec3f(.58)),max(a.x + a.y,a.y + a.z)*.73);
  let edge: f32 = mix(length(p),max(crystal,angled),.67);
  var t: vec3f = p*2.2 + seed*73.;
  return edge - .716 + (iceNoise(t) - .5)*.27 + (iceNoise(t.yzx*2.4) - .5)*.115;
}

fn rock(p: vec3f) -> f32 {
  var t: vec3f = p*12. + seed*37.;
  return shape(p) + .024*iceNoise(t) + .006*iceNoise(t.yzx*3.4) + .029;
}

fn shade() {
  let screen: vec2f = fragCoord.xy*2./uFrame.resolution - vec2f(1.);
  let ray: vec3f = normalize(uFrame.frame*vec3f(screen*uFrame.lens,1.));
  let along: f32 = dot(offset,ray);
  let tangent: vec3f = (ray*along - offset)/vec3f(radius);
  let d2: f32 = dot(tangent,tangent);
  if((d2>1. || along<0.)){
    discard;
  }
  let pixels: f32 = radius/along*uFrame.resolution.y*.5/uFrame.lens.y;
  var normal: vec3f;
  var tone: f32 = .83;
  var clearIce = 0.;
  var entry: f32 = sqrt(max(0.,1. - d2));
  if(pixels>4.){
    let axis: vec3f = normalize(seed - vec3f(.5) + vec3f(.003));
    let x: vec3f = normalize(cross(axis,vec3f(.6,-.8,.15)));
    var y: vec3f = cross(axis,x);
    let a: f32 = uFrame.clock*(.024 + .079*seed.y);
    let spin: mat3x3f = mat3x3f(x*cos(a) + y*sin(a),y*cos(a) - x*sin(a),axis);
    let stretch: vec3f = vec3f(.85 + .49*seed.y,1.03 + .39*seed.z,.97);
    let origin: vec3f = (tangent*spin)*stretch;
    let dir: vec3f = (ray*spin)*stretch;
    var t: f32 = -entry;
    var p: vec3f;
    let detailed: bool = pixels>22.;
    let eps: f32 = max(.004,.42/pixels);
    for(var j=0; j<11; j++){
      p = origin + dir*t;
      let d: f32 = shape(p) + .044;
      if(d<eps){
        break;
      }
      t += d*.66;
      if(t>entry){
        discard;
      }
    }
    if(shape(p)>.027 + eps){
      discard;
    }
    let e: vec2f = vec2f(max(.012,.75/pixels),0.);
    var grad: vec3f;
    if(detailed){
      grad = vec3f(rock(p + e.xyy) - rock(p - e.xyy),rock(p + e.yxy) - rock(p - e.yxy),rock(p + e.yyx) - rock(p - e.yyx));
      let veins: f32 = iceNoise(p*18. + seed*49.)*.64 + iceNoise(p*68.)*.36;
      let frost = iceNoise(p.yzx*126.);
      let split = 1.-smoothstep(.015,.13,abs(veins-.39));
      clearIce = smoothstep(22.,58.,pixels)*split*(.52+.48*frost);
      tone = .28+.68*veins+.24*frost-.14*clearIce;
    }else{
      grad = vec3f(shape(p + e.xyy) - shape(p - e.xyy),shape(p + e.yxy) - shape(p - e.yxy),shape(p + e.yyx) - shape(p - e.yyx));
    }
    normal = spin*normalize(stretch*grad);
    entry = -t;
  }else{
    if(d2>.49){
      discard;
    }
    normal = normalize(tangent - ray*sqrt(.49 - d2));
  }
  let sunward: f32 = dot(normal,uFrame.light);
  let edge: f32 = 1. - max(0.,-dot(normal,ray));
  let fill: f32 = max(0.,dot(normal,uFrame.planet));
  let ambient: vec3f = vec3f(.064,.079,.104) + vec3f(.23,.147,.063)*fill;
  let clear: f32 = smoothstep(-.87,.91,uFrame.altitude + offset.y);
  let diffuse: f32 = pow(max(0.,sunward),.68)*(.38 + .54*clear);
  let shine: f32 = pow(max(0.,dot(normal,normalize(uFrame.light - ray))),32.);
  let ice: vec3f = mix(vec3f(.61,.655,.735),vec3f(1.,.923,.794),seed.z);
  var c: vec3f = ice*tone*(ambient + vec3f(uFrame.exposure*diffuse));
  c += uFrame.exposure*(vec3f(.91,.93,1.)*shine*.44 + vec3f(.42,.468,.55)*edge*edge*max(.0,sunward + .24));
  // Thin edges transmit sunlight through the ice. A fractured face
  // reveals blue material under the dusty mantle as it spins.
  let through = max(0.,dot(ray,uFrame.light))*edge*edge;
  c += uFrame.exposure*clear*(vec3f(.14,.28,.4)*through+
    clearIce*vec3f(.033,.119,.192)*(.46+edge+shine));
  let haze: f32 = smoothstep(4.,36.,along)*.69;
  c = mix(c,vec3f(.592,.54,.453)*(.16 + .81*uFrame.exposure*clear),haze);
  c *= 1. - .17*dot(screen,screen);
  fragDepth = 1. - .00012/max(.00012,along - entry*radius);
  pixel = vec4f(c,1.);
}

@vertex fn vertex(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varyings {
  vertexId = i32(vid);
  instanceId = i32(iid);
  project();
  clipPosition.y = -clipPosition.y;
  clipPosition.z = .5*(clipPosition.z + clipPosition.w);
  return Varyings(clipPosition, offset, seed, radius);
}

@fragment fn fragment(input: Varyings) -> IcePixel {
  fragCoord = input.clip;
  offset = input.offset;
  seed = input.seed;
  radius = input.radius;
  shade();
  return IcePixel(pixel, fragDepth);
}
