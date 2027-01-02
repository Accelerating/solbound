// The same local offset projects onto three planet-fixed planes. Blend only
// near their boundaries. A stationary cell stays fixed during low passes.
var<private> vWeights: vec3f;
var<private> vFootprint: f32;
fn basalt(offset: vec3f, layer: i32, distanceKm: f32) -> vec4f {
  let tile: vec4f = uFrame.venusTile[layer];
  let p: vec3f = tile.xyz + offset*tile.w;
  let lod: f32 = log2(max(1.,vFootprint*distanceKm*tile.w));
  var value: vec4f = vec4f(0);
  if(vWeights.x>0.){
    value += vWeights.x*textureSampleLevel(venusRock,tiled,p.zy,lod);
  }
  if(vWeights.y>0.){
    value += vWeights.y*textureSampleLevel(venusRock,tiled,p.xz,lod);
  }
  if(vWeights.z>0.){
    value += vWeights.z*textureSampleLevel(venusRock,tiled,p.yx,lod);
  }
  return value;
}

// Per layer: amplitude, distance to begin fading and cutoff (km).
const reliefScale: array<vec3f,6> = array<vec3f,6>(vec3f(1.21,92.,100.),vec3f(.113,22.,36.),vec3f(.0135,3.,7.),vec3f(.00126,.3,.7),vec3f(.000322,.05,.115),vec3f(.000039,.009,.019));
fn layerGain(i: i32, t: f32) -> f32 {
  let s: vec3f = reliefScale[i];
  return s.x*(1. - smoothstep(s.y,s.z,t));
}

fn elevation(p: vec3f, i: i32, t: f32) -> f32 {
  if(i>=3){
    return basalt(p,i,t).b - .3;
  }
  // Return to mip filtering before the finer folds become subpixel.
  let fade: f32 = smoothstep(1.,2.,max(t/.12,2.*vFootprint*t*uFrame.venusTile[i].w));
  if(fade<1.){
    let tile: vec4f = uFrame.venusTile[i];
    let uv: vec3f = tile.xyz + p*tile.w;
    var h: f32 = preciseHeight(venusRock,uv,vWeights);
    if(fade==0.){
      return h - .4;
    }
    return mix(h,dot(basalt(p,i,t).rg,vec2f(4080.,15.))/4095.,fade) - .4;
  }
  return dot(basalt(p,i,t).rg,vec2f(4080.,15.))/4095. - .4;
}

fn basaltHeight(p: vec3f, t: f32) -> f32 {
  var h: f32 = 0.;
  for(var i=0; i<6; i++){
    if(t>=reliefScale[i].z){
      break;
    }
    h += layerGain(i,t)*elevation(p,i,t);
  }
  return h - .5*dot(p,p)/venusRadius;
}

fn venusDatum() -> f32 {
  return basaltHeight(vec3f(0),0.);
}

// Each scale needs its own normal footprint. Differencing the entire height
// field at millimetre spacing would expose individual 30 m highland texels.
fn rockGradient(p: vec3f, t: f32, east: vec3f, north: vec3f) -> vec3f {
  let pixelKm: f32 = t*1.65*uFrame.fov/uFrame.size.y;
  let texel: f32 = 1./f32(vec2i(textureDimensions(venusRock,0)).x);
  var total: vec3f = vec3f(0.);
  for(var i=0; i<6; i++){
    if(t>=reliefScale[i].z){
      break;
    }
    let e: f32 = max(pixelKm,texel*(select(.67,.91,i<3))/uFrame.venusTile[i].w);
    let x: vec3f = e*east;
    let z: vec3f = e*north;
    var h: f32 = elevation(p,i,t);
    let l: f32 = elevation(p - x,i,t);
    let r: f32 = elevation(p + x,i,t);
    let u: f32 = elevation(p - z,i,t);
    let v: f32 = elevation(p + z,i,t);
    var bowl: f32 = l + r + u + v - 4.*h;
    if((uFrame.detail!=0 && i>=3)){
      let horizon: f32 = elevation(p + 5.*(z + x),i,t) + elevation(p - 5.*(z + x),i,t);
      bowl += max(horizon - 2.*h,0.)*.16;
    }
    total += vec3f(.5*(l - r),.5*(u - v),bowl)*layerGain(i,t)/vec3f(e);
  }
  return total;
}

