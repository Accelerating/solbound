// All ranges in km. The same body frame is used in orbit and at touchdown.
// Keep the pilot fixed over the selected coordinates when the engine stops.
const earthR: f32 = 6371.;
fn earthFrame(n: vec3f) -> vec3f {
  return n*uFrame.earthAxes;
}

fn earthWater(rgb: vec3f) -> f32 {
  return smoothstep(.045,.213,rgb.b - rgb.r)*(1. - smoothstep(.54,.85,rgb.r));
}

fn earthDay(s: f32) -> f32 {
  return smoothstep(-.17,.145,s);
}

fn earthSun(s: f32) -> vec3f {
  return mix(vec3f(1.16,.502,.235),vec3f(1.04,1.,.946),smoothstep(-.08,.209,s));
}

// Terrain and orbital rays share the same long-path colour. At sunrise
// this prevents a blue strip between the warm sky and distant water.
fn earthHaze(s: f32, forward: f32) -> vec3f {
  let low: f32 = exp(-abs(s)*6.4);
  let warm: vec3f = mix(vec3f(.804,.534,.354),vec3f(1.21,.831,.498),pow(sat(forward),6.));
  let tint: vec3f = mix(vec3f(.565,.733,.908),warm,low);
  return tint*(.041 + .959*earthDay(s));
}

fn earthLod(pixelKm: f32, width: i32) -> f32 {
  return log2(max(1.,pixelKm*f32(width)/40030.));
}

fn weather(n: vec3f, pixelKm: f32) -> f32 {
  var uv: vec2f = sphereUV(earthFrame(n));
  uv.x += .06 + uFrame.time*.0000012;
  return textureSampleLevel(map10,globe,uv,earthLod(pixelKm,vec2i(textureDimensions(map10,0)).x)).r;
}

fn cloudShade(n: vec3f, light: vec3f, s: f32, pixelKm: f32) -> f32 {
  let caster: vec3f = normalize(earthR*n + light*(5.8/max(.075,s)));
  return smoothstep(.09,.77,weather(caster,pixelKm))*smoothstep(-.075,.095,s);
}

// Intersect the same moving cumulus layer for water, terrain and air.
// Use a single representative height for these secondary rays.
fn cloudProbe(point: vec3f, ray: vec3f) -> f32 {
  let proj: f32 = dot(point,ray);
  var d: f32 = max(0.,(earthR + 4.1)*(earthR + 4.1) - dot(point,point));
  let t: f32 = d/max(.05,sqrt(proj*proj + d) + proj);
  let hit: vec3f = point + ray*min(t,185.);
  let cover: f32 = weather(normalize(hit),0.);
  var p: vec3f = hit + vec3f(.018,0.,.012)*uFrame.time;
  var local: f32 = puff(p,4.1,cover,0.);
  return mix(local,smoothstep(.09,.77,cover),smoothstep(20.,78.,t));
}

fn earthCity(uv: vec2f, pixelKm: f32) -> vec3f {
  var c: vec3f = textureSampleLevel(map8,globe,uv,earthLod(pixelKm,vec2i(textureDimensions(map8,0)).x)).rgb;
  let v: f32 = smoothstep(.043,.28,c.r);
  return v*vec3f(1.,.52,.175)*(.24 + c.r*1.43);
}

