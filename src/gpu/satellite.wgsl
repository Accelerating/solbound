// World-fixed local frame (right, along the feature, outward). Distances
// are km throughout. The giant, its moons and rings share the same rays.
var<private> landscape: mat3x3f;
fn satWeights(axis: vec3f) -> vec3f {
  var a: vec3f = abs(axis);
  let edge: f32 = max(a.x,max(a.y,a.z));
  var w: vec3f = smoothstep(vec3f(edge - .22),vec3f(edge),a);
  return w/vec3f((w.x + w.y + w.z));
}

// Project onto scattered source points in 3D, without a lat/lon seam.
// The irregular depressions have a sun-facing wall and a raised lip.
// xyz = local tangent toward the centre, w = normalised distance.
fn satBasin(q: vec3f, scale: f32, seed: ptr<function,f32>) -> vec4f {
  let grid: vec3f = q*scale + vec3f(7.32);
  let origin: vec3f = floor(grid + vec3f(.5));
  let side: vec3f = step(origin,grid)*2. - vec3f(1.);
  var best: f32 = 4.;
  var delta: vec3f = vec3f(0.);
  (*seed) = 0.;
  for(var i=0; i<8; i++){
    let cell: vec3f = origin + side*vec3f(vec3i(i & 1,(i >> 1) & 1,(i >> 2) & 1));
    var m: vec3f = fract(cell*vec3f(.1031,.11369,.13787));
    m += vec3f(dot(m,m.yzx + vec3f(19.19)));
    let jitter: vec3f = fract((m.xxy + m.yzz)*m.zyx);
    let age: f32 = fract(jitter.x*9.13 + jitter.z*7.51);
    let diff: vec3f = (cell - grid + .68*(jitter - vec3f(.5)))/vec3f((.155 + age*.33));
    var d: f32 = dot(diff,diff);
    if(d<best){
      best = d;
      delta = diff;
      (*seed) = age;
    }
  }
  return vec4f(delta - q*dot(delta,q),sqrt(best));
}

fn satBand(x: f32) -> f32 {
  return exp(-x*x);
}

fn satDiffuse(nl: f32, facing: f32) -> f32 {
  return .72*sqrt(nl) + .46*nl/max(.19,nl + facing);
}

const satelliteNight: vec3f = vec3f(.023,.031,.048);
const europaDeposit: vec3f = vec3f(.516,.279,.176);
const ioVent: vec2f = vec2f(-3.,8.);
// Signed distances in the tidal frame, measured from the landing site in
// km. Use these same curves for the orbital stains and the physical cuts,
// including their bends beyond the local tile. See europaRelief in terrain.js.
const europaWidths: vec3f = vec3f(1.,.82,.69);
fn europaFaults(p: vec3f) -> vec3f {
  let along: vec3f = vec3f(p.y,p.x,.62*p.x + .79*p.y);
  let across: vec3f = vec3f(p.x + .11*p.y + .29*p.z,p.y - .19*p.x - .54*p.z + 6.,.79*p.x - .62*p.y + .43*p.z - 28.);
  let period: vec3f = vec3f(543.,367.,231.);
  var s: vec3f = across + 9.4*sin(.013*along) - 1.3*sin(.088*along);
  var d: vec3f = s - period*round(s/period);
  return (d - .17*sin(.9*along) - .045*sin(3.1*along))/(vec3f(1.) + .19*sin(.36*along));
}

fn europaRelief(p: vec3f) -> f32 {
  var d: f32;
  // Within 2.5 km of the landing site, only the first fracture can
  // reach the ice. The nearer of the other two starts 6 km away and
  // can shift by at most 2.5*(1.16+.237)+.215 km, leaving >2 ice widths.
  if(dot(p,p)<6.25){
    var s: f32 = p.x + .11*p.y + .29*p.z + 9.4*sin(.013*p.y) - 1.3*sin(.088*p.y);
    d = abs(s - .17*sin(.9*p.y) - .045*sin(3.1*p.y))/(1. + .19*sin(.36*p.y));
  }else{
    let dist: vec3f = abs(europaFaults(p))/europaWidths;
    d = min(dist.x,min(dist.y,dist.z));
  }
  if(d>=2.){
    return 0.;
  }
  return .109*satBand((d - .82)*4.1) + .042*satBand((d - 1.13)*7.) - .46*(1. - smoothstep(.146,.82,d));
}