fn venusTrace(dir: vec3f, y: f32, eye: f32) -> f32 {
  if((eye>1.4 && y>=0.)){
    return -1.;
  }
  var t: f32 = select(.0003,(eye - 1.4)/max(.0001,-y),eye>1.4);
  var previous: f32 = 0.;
  var above: f32 = uFrame.alt + .003;
  for(var i=0; i<98; i++){
    if((t>90. || eye + y*t>1.45)){
      break;
    }
    var gap: f32 = eye + y*t - basaltHeight(dir*t,t);
    if(gap<=0.){
      for(var j=0; j<9; j++){
        if((uFrame.detail==0 && j==6)){
          break;
        }
        let m: f32 = .5*(previous + t);
        let dh: f32 = eye + y*m - basaltHeight(dir*m,m);
        if(dh>0.){
          previous = m;
          above = dh;
        }else{
          t = m;
          gap = dh;
        }
      }
      return surfaceHit(previous,t,above,gap);
    }
    previous = t;
    above = gap;
    var growth: f32 = (select(.015,.052,uFrame.detail==0)) + .115*smoothstep(46.,93.,f32(i));
    if((gap<.03 && abs(y)<.25)){
      growth *= .56;
    }
    var slope: f32 = select(.64,1.13,t<.16);
    t += max(t*growth + .000085,gap/max(.34,slope - y));
  }
  return -1.;
}

// Thick overcast diffuses the light. Occlusion at different distances, dark
// fissures and rough broken edges carry most of the contrast at ground level.
fn venusSurface(rd: vec3f, up: vec3f, light: vec3f, haze: vec3f, day: f32, background: vec3f) -> vec3f {
  let y: f32 = dot(rd,up);
  if((y>.68 || uFrame.alt>=42.)){
    return background;
  }
  let dir: vec3f = rd - up*y;
  let a: vec3f = abs(up);
  let edge: f32 = max(max(a.x,a.y),a.z);
  let w: vec3f = smoothstep(vec3f(edge - .205),vec3f(edge),a);
  vWeights = w/vec3f((w.x + w.y + w.z));
  vFootprint = f32(vec2i(textureDimensions(venusRock,0)).x)*2.*uFrame.fov/uFrame.size.y;
  let eye: f32 = uFrame.alt + .003 + venusDatum();
  var t: f32 = venusTrace(dir,y,eye);
  if(t<0.){
    return background;
  }
  groundRange = t*1000.;
  let p: vec3f = t*dir;
  let east: vec3f = normalize(cross(up,select(vec3f(1,0,0),vec3f(0,1,0),abs(up.y)<.9)));
  let north: vec3f = cross(east,up);
  let reliefSample: vec3f = rockGradient(p,t,east,north);
  var slope: vec2f = reliefSample.xy;
  let ao: f32 = clamp(.98 - .48*reliefSample.z,.31,1.);
  // Break up tile repetitions with kilometre-scale mineral deposits. These
  // frequencies all wrap over the same 512 km period as groundX.
  let region: vec3f = uFrame.groundX + p;
  let dust: f32 = noise(region*.5) - .5;
  let streak: f32 = noise(region*vec3f(2.,4.,1.) + vec3f(.55*dust)) - .5;
  var reflectance: f32 = .95 + .31*dust + .36*streak + .29*(noise(region*19.) - .5);
  if(t<1.3){
    let shelf: vec4f = basalt(p,3,t);
    reflectance *= 1. + (.26*(shelf.a - .5) + .44*(shelf.r - .38))*(1. - smoothstep(.24,1.3,t));
  }
  if(t<.23){
    let plate: vec4f = basalt(p,4,t);
    let chips: vec4f = basalt(p,5,t);
    let grit: vec4f = basalt(p,6,t*.38);
    let close: f32 = 1. - smoothstep(.09,.23,t);
    let fleck: f32 = plate.a - .5 + .92*(chips.a - .5) + 1.12*(grit.a - .5);
    reflectance *= clamp(1. + fleck*1.18*close,.19,1.67);
    slope += vec2f(grit.a - .5,grit.b - .3)*(.82*close);
  }
  let normal: vec3f = normalize(up + slope.x*east + slope.y*north);
  let lampDir: vec3f = normalize(light + up*1.27);
  let soft: f32 = .24 + .42*sat(dot(normal,up)) + .51*sat(dot(normal,lampDir))*(.68 + .32*shipShadow(rd,lampDir,t));
  let oxidation: f32 = sat(.54 + .49*dust + .51*streak + .38*(eye + t*y));
  let veins = smoothstep(.16,.59,length(slope))*(1.-smoothstep(.25,1.8,t));
  let patina = sat(oxidation+.51*(reflectance-.94)-.26*veins);
  let rock = mix(vec3f(.216,.182,.163),vec3f(.678,.471,.236),patina);
  let color: vec3f = rock*reflectance*ao;
  let wall: f32 = 1. - sat(dot(normal,up));
  let rough: f32 = mix(.57,.91,sat(oxidation + .32*dust));
  let sheen: f32 = min(.44,mineralGlint(normal,rd,lampDir,rough));
  let bounce: vec3f = vec3f(.32,.133,.045)*wall*day;
  var lit: vec3f = color*(vec3f(.096,.072,.064) + day*soft*vec3f(1.081,.988,.849) + bounce)*(.52 + .48*ao);
  lit += vec3f(.371,.232,.113)*sheen*day*ao;
  lit += localLamps(rd,normal,t,color);
  let opacity: f32 = 1. - exp(-t*(.265 + .034*dust)/(1. + uFrame.alt*.146));
  return mix(mix(lit,haze,opacity),background,max(smoothstep(20.,42.,uFrame.alt),smoothstep(40.,85.,t)));
}