// Short single-scattering integral through the spherical air column.
// Evaluate sunlight and the path to the eye separately. The screen-facing
// half of a backlit limb can be dark while the far half still catches sun.
fn earthHorizon(bg: vec3f, up: vec3f, rd: vec3f, light: vec3f, y: f32, height: f32, closest: f32, beam: ptr<function,vec3f>) -> vec3f {
  let top: f32 = 100.;
  if(closest>=top){
    return bg;
  }
  let R: f32 = earthR + height;
  let centre: f32 = -y*R;
  let span: f32 = sqrt(max(0.,centre*centre + (top - height)*(2.*earthR + height + top)));
  var a: f32 = max(0.,centre - span);
  var b: f32 = centre + span;
  if(b<=a){
    return bg;
  }
  let angle: f32 = dot(rd,light);
  let forward: f32 = sat(angle);
  let phaseR: f32 = .75*(1. + angle*angle);
  let phaseM: f32 = .39/pow(max(.074,1.6084 - 1.56*angle),1.5);
  let rayleigh: vec3f = vec3f(.0058,.0135,.031);
  let aerosols: vec3f = vec3f(.0051,.0046,.0041);
  var trans: vec3f = vec3f(1.);
  var scatter: vec3f = vec3f(0.);
  let count: f32 = select(10.,6.,uFrame.detail==0);
  // Concentrate samples near the camera when it is inside dense air.
  let warpRay: f32 = 1. - smoothstep(1.,38.,height);
  var prev: f32 = a;
  for(var i=0; i<10; i++){
    if(f32(i)>=count){
      break;
    }
    let u: f32 = (f32(i) + 1.)/count;
    let next: f32 = mix(a,b,mix(u,u*u,warpRay));
    let stride: f32 = next - prev;
    var point: vec3f = up*R + rd*(.5*(prev + next));
    let h: f32 = max(0.,length(point) - earthR);
    let mu: f32 = dot(normalize(point),light);
    let horizon: f32 = sqrt(2.*h/earthR);
    // The upper edge of the finite solar disc lights high air at dusk.
    let lit: f32 = smoothstep(-.185,.115,mu + horizon);
    let grazing: f32 = max(0.,mu + .038);
    let airMass: f32 = inverseSqrt(.0021 + grazing*grazing);
    var r: vec3f = rayleigh*exp(-h/8.25);
    let m: vec3f = aerosols*exp(-h/1.42);
    var optical: vec3f = (r*8.25 + m*1.42)*airMass;
    optical += vec3f(.0018,.0046,.00051)*airMass*exp(-abs(h - 23.)*.074);
    var source: vec3f = exp(-optical)*lit;
    source *= mix(vec3f(1.12,.45,.21),vec3f(1.),smoothstep(-.16,.10,mu + horizon*.49));
    // Shadowed sections of the air column cut shafts out of low sunlight.
    if((((height<12. && h<4.1) && mu>0.) && forward>.26)){
      let shade: f32 = cloudProbe(point,light);
      source *= 1. - .83*shade*smoothstep(.26,.94,forward)*smoothstep(.0,.093,mu)*(1. - smoothstep(2.8,4.1,h))*(1. - smoothstep(6.,12.,height));
    }
    let passValue: vec3f = exp(-(r + m)*stride);
    let phase: vec3f = (r*phaseR + m*phaseM)/max(r + m,vec3f(1.e-10));
    scatter += trans*(vec3f(1.) - passValue)*phase*(source + vec3f(.017,.039,.093)*lit);
    trans *= passValue;
    prev = next;
  }
  let day: f32 = earthDay(dot(up,light));
  let high: f32 = smoothstep(0.,45.,height);
  let clearSky: f32 = mix(1. - .995*day,1.,max(high,smoothstep(.962,.979,forward)));
  let radiance: vec3f = vec3f(1.) - exp(-scatter*1.48);
  var air: vec3f = sqrt(max(vec3f(0.),radiance))*vec3f(.87,.983,1.11);
  let lowSun: f32 = exp(-abs(dot(up,light))*6.4)*(1. - high);
  let horizon: f32 = exp(-abs(y)*4.1);
  air *= mix(vec3f(1.),vec3f(1.29,.92,.69),lowSun*horizon);
  air += vec3f(.49,.207,.056)*lowSun*horizon*phaseM*day*.19;
  air += vec3f(.002,.006,.019)*(1. - high);
  (*beam) *= trans;
  return bg*trans*clearSky + air;
}