// The distant sphere and the near trace share a filtered normal for the
// ice walls. Geometry can flatten in the distance without erasing shadows.
fn europaSlope(p: vec3f, n: vec3f, faults: vec3f, pixel: f32) -> vec3f {
  if((pixel>=2.4 || all((faults>vec3f(2.5 + 2.*pixel))))){
    return vec3f(0.);
  }
  let x: vec3f = normalize(cross(select(vec3f(0,1,0),vec3f(0,0,1),abs(n.z)<.92),n));
  let y: vec3f = cross(n,x);
  let stepKm: f32 = max(.045,pixel);
  var a: f32 = europaRelief(p - x*stepKm) - europaRelief(p + x*stepKm);
  let b: f32 = europaRelief(p - y*stepKm) - europaRelief(p + y*stepKm);
  return .81*(x*a + y*b)*(.5/stepKm)*(1. - smoothstep(.48,2.4,pixel));
}

const europaWallLight: vec3f = vec3f(.095,.132,.179);
fn europaIce(color: vec3f, wall: f32, rift: f32, exposed: ptr<function,f32>) -> vec3f {
  let rust: f32 = smoothstep(.015,.255,color.r - color.b);
  (*exposed) = sat(.79*wall + .28*rift)*(1. - .27*rust);
  return mix(color,vec3f(.325,.507,.608),(*exposed));
}