// Spherical cloud volume from 45 to 72 km. The chord is bounded smoothly
// near the horizon. A second density sample towards the light shades the tops.
fn venusClouds(color: vec3f, rd: vec3f, up: vec3f, light: vec3f) -> vec3f {
  let y: f32 = dot(rd,up);
  let eye: f32 = venusRadius + uFrame.alt;
  let proj: f32 = -eye*y;
  let outer: f32 = proj*proj + (72. - uFrame.alt)*(2.*venusRadius + 72. + uFrame.alt);
  if(outer<=0.){
    return color;
  }
  var start: f32 = max(0.,proj - sqrt(outer));
  let end: f32 = proj + sqrt(outer);
  let inner: f32 = proj*proj + (45. - uFrame.alt)*(2.*venusRadius + 45. + uFrame.alt);
  if(uFrame.alt<45.){
    if(y<=0.){
      return color;
    }
    start = proj + sqrt(max(0.,inner));
  }
  if(start>=end){
    return color;
  }
  var weight: f32 = (1. - smoothstep(70.,198.,start))*smoothstep(19.,46.,uFrame.alt);
  weight *= mix(smoothstep(.0,.48,y),1.,smoothstep(44.,52.,uFrame.alt));
  if(weight<=0.){
    return color;
  }
  let span: f32 = 27.*(1. - exp(-(end - start)/27.));
  let stepLen: f32 = span/(select(14.,8.,uFrame.detail==0));
  var t: f32 = start + stepLen*(.445 + .11*hash(fragCoord.xy));
  let pos: vec3f = up*eye;
  let drift: vec3f = cross(vec3f(0,1,0),up)*uFrame.time;
  let mid: vec3f = normalize(pos + rd*(start + .5*span));
  let sunUp: f32 = dot(light,mid);
  let day: f32 = smoothstep(-.24,.14,sunUp);
  let forward: f32 = pow(sat(dot(rd,light)),6.);
  var scatter: vec3f = vec3f(0.);
  var trans: f32 = 1.;
  for(var i=0; i<14; i++){
    if((((uFrame.detail==0 && i>=8)) || trans<.016)){
      break;
    }
    let point: vec3f = pos + rd*t;
    let height: f32 = length(point) - venusRadius;
    if(height<44.){
      break;
    }
    var h: f32 = (height - 45.)/27.;
    let q: vec3f = (point + drift*(.059 + .032*h))*.102 + up*(height*.115);
    let base: f32 = noise(q);
    let curls: vec3f = q.yzx*4.1 + vec3f(base);
    let fine: f32 = noise(curls);
    let high: f32 = noise(q*12.6 + vec3f(fine));
    let vapor: f32 = .44*base + .31*fine + .25*high;
    let envelope: f32 = smoothstep(.0,.2,h)*smoothstep(-.06,.27,h + .25*(vapor - .52))*(1. - smoothstep(.74,1.,h + .56*(.5 - vapor)))*(1. - smoothstep(.94,1.,h));
    let density: f32 = envelope*(.082 + .86*smoothstep(.3,.73,vapor));
    let alpha: f32 = 1. - exp(-density*stepLen*.69);
    var shade: f32 = sat(.56 + 1.19*(base - noise(q + light*.38)) + .44*(fine - .5) + .38*(high - .5));
    if(uFrame.detail!=0){
      shade += .48*(fine - noise(curls + light.yzx*.45)) + .24*(noise(q*33.) - .5);
    }
    let direct: f32 = smoothstep(.3,1.,h)*(.35 + .8*shade);
    var bright: f32 = .57 + .125*h + .28*direct + .12*(shade - .5) + .105*forward;
    bright += forward*(.11 + .35*direct)*exp(-density*2.6);
    bright *= .82 + .21*shade + .13*h;
    var tint: vec3f = mix(vec3f(1.,.64,.29),vec3f(.99,.958,.876),smoothstep(.03,1.,h));
    tint *= mix(vec3f(1.,.6,.29),vec3f(1.),smoothstep(-.14,.35,sunUp));
    var lit: vec3f = mix(vec3f(.034,.025,.035),tint,day)*bright;
    scatter += lit*alpha*trans;
    trans *= 1. - alpha;
    t += stepLen;
  }
  return mix(color,color*trans + scatter,weight);
}

