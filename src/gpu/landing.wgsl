// Metres in the hull frame. The eye is three metres above the feet.
// Save the first opaque hit so no plume can pass through a ridge.
var<private> groundRange: f32 = 1.e9;
var<private> waterBelow: f32 = 0.;
fn shipShadow(rd: vec3f, light: vec3f, km: f32) -> f32 {
  if((km>.14 || uFrame.alt>.07)){
    return 1.;
  }
  let sunward: vec3f = light*uFrame.landingFrame;
  if(sunward.y<=.025){
    return 1.;
  }
  var p: vec3f = (rd*uFrame.landingFrame)*(1000.*km);
  let reach: f32 = (-1.31 - p.y)/sunward.y;
  if(reach<=0.){
    return 1.;
  }
  var q: vec2f = p.xz + sunward.xz*reach;
  q.x = abs(q.x);
  // Nose, delta wing and twin engine nacelles. Widen the penumbra
  // with the separation between the hull and the receiving surface.
  let spine: f32 = max(abs(q.y + 1.86) - 4.64,q.x - 1.26 + .24*max(0.,q.y + .52));
  let wing: f32 = max(max(q.x - 4.87,q.y*.69 + .53*q.x - .34),-q.y - 5.4 + .16*q.x);
  let pod: f32 = length(vec2f(q.x - 2.47,q.y - clamp(q.y,-6.05,-2.25))) - .52;
  let blur: f32 = .046 + .044*reach;
  let cover: f32 = 1. - smoothstep(-blur,blur,min(spine,min(wing,pod)));
  return 1. - cover*smoothstep(.025,.12,sunward.y)*(1. - smoothstep(16.,64.,reach));
}

fn lightCone(rd: vec3f) -> f32 {
  let a: f32 = max(0.,1. - dot(rd,normalize(uFrame.view[2] - .046*uFrame.view[1])));
  let day: f32 = smoothstep(-.1,.27,dot(normalize(uFrame.sun),uFrame.landingFrame[1]))*uFrame.photometry.z;
  return uFrame.searchlight*mix(1.,.14,day)*(.88*exp(-a*34.) + .29*exp(-a*6.4) + .29*(1. - smoothstep(.034,.064,a)));
}

fn localLamps(rd: vec3f, n: vec3f, km: f32, albedo: vec3f) -> vec3f {
  if(km>.78){
    return vec3f(0.);
  }
  let dist: f32 = km*1000.;
  let facing: f32 = sat(dot(n,-rd));
  let reach: f32 = select(158.,64.,uFrame.nearID==2);
  let cone: f32 = lightCone(rd)*(1. - smoothstep(430.,780.,dist))/(1. + pow(dist/reach,2.));
  var lamp: vec3f = vec3f(.82,.928,1.)*cone*(.13 + .93*sqrt(facing));
  if((uFrame.engines.x>.004 && dist<65.)){
    var p: vec3f = (rd*uFrame.landingFrame)*dist;
    let nozzle: vec2f = p.xz - vec2f(0.,-1.);
    let r: f32 = length(vec2f(abs(nozzle.x) - 2.42,nozzle.y));
    let foot: f32 = 2.1 + .67*max(0.,-p.y);
    let spread: f32 = exp(-r*r/(foot*foot))/(1. + dist*dist*.008);
    lamp += vec3f(.37,.72,1.13)*1.72*uFrame.engines.x*spread*sat(dot(n,uFrame.landingFrame[1]));
  }
  return albedo*lamp;
}