fn earthOrbit(n: vec3f, rd: vec3f, light: vec3f, distanceKm: f32) -> vec3f {
  let mu: f32 = sat(-dot(n,rd));
  let s: f32 = dot(n,light);
  let day: f32 = earthDay(s);
  let q: vec3f = earthFrame(n);
  let pixelKm: f32 = max(.001,distanceKm*2.*uFrame.fov/uFrame.size.y)/sqrt(max(.105,mu));
  var uv: vec2f = sphereUV(q);
  let base: vec3f = textureSampleLevel(map3,globe,uv,earthLod(pixelKm,vec2i(textureDimensions(map3,0)).x)).rgb;
  let sea: f32 = earthWater(base);
  let eddy: f32 = fbm(q*95.);
  let detailN: f32 = fbm(q*385. + vec3f(eddy*1.7));
  let shore: f32 = smoothstep(.225,.445,base.g);
  var ocean: vec3f = mix(vec3f(.009,.084,.171),vec3f(.038,.455,.54),shore);
  ocean *= .76 + .32*eddy + .19*detailN;
  let land: vec3f = base*vec3f(.925,.965,.928)*(vec3f(.56) + .53*base)*(.76 + .49*detailN);
  let shade: f32 = cloudShade(n,light,s,pixelKm);
  let direct: f32 = sqrt(max(0.,.5*(s + .043 + sqrt((s + .043)*(s + .043) + .003))));
  var c: vec3f = mix(land,ocean,sea)*(.065*vec3f(.6,.77,1.) + day*(.13 + direct)*earthSun(s))*(1. - .64*shade);
  // Orbital pixels average many wave slopes. Spread the glint along
  // the prevailing wind and let cloud shadow attenuate the direct beam.
  if(sea>0. && s>0.){
    let delta = reflect(rd,n)-light;
    let across = dot(delta,uFrame.earthAxes[1]);
    let slope = dot(delta,delta)+.85*across*across;
    let spread = exp(-slope*mix(4.,10.,eddy));
    let waves = .53+.77*detailN+.28*eddy;
    let fresnel = .026+.16*pow(1.-mu,4.);
    let transmission = smoothstep(0.,.19,s)*(1.-.94*shade);
    c += earthSun(s)*vec3f(.74,.9,1.)*sea*transmission*fresnel*spread*waves;
  }
  // Atmospheric scattering on the ground path, without the outer halo.
  let haze: f32 = (.228 + 1.16*exp(-mu*3.5))*day;
  c += vec3f(.054,.2,.403)*haze;
  c = mix(c,vec3f(.662,.852,1.07)*(.02 + day),exp(-mu*15.)*.84);
  c += vec3f(.005,.011,.023);
  var lights: vec3f = earthCity(uv,pixelKm);
  if(pixelKm<3.){
    let grid: f32 = smoothstep(.51,.714,fbm(q*3100.));
    lights *= mix(.08 + 1.82*grid,1.,smoothstep(.35,3.,pixelKm));
  }
  c += lights*(1. - .76*shade)*(1. - smoothstep(-.169,.018,s))*(.62 + .67*sqrt(mu));
  return c;
}

// Thin distant cloud approximation. The normal is sampled at the actual
// deck intersection, not the surface behind it. This gives parallax at dusk.
fn earthDeck(n: vec3f, rd: vec3f, light: vec3f, distanceKm: f32) -> vec4f {
  let s: f32 = dot(n,light);
  let mu: f32 = abs(dot(n,rd));
  let pixelKm: f32 = distanceKm*2.*uFrame.fov/uFrame.size.y;
  var p: vec3f = n*earthR + vec3f(.018,0.,.012)*uFrame.time;
  let m: f32 = weather(n,pixelKm);
  let mass: f32 = fbm(p*.022 + vec3f(15.));
  let roll: f32 = fbm(p*.135 + vec3f(mass*1.65));
  let fine: f32 = fbm(p*.78 + vec3f(roll*1.2));
  let micro: f32 = 1. - smoothstep(.31,3.2,pixelKm);
  var d: f32 = m*.99 + .33*(mass - .47) + .34*(roll - .48)*(.11 + .89*micro) + .25*(fine - .5)*micro;
  var a: f32 = smoothstep(.033,.87,d);
  a = 1. - pow(max(1. - a,0.),1./max(.49,sqrt(mu)));
  let shoulder = fbm(p*.135 + vec3f(mass*1.65) + light*.54);
  let facing = (roll-shoulder)*(.36+.64*micro);
  let silver = smoothstep(.03,.26,facing)*a*(1.-a);
  let top: f32 = clamp(.45 + .61*d + .69*facing + .37*(fine - .5)*micro,.21,1.09);
  let skyTint: vec3f = vec3f(.53,.688,.855);
  var cloud: vec3f = mix(vec3f(.051,.081,.134),skyTint*.31 + earthSun(s)*top*.84,earthDay(s + .017));
  cloud *= .67 + .36*sqrt(sat(s + .19));
  cloud += vec3f(.025,.066,.134)*exp(-abs(s)*8.);
  cloud += earthSun(s)*pow(sat(dot(rd,light)),15.)*earthDay(s + .09)*.36*(1. - a*.72);
  cloud += vec3f(.29,.353,.38)*pow(1. - mu,3.)*earthDay(s);
  cloud += earthSun(s)*silver*(.46+.88*pow(sat(dot(rd,light)),5.))*earthDay(s+.036);
  return vec4f(cloud,a);
}