fn venusAir(space: vec3f, rd: vec3f, up: vec3f, light: vec3f) -> vec3f {
  let sunUp: f32 = dot(up,light);
  let y: f32 = dot(up,rd);
  let day: f32 = smoothstep(-.26,.23,sunUp);
  let raySun: f32 = sat(dot(rd,light));
  var skyColor: vec3f = space;
  if(uFrame.alt<140.){
    // Haze above the cloud tops gradually extinguishes the stars and sun.
    let cover: f32 = (1. - smoothstep(70.,137.,uFrame.alt))*exp(-max(0.,uFrame.alt - 71.)*max(.009,y*.09));
    let horizon: f32 = pow(1. - abs(y),4.);
    var air: vec3f = mix(vec3f(.027,.022,.036),vec3f(.43,.48,.59) + vec3f(.49,.36,.125)*horizon,day);
    air += vec3f(.69,.51,.32)*day*pow(raySun,15.);
    skyColor = mix(space,air,cover*(1. - smoothstep(66.,82.,uFrame.alt)*smoothstep(.04,.28,-y)));
  }
  if(uFrame.alt<66.){
    let low: f32 = 1. - smoothstep(37.,65.,uFrame.alt);
    let hazeHeight: f32 = smoothstep(.0,47.,uFrame.alt);
    let glow: f32 = pow(raySun,3.);
    let veil: f32 = fbm(up*103. + (rd - up*y)*3.7/vec3f((.49 + abs(y))) + vec3f(uFrame.time*.001));
    let amber: vec3f = mix(vec3f(1.,.704,.302),vec3f(1.,.765,.52),hazeHeight);
    let haze: vec3f = mix(vec3f(.066,.034,.024),amber*(.82 + .18*sunUp + .12*glow),day);
    let ceiling: vec3f = mix(vec3f(.019,.013,.015),vec3f(.58,.316,.091),day);
    var sky: vec3f = mix(haze,ceiling,smoothstep(-.16,1.,y)*(.8 - .65*hazeHeight));
    sky += day*amber*(.15*glow + .18*(veil - .5));
    let below: vec3f = venusSurface(rd,up,light,haze,day,sky);
    skyColor = mix(skyColor,below,low);
  }
  if(uFrame.alt>19.){
    skyColor = venusClouds(skyColor,rd,up,light);
  }
  let arc: f32 = pow(raySun,14.)*exp(-abs(sunUp)*5.2)*smoothstep(42.,68.,uFrame.alt);
  skyColor += vec3f(1.,.64,.29)*arc*.28*exp(-abs(y)*3.1)*uFrame.photometry.z;
  return skyColor;
}