// Integrate only the short ray segment crossing the exhaust. Suspended
// particles follow a spreading, turbulent sheet. In vacuum the ejecta
// follow low arcs and fall back without producing a lingering fog.
fn wake(bg: vec3f, rd: vec3f, sunlight: vec3f) -> vec3f {
  if((uFrame.engines.y<.007 || uFrame.alt>.056)){
    return bg;
  }
  let ray: vec3f = rd*uFrame.landingFrame;
  let height: f32 = uFrame.alt*1000. + 3.;
  let airless: bool = ((uFrame.nearID==1 || uFrame.nearID==9) || ((uFrame.nearID>=10 && uFrame.nearID!=12)));
  let top: f32 = select(8.,3.9,airless);
  if((height>top && ray.y>=0.)){
    return bg;
  }
  let start: f32 = select(0.,(height - top)/max(.001,-ray.y),height>top);
  var end: f32 = min(groundRange,select(64.,(height + 1.35)/-ray.y,ray.y<0.));
  end = min(end,64.);
  if(end<=start){
    return bg;
  }
  let count: f32 = select(10.,6.,uFrame.detail==0);
  let stride: f32 = (end - start)/count;
  var optical: f32 = 0.;
  var scatter: f32 = 0.;
  let age: f32 = wrap1(uFrame.time,256.);
  let day: f32 = smoothstep(-.08,.15,dot(sunlight,uFrame.landingFrame[1]));
  let back: f32 = pow(sat(dot(rd,sunlight)),8.);
  let beam: f32 = lightCone(rd);
  let jitter: f32 = hash(floor(fragCoord.xy))*.25 + .375;
  for(var i=0; i<10; i++){
    if(f32(i)>=count){
      break;
    }
    let t: f32 = start + stride*(f32(i) + jitter);
    var p: vec3f = ray*t;
    p.y += height;
    let parts1 = uFrame.engines.zw*min(.67,t*.019);
    p.x += parts1.x;
    p.z += parts1.y;
    let radius: f32 = length(p.xz);
    let r: f32 = radius/(1. + uFrame.alt*17.);
    let ring: f32 = smoothstep(1.,5.,r)*(1. - smoothstep(13.,34.,r));
    if(ring<.003){
      continue;
    }
    let dir: vec2f = p.xz/vec2f(max(radius,.01));
    let flow: vec3f = vec3f(dir*2.15 + p.xz*.24,r*.213 - age*2.);
    let roll: f32 = noise(flow + vec3f(0.,p.y*.38,0.));
    let clumps: f32 = noise(flow*3. + vec3f(p.y*.52,age,roll*1.8));
    let grain: f32 = noise(flow*8. + vec3f(p.y) + vec3f(clumps*3.));
    let channel: f32 = .56*roll + .31*clumps + .13*grain;
    let ridge: f32 = select(.48 + .083*r + 2.4*(roll - .38),.22*r*(1. - r/22.),airless);
    let width: f32 = select(.65 + .6*clumps + 1.02*roll,.24 + .36*clumps,airless);
    let dy: f32 = (p.y - ridge)/width;
    var density: f32 = ring*exp(-dy*dy)*smoothstep(.22,.78,channel);
    if(airless){
      density *= .62*smoothstep(.14,.51,grain);
    }
    let amount: f32 = density*stride;
    optical += amount;
    scatter += amount*(.31 + .88*clumps + .82*uFrame.engines.x*exp(-r*.15));
  }
  let tint: vec3f = select(select(select(select(select(vec3f(.744,.765,.806),mix(vec3f(.755,.66,.515),vec3f(.77,.92,1.),waterBelow),uFrame.nearID==3),vec3f(.77,.51,.235),uFrame.nearID==12),vec3f(.93,.69,.28),uFrame.nearID==11),vec3f(.91,.69,.41),uFrame.nearID==2),vec3f(.94,.523,.288),uFrame.nearID==4);
  let sun: f32 = day*(.73 + back*.57);
  let light: vec3f = tint*(.072 + sun) + vec3f(.26,.55,.89)*uFrame.engines.x*(.39 - .28*day) + vec3f(.62,.79,1.)*beam*.38;
  let opacity: f32 = 1. - exp(-optical*uFrame.engines.y*.24);
  var col: vec3f = mix(bg,light*scatter/vec3f(max(.001,optical)),opacity);
  // Resolve larger grains and droplets travelling out along the sheet.
  // Constrain the glints to the clear part of each ray before the terrain.
  if((((waterBelow>.01 || airless)) && ray.y<-.03)){
    let t: f32 = (height - (select(1.37,.82,airless)))/-ray.y;
    var p: vec2f = ray.xz*t + uFrame.engines.zw*min(.67,t*.019);
    let r: f32 = length(p);
    let ring: f32 = smoothstep(2.,6.,r)*(1. - smoothstep(12.,24.,r));
    if((ring>0. && t<end)){
      let dir: vec2f = p/vec2f(r);
      let glint: f32 = noise(vec3f(135.*dir,r*3.2 - age*23.));
      let fine: f32 = smoothstep(.78,.94,glint)*ring*smoothstep(0.,.85,end - t);
      col += vec3f(.82,.93,1.)*fine*(select(waterBelow,.36,airless))*uFrame.engines.y*(.18 + sun + beam*.5);
    }
  }
  return col;
}