// Ray marched cumulus. The shape is attached to the globe. One sample
// towards the light estimates which edges emerge from the larger cloud.
fn puff(p: vec3f, h: f32, cover: f32, sharp: f32) -> f32 {
  let mass: f32 = .72*noise(p*.147 + vec3f(12.6)) + .28*noise(p*.239);
  // Vary the top of each updraft independently of the broad weather
  // field. Narrow the density ramp at the top without adding march steps.
  let roll = noise(p*.385 + vec3f(mass*1.7));
  let billow = noise(p*1.17 + vec3f(mass*2.+.81*roll));
  let top = min(11.2,5.5 + cover*5. + 3.7*(roll-.5) + 1.6*(mass-.5));
  let body = smoothstep(1.45,2.35,h)*(1.-smoothstep(top-2.1,top+.8,h));
  let core = .51*cover + .81*mass + .095;
  let detail = (.23+.14*sharp)*(roll-.5) + (.058+.128*sharp)*(billow-.5);
  return body*smoothstep(.629,.844,core + detail);
}

fn earthCloudVolume(up: vec3f, rd: vec3f, light: vec3f, height: f32, a: f32, b: f32) -> vec4f {
  let span: f32 = min(36.,b - a);
  // Keep 15 common intervals at both qualities. Subdivide each one
  // continuously, conserving optical length as the budget changes.
  let stride: f32 = span/15.;
  let split: f32 = .5*uFrame.cloudDetail;
  let sharp: f32 = 1. - smoothstep(.4,1.6,stride*(1. - split));
  let jitter: f32 = (hash(fragCoord.xy) - .5)*.21;
  var point: vec3f = up*(earthR + height);
  var trans: f32 = 1.;
  var sum: vec3f = vec3f(0);
  let front: f32 = pow(sat(dot(rd,light)),10.);
  // At most 36 km of arc. Away from the poles the weather coordinates
  // are nearly linear here. Cross the longitude seam by the shortest arc.
  let first: vec3f = earthFrame(normalize(point + rd*a));
  let last: vec3f = earthFrame(normalize(point + rd*(a + span)));
  var startUV: vec2f = sphereUV(first);
  var deltaUV: vec2f = sphereUV(last) - startUV;
  deltaUV.x -= round(deltaUV.x);
  startUV.x += .06 + uFrame.time*.0000012;
  let polar: bool = max(abs(first.y),abs(last.y))>.98;
  let increment: i32 = select(2,1,uFrame.cloudDetail>0.);
  for(var i=0; i<30; i+=increment){
    if(trans<.016){
      break;
    }
    let second: bool = ((i & 1))!=0;
    let width: f32 = select(1. - split,split,second);
    let j: f32 = .22 + .56*fract(f32(i)*.618034) + jitter;
    let offset: f32 = f32(i/2) + (select(0.,1. - split,second)) + j*width;
    let t: f32 = a + offset*stride;
    let pos: vec3f = point + rd*t;
    let h: f32 = length(pos) - earthR;
    let n: vec3f = normalize(pos);
    var cover: f32;
    if(polar){cover = weather(n,0.);}
    else{cover = textureSampleLevel(map10,globe,startUV + deltaUV*(offset/15.),0.).r;}
    if(h>=8.95 + 5.*cover || h<=1.45){
      continue;
    }
    var p: vec3f = pos + vec3f(.018,0.,.012)*uFrame.time;
    // Soften the far end of the finite march at grazing angles.
    let d = puff(p,h,cover,sharp)*(1.-smoothstep(28.,36.,t-a));
    if(d<.006){
      continue;
    }
    let s: f32 = dot(n,light);
    let sh: f32 = puff(p + 1.72*light,h + 1.72*s,cover,sharp);
    let amb: f32 = smoothstep(1.4,8.,h);
    let edge = (1.-d)*exp(-sh*5.);
    let silver = edge*front*(.49+.93*trans);
    let bounce = (.09+.095*amb)*(1.-exp(-sh*3.))*d;
    let illum = exp(-3.1*sh)*(.25+.53*amb+front*.19)+silver+bounce;
    var rgb: vec3f = vec3f(.279,.373,.516)*(.71 + amb*.54) + earthSun(s)*illum;
    rgb = mix(vec3f(.044,.07,.116)*(.6 + amb),rgb,earthDay(s + .028));
    let alpha: f32 = 1. - exp(-1.3*d*stride*width);
    sum += alpha*trans*rgb;
    trans *= 1. - alpha;
  }
  let opacity: f32 = 1. - trans;
  if(opacity<=.001){
    return vec4f(0);
  }
  var color: vec3f = sum/vec3f(opacity);
  // Keep fine wisps on a continuous shell. Projecting onto the sampled
  // depth of each cloud stretches them across gaps between cloud banks.
  var p: vec3f = point + rd*(a + span*.34) + vec3f(.018,0.,.012)*uFrame.time;
  let turbulence = fbm(p*1.18);
  let curl = p*4.13 + vec3f(2.2*turbulence);
  let fleck = .63*noise(curl)+.26*noise(curl.yzx*2.36)+.11*noise(curl.zxy*5.2);
  let relief = fleck-noise(curl+light*.64);
  let billow = .42*(turbulence-.5)+.58*(fleck-.5);
  let fringe: f32 = smoothstep(0.,.21,opacity)*(1. - smoothstep(.63,1.,opacity));
  let side = 1.-abs(dot(rd,light));
  color *= 1. + billow*(.45+.66*fringe) + .36*side*relief;
  color += vec3f(.068,.093,.123)*fringe*(.54+billow)*earthDay(dot(up,light));
  return vec4f(color,sat(opacity + fringe*billow*1.14));
}