// The third column of each frame points at the scripted landing site.
// All markings rotate with their moon, including the landmark fissures.
// The same regional pigments and broad shading supply every solid-surface
// hit. The orbital model has no camera-local UVs or landing-site switch.
fn satGeology(in_id: i32, n: vec3f, light: vec3f, km: f32, in_facing: f32, reliefLight: ptr<function,f32>, iceSlope: ptr<function,vec3f>) -> vec3f {
  let id = in_id;
  var facing = in_facing;
  let px: f32 = km*2.*uFrame.fov/uFrame.size.y/radii[id];
  let footprint: f32 = px*inverseSqrt(max(.12,facing));
  let frame: mat3x3f = uFrame.satelliteFrames[id - 10];
  let q: vec3f = n*frame;
  let localSun: vec3f = light*frame;
  let large: f32 = fbm(3.7*q + vec3f(f32(id)));
  let detail1: f32 = fbm(q*31. + vec3f(large*.73));
  let fleck: f32 = fbm(q*158. + vec3f(detail1*.88)) - .5;
  let dust: f32 = (noise(q*742. + vec3f(detail1)) - .5)*(1. - smoothstep(.001,.005,footprint));
  let grit: f32 = fleck + .38*dust;
  var pigment: vec3f;
  (*reliefLight) = 0.;
  (*iceSlope) = vec3f(0.);
  let site: vec3f = (q - vec3f(0,0,1))*radii[id];
  if(id==11){
    // Paterae with dark floors, asymmetric sulfur fans and old red halos.
    let region: f32 = .57*large + .32*detail1 + .14*grit;
    let frost: f32 = smoothstep(.36,.62,region + .13*noise(q*7.2));
    let ochre: vec3f = mix(vec3f(.52,.214,.081),vec3f(.94,.688,.25),smoothstep(.22,.52,region));
    pigment = mix(ochre,vec3f(.936,.878,.676),frost*.91);
    let dVent: f32 = length(site - vec3f(ioVent,0.));
    let oldFields: f32 = smoothstep(54.,150.,dVent);
    for(var i=0; i<2; i++){
      if(oldFields<=0.){
        break;
      }
      var seed: f32;
      let basin: vec4f = satBasin(q,select(24.,8.,i==0),&seed);
      let p: vec3f = basin.xyz;
      var d: f32 = basin.w + .41*fleck + .078*dust + .39*(detail1 - .5) + .23*p.y*p.x;
      let fade: f32 = oldFields*(1. - smoothstep(.003,.013,footprint*f32(i + 1)));
      let plume: f32 = smoothstep(.22,.86,noise(4.*p + vec3f(seed)) + .68*grit - .4*p.x);
      let ring: f32 = satBand((d - .74)*5.3)*plume*smoothstep(.82,.98,seed);
      let fan: f32 = satBand(d*1.58)*plume;
      pigment = mix(pigment,vec3f(.78,.204,.067),fade*sat(.63*ring + .77*fan));
      let dark: f32 = 1. - smoothstep(.21,.51,d + .136*noise(p*8.));
      let tongue: f32 = satBand((p.x + (.66 - seed)*p.y + grit*.53)*11.)*(1. - smoothstep(.19,.8,d));
      let floorMask: f32 = sat(dark + tongue*.91)*fade;
      pigment = mix(pigment,vec3f(.13,.095,.08),floorMask);
      (*reliefLight) += .22*dot(p,localSun)*satBand((d - .37)*9.)*fade;
    }
    // Sulfur fallout around the guided shield.
    let apron: f32 = satBand(dVent/(11. + 6.*grit));
    pigment = mix(pigment,vec3f(.73,.237,.07),apron*.74);
    pigment = mix(pigment,vec3f(.155,.103,.081),satBand(dVent/3.8));
    pigment *= .97 + .39*grit + .34*(detail1 - .5);
  }else{
    if(id==10){
      // Rust is a property of the ice. Keep it in the material at every
      // distance, filtering each seam by its projected width. No painted
      // step shadow to disappear when the ray starts hitting actual walls.
      let faults: vec3f = abs(europaFaults(site));
      let pixel: f32 = footprint*radii[id];
      (*iceSlope) = europaSlope(site,q,faults,pixel);
      let veins: f32 = (fbm(site*.71) - .5)*(1. - smoothstep(.42,2.1,pixel));
      let brine: f32 = noise(site*.217 + vec3f(detail1*2.)) - .5;
      let width: vec3f = europaWidths*(1.38 + .98*detail1 + .83*grit + .92*veins + .49*brine);
      let blur: vec3f = sqrt(width*width + vec3f(.3*pixel*pixel));
      let core: vec3f = exp(-faults*faults/(blur*blur))*width/blur;
      let rim: vec3f = (faults - 1.12*europaWidths)/(.38*blur);
      let salt: vec3f = exp(-rim*rim)*width/blur;
      let halo: vec3f = exp(-faults*faults/(19.*blur*blur))*width/blur;
      let chaos: f32 = smoothstep(.465,.655,.49*large + .51*detail1 + .32*grit);
      var oxide: f32 = dot(.88*core + (.28 + .27*brine)*halo,vec3f(1.,.85,.79));
      var ridge: f32 = dot(salt,vec3f(.65));
      // Fainter traces of older, buried fractures enrich the plains.
      var a: vec3f = q;
      let twist: mat3x3f = mat3x3f(.36,.48,-.8,-.8,.6,0.,.48,.64,.6);
      for(var i=1; i<6; i++){
        a = twist*a;
        let k: f32 = f32(i);
        let rate: f32 = 2.45 + k*1.67;
        let warp: f32 = noise(a*4.3 + vec3f(7.6*k));
        let stretch: f32 = a.x + .11*a.y + .077*a.z*a.y + .08*(warp - .5) + .013*(detail1 - .5) + .0032*grit;
        var d: f32 = (fract(stretch*rate + .351*k + .5) - .5)/rate;
        let age: f32 = smoothstep(.24,.68,noise(a*4.4 + vec3f(3.*k)) + .16*grit);
        var w: f32 = (.0014 + .0031*warp)/(1. + .22*k);
        let span: f32 = w + .47*footprint;
        oxide += age*(.59*satBand(d/span)*w/span + .11*satBand(d/(.012 + .012*warp)));
        ridge += .51*satBand((abs(d) - w*1.65)/(.61*span))*age*w/span;
      }
      let snow: vec3f = mix(vec3f(.573,.672,.765),vec3f(.957,.946,.878),sat(.5 + 1.45*(large - .5) + .71*(detail1 - .5)));
      pigment = mix(snow,vec3f(.618,.35,.216),chaos*.78);
      pigment = mix(pigment,vec3f(.413,.207,.128),sat(oxide*(.84 + .37*grit + .38*veins + .24*brine)));
      pigment += vec3f(.137,.122,.109)*sat(ridge);
      pigment *= .985 + .35*grit + .28*veins;
    }else{
      // Old crater fields give way to younger, fluted ice
      // around the vent system. Grooves are compressed into long bundles.
      let young: f32 = smoothstep(.38,.91,q.z + .71*(large - .5));
      let stripe: f32 = q.x + .11*q.y + .31*q.x*q.y + .067*q.y*q.y + .074*(large - .5) + .016*(detail1 - .5) + .0026*grit;
      let vents: f32 = 1. - smoothstep(15.,59.,length(site));
      var phase: f32 = stripe*8.6 - .02 + .061*sin(8.*q.y + stripe*15.);
      phase = mix(phase,(site.x + .11*site.y + .87)*8.6/radii[id],vents);
      let bands: f32 = fract(phase + .5) - .5;
      let zone: f32 = young*(1. - smoothstep(.157,.306,abs(stripe)))*smoothstep(.17,.61,detail1 + .31*grit);
      let groove: f32 = (satBand(bands*17.) + .29*satBand((bands - .24)*24.))*zone;
      let banks: f32 = satBand((abs(bands) - .126)*13.)*zone;
      let fold: f32 = sin(277.*stripe + 7.*detail1 + 2.*grit)*(.2 + .8*young)*smoothstep(.38,.71,large)*(1. - smoothstep(.002,.009,footprint));
      pigment = mix(vec3f(.665,.763,.844),vec3f(.97,.98,.991),sat(.68 + .65*(large - .5) + .4*grit));
      pigment = mix(pigment,vec3f(.206,.505,.638),.88*groove + .17*banks);
      (*reliefLight) += localSun.x*(.32*sign(bands)*(banks - groove) + .109*fold);
      for(var i=0; i<3; i++){
        if(young>=1.){
          break;
        }
        var seed: f32;
        let crater: vec4f = satBasin(q,select(select(52.,21.,i==1),8.,i==0),&seed);
        var d: f32 = crater.w + .083*grit;
        let fresh: f32 = (1. - young)*(.52 + .48*seed)*(.53 + .47*smoothstep(.29,.56,large + .21*grit))*(1. - smoothstep(.005,.023,footprint*exp2(f32(i))));
        let bowl: f32 = 1. - smoothstep(.42,.79,d);
        let lip: f32 = satBand((d - .82)*9.);
        pigment *= 1. + fresh*(.093*lip - .074*bowl);
        (*reliefLight) += fresh*dot(crater.xyz,localSun)*(.56*bowl - .39*lip);
      }
      pigment *= .98 + .31*grit + .26*(detail1 - .5);
    }
  }
  return pigment;
}