fn earthClouds(c: vec3f, rd: vec3f, up: vec3f, light: vec3f, height: f32, limit: f32, beam: ptr<function,vec3f>) -> vec3f {
  let y: f32 = dot(rd,up);
  let proj: f32 = -(earthR + height)*y;
  let outer: f32 = proj*proj + (12. - height)*(2.*earthR + height + 12.);
  if(outer<=0.){
    return c;
  }
  let inner: f32 = proj*proj + (1.45 - height)*(2.*earthR + height + 1.45);
  var a: f32 = max(0.,proj - sqrt(outer));
  var b: f32 = min(limit,proj + sqrt(outer));
  if(height<1.45){
    a = proj + sqrt(max(0.,inner));
  }else{
    if((inner>=0. && proj>0.)){
      b = min(b,proj - sqrt(inner));
    }
  }
  if(b<=a){
    return c;
  }
  let volume: f32 = 1. - smoothstep(31.,121.,a);
  var cloud: vec4f = vec4f(0);
  if(volume<1.){
    let t: f32 = mix(a,b,.5);
    let n: vec3f = normalize(up*(earthR + height) + rd*t);
    cloud = earthDeck(n,rd,light,t);
    cloud.a *= smoothstep(0.,9.,b - a);
  }
  if(volume>0.){
    var local: vec4f = earthCloudVolume(up,rd,light,height,a,b);
    let opacity: f32 = mix(cloud.a,local.a,volume);
    let parts1 = mix(cloud.rgb*cloud.a,local.rgb*local.a,volume)/vec3f(max(.0001,opacity));
    cloud.r = parts1.x;
    cloud.g = parts1.y;
    cloud.b = parts1.z;
    cloud.a = opacity;
  }
  let haze: f32 = (1. - exp(-a*.032))*exp(-height*.134);
  let parts2 = vec3f(.017,.028,.052)*(1. - earthDay(dot(up,light)))*volume;
  cloud.r += parts2.x;
  cloud.g += parts2.y;
  cloud.b += parts2.z;
  // The cloud itself fades into distant haze. Direct sunlight still
  // traverses its full optical depth, even at a grazing angle.
  let thin: f32 = 1. - cloud.a;
  (*beam) *= thin*thin;
  if((uFrame.nearID==3 && height<100.)){
    let angle: f32 = length(rd - light);
    let rim: f32 = thin*(.4 + 1.7*cloud.a)*exp(-angle*13.);
    let parts3 = earthSun(dot(up,light))*rim*uFrame.photometry.z*(1. - smoothstep(12.,100.,height));
    cloud.r += parts3.x;
    cloud.g += parts3.y;
    cloud.b += parts3.z;
  }
  return mix(c,cloud.rgb,cloud.a*(1. - .95*haze));
}