const sulfurGlow: vec3f = vec3f(2.12,.412,.047);
// Use the same phase, direction and horizon on both sides of the
// orbital/terrain transition. All three vectors are in the same frame.
fn parentBounce(id: i32, normal: vec3f, giant: vec3f, light: vec3f) -> vec3f {
  let tint: vec3f = select(vec3f(.194,.175,.137),vec3f(.243,.166,.122),id<12);
  var facing: f32 = sat((dot(normal,giant) + .14)/1.14);
  return tint*sqrt(facing)*diffusePhase(giant,light);
}

fn iceTransmission(wall: f32, exposed: f32, nl: f32, back: f32) -> vec3f {
  return vec3f(.055,.198,.267)*wall*exposed*(1. - .79*nl)*(.58 + 1.53*back);
}

fn titanDeck(n: vec3f, rd: vec3f, light: vec3f, facing: f32, s: f32, sunlit: f32) -> vec3f {
  let q: vec3f = n*uFrame.satelliteFrames[2];
  let large: f32 = fbm(3.7*q + vec3f(12.));
  let detail1: f32 = fbm(q*31. + vec3f(large*.73));
  let fleck: f32 = fbm(q*158. + vec3f(detail1*.88)) - .5;
  // A detached, cool aerosol veil over banded amber cloud decks.
  let lat: f32 = dot(n,uFrame.saturnAxes[1]);
  let curl: f32 = lat + .055*(large - .5) + .009*(detail1 - .5);
  let wind: f32 = noise(vec3f(32.*curl,large*3.,q.z*2.)) + .32*noise(vec3f(116.*curl,large*5.,q.y*3.)) - .66;
  let cap: f32 = smoothstep(.66,.98,abs(curl));
  let vapor: f32 = smoothstep(.53,.78,detail1 + .32*fleck + .25*cap);
  let sea: f32 = smoothstep(.49,.67,large + .23*(detail1 - .5));
  var amber: vec3f = mix(vec3f(.58,.276,.078),vec3f(1.04,.785,.392),sat(.56 - .24*lat + .17*wind + .42*(large - .5) - .22*sea + .12*vapor));
  amber = mix(amber,vec3f(.58,.453,.31),cap*.57);
  let path: f32 = 1. - smoothstep(.02,.52,facing);
  var haze: vec3f = mix(amber,vec3f(.78,.624,.416),path*.62);
  haze = mix(haze,vec3f(.354,.569,.74),.8*exp(-facing*11.));
  let glow: f32 = pow(sat(dot(rd,light)),6.);
  let diffuse: f32 = smoothstep(-.34,.46,s);
  return haze*(.033 + sunlit*(.82*sqrt(sat(s + .025)) + .29*diffuse)) + vec3f(1.,.57,.22)*sunlit*(.095 + .44*glow)*exp(-7.*facing)*smoothstep(-.44,.18,s);
}