fn earthView(in_bg: vec3f, in_rd: vec3f, in_light: vec3f, in_disk: bool, in_distanceKm: f32, in_normal: vec3f, in_beam: vec3f) -> vec3f {
  let bg = in_bg;
  let rd = in_rd;
  let light = in_light;
  var disk = in_disk;
  var distanceKm = in_distanceKm;
  var normal = in_normal;
  var beam = in_beam;
  let up: vec3f = -normalize(uFrame.center[3]);
  let height: f32 = select((length(uFrame.center[3]) - 1.)*earthR,uFrame.alt,uFrame.nearID==3);
  let y: f32 = dot(up,rd);
  let tangent: f32 = (earthR + height)*sqrt(max(0.,1. - min(0.,y)*min(0.,y))) - earthR;
  if((!disk && ((tangent>160. || distanceKm<-(earthR + height)*y - 1500.)))){
    return bg + beam;
  }
  // Solve for one opaque hit before applying either material scale. Clouds
  // are clipped against that same hit, including along the shoreline.
  var c: vec3f = vec3f(0);
  var local: bool = false;
  if(((uFrame.nearID==3 && height<98.) && y<.78)){
    let weight: f32 = select(1. - smoothstep(2.,8.,height),1. - smoothstep(64.,98.,distanceKm),disk);
    if(weight>0.){
      var point: vec3f;
      local = earthGround(up,rd,light,y,height,weight,&distanceKm,&point,&c);
      if(local){
        normal = point;
        disk = true;
      }
    }
  }
  let distant: f32 = select(1.,smoothstep(25.,60.,distanceKm),local);
  if(!disk){
    c = earthHorizon(bg,up,rd,light,y,height,tangent,&beam);
  }else{
    if(distant>0.){
      var orbital: vec3f = earthOrbit(normal,rd,light,distanceKm);
      if(height<42.){
        var air: f32 = (1. - smoothstep(1.,42.,height))*(1. - exp(-distanceKm*.021));
        let haze: vec3f = earthHaze(dot(up,light),dot(rd,light));
        orbital = mix(orbital,haze,air);
      }
      c = select(orbital,mix(c,orbital,distant),local);
    }
  }
  c = earthClouds(c,rd,up,light,height,distanceKm,&beam);
  if(!disk){
    c += beam;
  }
  if(disk){
    var point: vec3f = rd*distanceKm;
    c *= 1. - .91*occlusion(point,normalize(uFrame.sun - point),9)*earthDay(dot(normal,light));
  }
  let mu: f32 = select(0.,sat(dot(-rd,normal)),disk);
  let s: f32 = dot(light,select(normalize(up - rd*min(0.,y)),normal,disk));
  let thin: f32 = smoothstep(.0,1.,height/earthR);
  var limb: f32 = select(exp(-max(0.,tangent)*mix(.029,.009,thin)),exp(-mu*5.48),disk);
  limb *= smoothstep(8.,145.,height)*(1. - smoothstep(70.,160.,tangent));
  let tint: vec3f = mix(vec3f(.1,.425,.901),vec3f(1.1,.392,.13),.92*exp(-abs(s + .03)*13.));
  let back: f32 = pow(sat(dot(light,rd)),34.);
  let dusk: f32 = smoothstep(-.33,-.115,s)*(1. - smoothstep(-.08,.12,s));
  // A thin copper arc remains along the refracting edge of the umbra.
  c += tint*limb*(.021 + .49*earthDay(s + .056));
  c += vec3f(1.,.29,.063)*limb*dusk*(.083 + .83*back)*(select(1.,exp(-mu*9.),disk));
  return c;
}