fn satelliteOrbit(in_id: i32, in_n: vec3f, in_rd: vec3f, in_light: vec3f, in_km: f32) -> vec3f {
  let id = in_id;
  let n = in_n;
  let rd = in_rd;
  let light = in_light;
  let km = in_km;
  var facing: f32 = sat(dot(-rd,n));
  var s: f32 = dot(n,light);
  let sunlit: f32 = parentLight(id,rd*km);
  if(id==12){
    return titanDeck(n,rd,light,facing,s,sunlit);
  }
  var reliefLight: f32;
  var emission = 0.;
  var iceSlope: vec3f;
  var pigment: vec3f = satGeology(id,n,light,km,facing,&reliefLight,&iceSlope);
  if(id==11){
    let p = (n*uFrame.satelliteFrames[1])*radii[11]-uFrame.ioOrigin.xyz;
    let basin = ioBasin(p,ioCount);
    let lava = ioLava(basin,km*2.*uFrame.fov/uFrame.size.y);
    pigment = mix(pigment,vec3f(.104,.072,.059),lava.x*.93);
    emission = lava.y+.081*lava.z;
  }
  var nl: f32 = sat(s + reliefLight);
  var fill: vec3f = vec3f(0.);
  var normal: vec3f = n;
  if(id==10){
    normal = normalize(n + uFrame.satelliteFrames[0]*iceSlope);
    nl = sat(dot(normal,light));
    facing = sat(-dot(normal,rd));
    var exposed: f32;
    let wall: f32 = smoothstep(.18,.83,length(iceSlope));
    pigment = europaIce(pigment,wall,0.,&exposed);
    fill = europaWallLight*wall + iceTransmission(wall,exposed,nl,pow(sat(dot(rd,light)),4.));
  }
  let day: f32 = smoothstep(-.105,.105,s)*sunlit;
  let parent: i32 = select(6,5,id<12);
  let giant: vec3f = normalize(uFrame.center[parent]*radii[parent] - km*rd);
  let bounce: vec3f = parentBounce(id,normal,giant,light);
  return pigment*(satelliteNight + bounce + (vec3f(satDiffuse(nl,facing)) + fill)*day) + sulfurGlow*emission;
}

var<private> satAxis: vec3f;
var<private> satWeight: vec3f;
var<private> satRadius: f32;
var<private> satEye: f32;
var<private> satPixel: f32;
// Offset is relative to the sub-spacecraft point, with the turn of the
// surface included. Keep the CPU's double precision origins per octave.
