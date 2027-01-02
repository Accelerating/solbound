fn satRead(uv: vec2f, i: i32, lod: f32) -> f32 {
  if(i!=0){
    if(lod<-.8){
      let dim = vec2f(textureDimensions(terrainMap,0));
      let q = fract(uv)*dim-vec2f(.5);
      let center = (floor(q)+vec2f(1.))/dim;
      return patchHeight(textureGather(2,terrainMap,tiled,center),fract(q));
    }
    return textureSampleLevel(terrainMap,tiled,uv,max(0.,lod)).b;
  }
  if(lod<.01){
    return localHeight(uv);
  }
  return relief(textureSampleLevel(terrainMap,tiled,uv,lod));
}

fn satLayer(delta: vec3f, w: vec3f, i: i32, t: f32) -> f32 {
  let tile: vec4f = uFrame.satTile[i];
  var p: vec3f = tile.xyz + delta*tile.w;
  let lod: f32 = log2(max(.0001,t*satPixel*tile.w));
  var h: f32 = 0.;
  if(w.x>0.){
    h += w.x*satRead(p.zy,i,lod);
  }
  if(w.y>0.){
    h += w.y*satRead(p.xz,i,lod);
  }
  if(w.z>0.){
    h += w.z*satRead(p.xy,i,lod);
  }
  h = (h - (select(.5,.25,i==0)))*satGain[i];
  // The only active shield is under the plume. Match satelliteTerrain
  // in terrain.js, including the central bowl and its raised rim.
  if(((i==0 && uFrame.nearID==11) && satAxis.z>.99)){
    var d: f32 = length((satAxis.xy*satRadius - ioVent) + delta.xy);
    if(d<7.8){
      h += 1.87*pow(1. - smoothstep(.52,7.8,d),1.8) - .45*(1. - smoothstep(.52,.83,d)) + .18*satBand((d - .8)*4.);
    }
  }
  return h;
}

fn satSample(p: vec3f, w: vec3f, lod: f32) -> vec4f {
  var v: vec4f = vec4f(0.);
  if(w.x>0.){
    v += w.x*textureSampleLevel(terrainMap,tiled,p.zy,lod);
  }
  if(w.y>0.){
    v += w.y*textureSampleLevel(terrainMap,tiled,p.xz,lod);
  }
  if(w.z>0.){
    v += w.z*textureSampleLevel(terrainMap,tiled,p.xy,lod);
  }
  return v;
}

// At the outer edge both height and its gradient reach zero, so a
// grazing ray can continue on the analytic sphere with no second image.
const cutoffs: array<f32,5> = array<f32,5>(satRange,32.,3.4,.34,.032);
// Outside projection seams each layer needs just one lookup. Static
// indices let the compiler specialise the packed crust and finer tiles.
fn iceLayer(delta: vec3f, w: vec3f, i: i32, t: f32) -> f32 {
  let tile: vec4f = uFrame.satTile[i];
  var p: vec3f = tile.xyz + delta*tile.w;
  let uv: vec2f = select(select(p.xz,p.zy,w.x>.5),p.xy,w.z>.5);
  var h: f32 = satRead(uv,i,log2(max(.0001,t*satPixel*tile.w)));
  let end: f32 = cutoffs[i];
  return (h - (select(.5,.25,i==0)))*satGain[i]*(1. - smoothstep(.48*end,end,t));
}

fn iceCut(delta: vec3f, t: f32) -> f32 {
  let site: vec3f = (satAxis - vec3f(0,0,1))*satRadius + delta;
  return europaRelief(site)*(1. - smoothstep(.48*satRange,satRange,t));
}

fn satGround(delta: vec3f, w: vec3f, t: f32) -> f32 {
  var h: f32 = 0.;
  if(uFrame.nearID==10){
    h = iceCut(delta,t);
    if(all(w==step(vec3f(.5),w))){
      h += iceLayer(delta,w,0,t);
      if(t<cutoffs[1]){
        h += iceLayer(delta,w,1,t);
      }
      if(t<cutoffs[2]){
        h += iceLayer(delta,w,2,t);
      }
      if(t<cutoffs[3]){
        h += iceLayer(delta,w,3,t);
      }
      if(t<cutoffs[4]){
        h += iceLayer(delta,w,4,t);
      }
      return h;
    }
  }
  for(var i=0; i<5; i++){
    let end: f32 = cutoffs[i];
    if(t>=end){
      break;
    }
    h += satLayer(delta,w,i,t)*(1. - smoothstep(.48*end,end,t));
  }
  return h;
}

fn satPoint(ray: vec3f, y: f32, t: f32, p: ptr<function,vec3f>) -> f32 {
  let dz: f32 = satEye + y*t;
  let d2: f32 = t*t*max(0.,1. - y*y);
  let u: f32 = satRadius + dz;
  var z: f32 = dz + d2/(u + sqrt(u*u + d2));
  (*p) = (ray*t + satAxis*(satEye - z))*(satRadius/(satRadius + z));
  return z;
}

fn satGap(in_ray: vec3f, in_y: f32, in_t: f32, p: ptr<function,vec3f>) -> f32 {
  let ray = in_ray;
  var y = in_y;
  var t = in_t;
  var z: f32 = satPoint(ray,y,t,p);
  let w: vec3f = select(satWeights(satAxis + (*p)/vec3f(satRadius)),satWeight,t<.3);
  var h: f32 = satGround((*p),w,t);
  return z - (select(h,max(0.,h),uFrame.nearID==12));
}

// Europa's baked crust tops out below .394 km, its three fault
// profiles add at most .151 km, and the finer layers add < .107 km.
// Use the same conservative envelope for camera rays and long shadows.
const europaCeiling: f32 = .70;
fn satTrace(in_ray: vec3f, in_y: f32, point: ptr<function,vec3f>) -> f32 {
  let ray = in_ray;
  var y = in_y;
  if((y>.85 || (y>=0. && satEye>3.))){
    return -1.;
  }
  var previous: f32 = 0.;
  var above: f32 = uFrame.alt + .003;
  var t: f32 = select(.0001,(satEye - 3.)/max(.0001,-y),satEye>3.);
  var limit: f32 = satRange;
  if(uFrame.nearID==10){
    let toward: f32 = -(satRadius + satEye)*y;
    let c: f32 = (satEye - europaCeiling)*(2.*satRadius + satEye + europaCeiling);
    let disc: f32 = toward*toward - c;
    if(disc<0.){
      return -1.;
    }
    // Even from inside the shell, upward rays can stop once they
    // clear the highest possible ridge.
    let exitKm: f32 = toward + sqrt(disc);
    if(exitKm<=0.){
      return -1.;
    }
    if(satEye>europaCeiling){
      t = c/exitKm;
    }
    limit = min(limit,exitKm);
  }
  for(var i=0; i<105; i++){
    if((t>limit || satEye + y*t>3.5)){
      break;
    }
    var gap: f32 = satGap(ray,y,t,point);
    if(gap<=0.){
      for(var j=0; j<9; j++){
        if((t - previous<t*uFrame.fov/uFrame.size.y*.57 || (uFrame.detail==0 && j==6))){
          break;
        }
        let mid: f32 = .5*(t + previous);
        let dh: f32 = satGap(ray,y,mid,point);
        if(dh>0.){
          previous = mid;
          above = dh;
        }else{
          t = mid;
          gap = dh;
        }
      }
      t = surfaceHit(previous,t,above,gap);
      satPoint(ray,y,t,point);
      return t;
    }
    if((t>=satRange || (gap>4. && y + t/(satRadius + satEye)>0.))){
      break;
    }
    previous = t;
    above = gap;
    let stepSize: f32 = (select(.018,.035,uFrame.detail==0)) + .092*smoothstep(57.,103.,f32(i));
    var slope: f32 = select(.81,1.18,(uFrame.nearID==10 || uFrame.nearID==13));
    // Steep downward rays converge quickly on the same bracket.
    slope *= 1. - .53*smoothstep(.21,.96,-y);
    // Test the last partial step too. Overshooting the analytic sphere
    // by even a fraction of a step would open a line of sky through it.
    t = min(satRange,t + max(t*stepSize + .000058,gap/max(.32,slope - y)));
  }
  return -1.;
}

// Evaluate each slope at its own texel scale to keep the ice from
// crawling as the view moves. Tilt on the ridges drives blue occlusion.
fn satGradient(p: vec3f, w: vec3f, x: vec3f, y: vec3f, t: f32, height: ptr<function,f32>) -> vec3f {
  let pixel: f32 = t*2.*uFrame.fov/uFrame.size.y;
  // Reuse the centre samples as the shadow origin. The cut contributes
  // to height only, since satGeology already supplies its slope.
  (*height) = 0.;
  if(uFrame.nearID==10){ (*height) = iceCut(p,t); }
  var sum: vec3f = vec3f(0.);
  for(var i=0; i<5; i++){
    let end: f32 = cutoffs[i];
    if(t>=end){
      break;
    }
    let stepKm: f32 = max(pixel,.8/(uFrame.satTile[i].w*f32(vec2i(textureDimensions(terrainMap,0)).x)));
    var z: f32 = satLayer(p,w,i,t);
    let l: f32 = satLayer(p - x*stepKm,w,i,t);
    var r: f32 = satLayer(p + x*stepKm,w,i,t);
    let a: f32 = satLayer(p - y*stepKm,w,i,t);
    let b: f32 = satLayer(p + y*stepKm,w,i,t);
    let fade: f32 = 1. - smoothstep(.48*end,end,t);
    (*height) += z*fade;
    sum += vec3f(.5*(l - r),.5*(a - b),l + r + a + b - 4.*z)*fade/vec3f(stepKm);
  }
  return sum;
}

fn satShade(p: vec3f, w: vec3f, light: vec3f, h: f32, t: f32, cosine: f32) -> f32 {
  if(cosine<-.03){
    return 0.;
  }
  if((cosine>.9 || t>46.)){
    return 1.;
  }
  var visibility: f32 = 1.;
  var d: f32 = max(.00052,2.*uFrame.fov*t/uFrame.size.y)*2.;
  for(var i=0; i<12; i++){
    if((d>11. || visibility<.01)){
      break;
    }
    if(((uFrame.nearID==10 && cosine>.04) && h + d*(cosine - .04)>europaCeiling)){
      break;
    }
    let rise: f32 = satGround(p + light*d,w,t + d) - h;
    visibility = min(visibility,smoothstep(-.087,.065,cosine + .025 + .5*d/satRadius - rise/d));
    d *= 2.44;
  }
  return mix(visibility,1.,smoothstep(21.,46.,t));
}

// Read the material's tangent-space slopes in the same three projections
// as the physical surface. Do not derive normals from adjacent screen rays.
fn satWeather(p: vec3f, w: vec3f, lod: f32, scale: f32, slope: ptr<function,vec3f>) -> vec2f {
  var mask: vec2f = vec2f(0.);
  if(w.x>0.){
    var m: vec4f = textureSampleLevel(blockMap,tiled,p.zy,lod);
    let parts1 = w.x*scale*(m.rg - vec2f(.5));
    (*slope).z += parts1.x;
    (*slope).y += parts1.y;
    mask += w.x*m.ba;
  }
  if(w.y>0.){
    var m: vec4f = textureSampleLevel(blockMap,tiled,p.xz,lod);
    let parts2 = w.y*scale*(m.rg - vec2f(.5));
    (*slope).x += parts2.x;
    (*slope).z += parts2.y;
    mask += w.y*m.ba;
  }
  if(w.z>0.){
    var m: vec4f = textureSampleLevel(blockMap,tiled,p.xy,lod);
    let parts3 = w.z*scale*(m.rg - vec2f(.5));
    (*slope).x += parts3.x;
    (*slope).y += parts3.y;
    mask += w.z*m.ba;
  }
  return mask;
}

// The sky and its reflection use the same horizon, cloud shadows and
// broad scattering lobe. Vary clouds slowly in the tidal frame.
fn hazeOpening(up: vec3f, light: vec3f) -> vec3f {
  // A broad break in the cloud deck tracks the projected solar azimuth.
  return normalize(up + 1.15*(light - up*dot(up,light)));
}

fn titanDome(r: vec3f, up: vec3f, light: vec3f) -> vec3f {
  var y: f32 = dot(r,up);
  var p: vec3f = (r - up*y)*.77 + up*(.63 + 2.8*y);
  var haze: f32 = noise(p*5. + vec3f(uFrame.time*.002,0.,0.));
  let sheets: f32 = fbm(p*8. + vec3f(haze*.72) + vec3f(0.,uFrame.time*.006,0.));
  let vapor: f32 = .45*haze + .35*sheets + .2*noise(p*43. + vec3f(sheets));
  let sunward: f32 = sat(dot(light,r));
  let rim: f32 = exp(-max(0.,y)*8.);
  let mist: f32 = exp(-abs(y - .054 + .027*(vapor - .5))*26.);
  // A gap in the haze lets a band of diffuse light reach the sea.
  let titanOpening: vec3f = hazeOpening(up,light);
  let beam: f32 = pow(sat(dot(r,titanOpening)),21.);
  let stripe: f32 = pow(sat(dot(r,titanOpening)),109.);
  var cloud: vec3f = mix(vec3f(.309,.12,.046),vec3f(1.,.573,.26),exp(-max(0.,y)*3.7));
  cloud += vec3f(.43,.326,.165)*(beam + .77*stripe)*(.42 + vapor);
  cloud += vec3f(.195,.129,.07)*mist + vec3f(.585,.398,.205)*(vapor - .52)*(.97 - .62*rim);
  return cloud + vec3f(1.,.826,.485)*(.78*pow(sunward,6.) + 1.3*pow(sunward,120.));
}

fn lakeHorizon(p: vec3f, w: vec3f, r: vec3f, up: vec3f, t: f32) -> f32 {
  // Trace a handful of coarse elevations, ignoring nearby ripples.
  let rise: f32 = dot(r,up);
  var bank: f32 = 0.;
  if(rise>.42){
    return 1.;
  }
  var h: vec3f = r - rise*up;
  var d: f32 = .097;
  for(var j=0; j<7; j++){
    var z: f32 = satLayer(p + h*d,w,0,t + d);
    bank = max(bank,z/d - .5*d/satRadius);
    d *= 2.08;
  }
  let blur: f32 = .043 + .068*smoothstep(.07,.64,t);
  return smoothstep(bank - blur,bank + blur,rise);
}

fn satSurface(in_rd: vec3f, in_ray: vec3f, in_p: vec3f, in_sunDir: vec3f, in_t: f32) -> vec3f {
  let rd = in_rd;
  let ray = in_ray;
  var p = in_p;
  let sunDir = in_sunDir;
  var t = in_t;
  let radial: vec3f = satAxis + p/vec3f(satRadius);
  let w: vec3f = satWeights(radial);
  let east: vec3f = normalize(cross(select(vec3f(0,1,0),vec3f(0,0,1),abs(radial.z)<.92),radial));
  let north: vec3f = cross(radial,east);
  let light: vec3f = sunDir*landscape;
  let giant: vec3f = normalize(uFrame.center[select(6,5,uFrame.nearID<12)])*landscape;
  let sunUp: f32 = dot(radial,light);
  let day: f32 = (select(smoothstep(-.105,.105,sunUp),smoothstep(-.16,.19,sunUp),uFrame.nearID==12))*parentLight(uFrame.nearID,t*rd);
  let resolved: f32 = 1. - smoothstep(16.,satRange,t);
  var reliefLight: f32 = 0.;
  var emission: f32 = 0.;
  var regional: vec3f = vec3f(0.);
  var iceSlope: vec3f = vec3f(0.);
  if(uFrame.nearID!=12){
    regional = satGeology(uFrame.nearID,landscape*radial,sunDir,t,sat(-dot(ray,radial)),&reliefLight,&emission,&iceSlope);
  }
  var h = 0.;
  if(uFrame.nearID==12){ h = satGround(p,w,t); }
  let lake: bool = (uFrame.nearID==12 && h<0.);
  var slope = vec3f(0.);
  if(!lake){ slope = satGradient(p,w,east,north,t,&h); }
  let coord: vec3f = uFrame.satTile[0].xyz + p*uFrame.satTile[0].w;
  let terrain: vec4f = satSample(coord,w,max(0.,log2(max(.001,t*satPixel*uFrame.satTile[0].w))));
  var pigment: f32 = terrain.a;
  let close: f32 = 1. - smoothstep(.04,.55,t);
  let grit: vec3f = (uFrame.satTile[4].xyz + p*uFrame.satTile[4].w)*128.;
  var grain: f32 = 0.;
  var crack: f32 = 0.;
  var weather: f32 = 0.;
  var micro: vec3f = vec3f(0.);
  if(lake){
    let tide: vec3f = coord*1472.;
    let wind: f32 = noise(tide + vec3f(uFrame.time*.26,0.,3.));
    let ripples: f32 = noise(tide*vec3f(2.,11.,1.) + vec3f(wind) + vec3f(uFrame.time*.55));
    let waves: vec3f = uFrame.satTile[3].xyz + p*uFrame.satTile[3].w;
    let swell: f32 = noise(waves*vec3f(8.,24.,8.) + vec3f(uFrame.time*.29));
    let wave: f32 = noise(waves*vec3f(32.,88.,8.) + vec3f(swell) + vec3f(uFrame.time*.73));
    let cap: f32 = noise(grit*vec3f(.25,.75,.25) + vec3f(uFrame.time*.77));
    let scale: f32 = 1. - smoothstep(.034,.61,t);
    let chop: f32 = (swell - .5)*.084 + (wave - .5)*.091*scale + (cap - .5)*.052*(1. - smoothstep(.012,.125,t));
    let gust: f32 = (.57 + .82*noise(coord*144. + vec3f(uFrame.time*.031)))*(.46 + .54*scale);
    let parts4 = (vec2f(wind - .5,ripples - .5)*vec2f(.078,.084) + vec2f(chop,chop*1.45))*gust;
    slope.x = parts4.x;
    slope.y = parts4.y;
  }else{
    var footprint: f32 = t*2.*uFrame.fov/uFrame.size.y*f32(vec2i(textureDimensions(blockMap,0)).x);
    footprint *= inverseSqrt(max(.14,abs(dot(ray,radial))));
    for(var i=1; i<5; i++){
      let tile: vec4f = uFrame.satTile[i];
      let lod: f32 = log2(max(.0001,footprint*tile.w));
      if(lod>7.){
        break;
      }
      let q: vec3f = tile.xyz + p*tile.w;
      let activeLayer: f32 = 1. - smoothstep(3.4,7.,lod);
      let blend: f32 = activeLayer*(.18 + .82*smoothstep(-4.,.4,lod));
      let mark: vec2f = satWeather(q + vec3f(f32(i)*.237),w,max(0.,lod),blend,&micro);
      grain += activeLayer*(satSample(q,w,max(0.,lod)).b - .5);
      weather += blend*(mark.y - .5);
      crack = max(crack,mark.x*activeLayer*(.55 + .45*smoothstep(-4.,-.3,lod)));
    }
    if(close>0.){
      let cells: vec3f = vec3f(noise(grit),noise(grit*2.25),noise(grit*7.)) - vec3f(.5);
      let parts5 = close*(cells.xy*.089 + vec2f(cells.z*.023));
      slope.x += parts5.x;
      slope.y += parts5.y;
      grain += close*dot(cells,vec3f(.11,.069,.043));
    }
    let parts6 = select(.81,.63,uFrame.nearID==11);
    slope.x *= parts6;
    slope.y *= parts6;
    if(uFrame.nearID==10){
      let parts7 = vec2f(dot(east,iceSlope),dot(north,iceSlope));
      slope.x += parts7.x;
      slope.y += parts7.y;
    }
    slope.z *= .75;
  }
  let normal: vec3f = normalize(radial + east*slope.x + north*slope.y + micro*resolved*(select(1.04,1.46,uFrame.nearID==11)));
  let worldNormal: vec3f = landscape*normal;
  let nl: f32 = sat(dot(normal,light) + reliefLight*(1. - resolved));
  let nv: f32 = sat(-dot(normal,ray));
  let ao: f32 = mix(1.,clamp(.979 - .58*slope.z - .13*crack,.27,1.),resolved);
  var shadow: f32 = shipShadow(rd,sunDir,t);
  if(((!lake && t<46.) && day*shadow>0.)){
    shadow *= satShade(p,w,light,h,t,sunUp);
  }
  let diffuse: f32 = day*shadow*(select(satDiffuse(nl,nv),pow(nl,.77),uFrame.nearID==12));
  let gloss: f32 = sat(dot(reflect(ray,normal),light));
  let spec: f32 = pow(gloss,92.)*day*shadow;
  let side: f32 = pow(1. - nv,3.);
  let bounce: f32 = sat(dot(normal,giant) + .16);
  let planetLight: vec3f = select(vec3f(.182,.18,.16),vec3f(.229,.161,.113),uFrame.nearID<12);
  let ambient: vec3f = satelliteNight + parentBounce(uFrame.nearID,normal,giant,light);
  let backlight: f32 = pow(sat(dot(ray,light)),4.);
  let reflection: vec3f = reflect(ray,normal);
  let parentDisc: f32 = smoothstep(.83,.995,dot(reflection,giant))*diffusePhase(giant,light);
  // Broaden the scatter under a frost crust. In a fresh cut the red
  // channel is absorbed first, leaving a narrow blue transmitted edge.
  let icePath = resolved*smoothstep(.12,.81,crack+.32*length(micro));
  let lip = smoothstep(.04,.28,length(micro))*(1.-icePath)*resolved;
  let through = exp(-vec3f(2.64,1.07,.45)*(.42+icePath+.65*side));
  let transmitted = through*(.18+.42*backlight+.18*side)*icePath*day*ao;
  var albedo: vec3f;
  var col: vec3f;
  if(uFrame.nearID==11){
    // The relief tile repeats but the active lava and plume do not.
    let ventDistance: f32 = length((radial - vec3f(0,0,1))*satRadius - vec3f(ioVent,0.));
    let activeVent: f32 = 1. - smoothstep(8.,13.,ventDistance);
    let ash: f32 = .38*(1. - smoothstep(.33,.429,terrain.b));
    pigment = mix(ash,pigment,activeVent);
    let cinder: f32 = smoothstep(.067,.51,length(slope.xy) + .21*grain);
    let clinker: f32 = smoothstep(.17,.62,weather + .24*cinder + .31*grain + .9*pigment);
    let deposit: f32 = sat(.42 + grain*1.32 - weather*.85 + .12*cinder);
    var sulfur: vec3f = mix(vec3f(.412,.137,.055),vec3f(.979,.793,.398),smoothstep(.04,.64,deposit));
    sulfur = mix(sulfur,vec3f(.931,.88,.753),smoothstep(.51,.92,deposit));
    let charred: f32 = sat(.83*clinker + smoothstep(.054,.33,pigment) + .19*crack + .52*smoothstep(.13,.36,grain)*cinder);
    let rock: vec3f = mix(sulfur,vec3f(.143,.106,.094),charred)*clamp(.85 + grain + .35*weather,.5,1.39);
    albedo = mix(regional,rock,resolved*(.57 + .43*charred));
    let flow: f32 = noise(coord*464. + vec3f(uFrame.time*.13));
    let crust: f32 = sat(.44 + .75*weather + .41*grain + .55*(flow - .5) - .52*crack);
    let molten: f32 = smoothstep(.32,.86,pigment + .12*crack - .235*crust);
    let core: f32 = molten*smoothstep(.48,.93,pigment - .52*crust);
    // Split the cooling rafts only where hot material is already present.
    let ember = smoothstep(.24,.75,crack+.18*cinder)*smoothstep(.10,.49,pigment);
    let skin = (1.-molten)*ember*(.76+.24*flow);
    albedo *= 1.-.29*clinker*resolved;
    col = albedo*(ambient + diffuse*mix(vec3f(1.),vec3f(1.14,1.01,.87),resolved))*ao;
    var lava: vec3f = vec3f(1.62,.201,.019)*molten*(.52 + .46*flow) + vec3f(1.27,.662,.117)*core;
    lava += vec3f(.41,.076,.012)*pigment*pigment;
    // A coarse footprint gathers the neighbouring hot channels. Their
    // light reaches the cooler banks even on the night side.
    let pool: f32 = satSample(coord,w,4.).a;
    let spill: f32 = smoothstep(.07,.64,pool)*(1. - molten)*activeVent;
    lava += vec3f(1.28,.55,.092)*core+vec3f(2.21,.385,.033)*skin;
    col += mix(sulfurGlow*emission,lava*activeVent,resolved);
    col += vec3f(.95,.258,.041)*spill*resolved*(.41 + .59*cinder)*ao;
  }else{
    if(uFrame.nearID==12){
      let wet: f32 = smoothstep(.06,.91,pigment - .19*weather);
      let sand: f32 = sat(.43 + .66*grain + .75*weather);
      var beach: vec3f = mix(vec3f(.28,.124,.043),vec3f(.85,.514,.218),sand);
      beach = mix(beach,vec3f(.136,.079,.058),sat(wet*.81 + .6*crack));
      // Dark saturated sediment gathers where the lake meets the shore.
      let bank = exp(-abs(h)*248.)*resolved;
      let cobble = smoothstep(.14,.56,crack+.27*grain)*resolved;
      beach *= mix(vec3f(1.),vec3f(.46,.57,.64),bank);
      beach = mix(beach,vec3f(.153,.097,.073)*(.86+.54*weather),cobble*.74);
      albedo = select(beach,vec3f(.028,.027,.031),lake);
      col = albedo*(.049 + day*(.31 + .65*diffuse))*ao*(.58 + .42*ao);
      if(lake){
        var r: vec3f = reflection;
        let sky: f32 = lakeHorizon(p,w,r,radial,t);
        let fresnel: f32 = .032 + .94*pow(1. - nv,4.32);
        let wind: f32 = smoothstep(.02,.37,nv)*(1. - smoothstep(.45,.92,nv));
        var reflected: vec3f = mix(vec3f(.184,.101,.058),titanDome(r,radial,light),sky);
        let glint: f32 = pow(sat(dot(r,hazeOpening(radial,light))),138.);
        reflected += vec3f(.86,.58,.31)*glint*sky;
        let highlight: f32 = min(2.5,mineralGlint(normal,ray,light,.24 + .29*wind));
        // Low-angle rays pick up the bright haze just above the far bank.
        let horizon: f32 = exp(-abs(dot(r,radial))*6.);
        reflected += vec3f(.79,.483,.21)*sky*horizon*(.35 + .65*sat(dot(r,light)));
        col += day*(reflected*(.082 + .97*fresnel) + vec3f(1.42,.829,.41)*highlight*shadow*sky);
        col += vec3f(.193,.116,.063)*wind*day*sat(6.*length(slope.xy));
      }else{
        col += max(wet,bank)*day*vec3f(.31,.17,.067)*(.66*side + .38*spec);
        col += cobble*shadow*day*vec3f(.44,.29,.165)*pow(gloss,46.);
      }
    }else{
      if(uFrame.nearID==10){
        // Keep the orbital albedo all the way to the ice. The tile contributes
        // small deviations around that colour, never a second set of bands.
        let wall: f32 = smoothstep(.18,.83,length(slope.xy));
        let rift: f32 = smoothstep(.28,.88,crack + .13*grain)*resolved;
        let rust: f32 = smoothstep(.015,.255,regional.r - regional.b);
        let powder: f32 = smoothstep(.19,.81,weather + .66*grain + .44*pigment)*resolved;
        var ice: vec3f = mix(regional,vec3f(.872,.901,.918),.33*powder);
        ice = mix(ice,europaDeposit,rust*resolved*(.37*pigment + .20*rift));
        var exposed: f32;
        ice = europaIce(ice,wall,rift,&exposed);
        albedo = ice*clamp(1. + (.47*grain + .24*weather)*resolved - .159*rift,.52,1.26);
        var fill: vec3f = mix(vec3f(.026,.031,.034)*resolved,europaWallLight,wall);
        fill += iceTransmission(wall,exposed,nl,backlight);
        col = albedo*(ambient + vec3f(diffuse) + day*fill)*ao;
        let glassy = sat(exposed+.41*icePath)*(1.-.7*powder);
        col *= vec3f(1.)-vec3f(.42,.21,.086)*icePath;
        col += transmitted*(1.-.55*rust)+vec3f(.19,.235,.24)*lip*diffuse*ao;
        let glint: f32 = min(1.56,mineralGlint(normal,ray,light,.74 - .46*glassy));
        col += resolved*ao*(planetLight*parentDisc*(.19 + side)*glassy + vec3f(.47,.617,.74)*glint*day*shadow);
        col += vec3f(.049,.119,.168)*exposed*day*(1. - nl + .34*side)*ao*resolved;
        col += vec3f(.91,.966,1.)*(spec*(.12 + .38*exposed) + side*bounce*.077)*ao*resolved;
      }else{
        let wall: f32 = smoothstep(.093,.67,length(slope.xy));
        let glacial: f32 = sat(.27 + weather + .88*grain);
        let rift: f32 = smoothstep(.24,.87,crack + .14*grain);
        let deep: f32 = smoothstep(.18,.93,pigment + rift*.21 - .41*weather);
        let frost: f32 = sat(.765 + .25*glacial + .18*weather - .35*wall - .25*deep);
        let clearIce: vec3f = vec3f(.134,.351,.482);
        let snow: vec3f = vec3f(.883,.955,1.);
        var ice: vec3f = mix(clearIce,snow,frost);
        ice = mix(ice,clearIce,.72*deep);
        ice = mix(ice,clearIce,.43*rift);
        albedo = mix(regional,ice*clamp(.97 + .42*grain + .28*weather - .16*rift,.49,1.29),.89*resolved);
        let back: f32 = backlight;
        let scatter: f32 = (.23 + .57*wall + .17*side)*(1. - .57*nl);
        var fill: vec3f = mix(vec3f(.128,.215,.287),vec3f(.215,.322,.39),wall)*day;
        col = albedo*(ambient + fill*resolved + mix(vec3f(1.),vec3f(1.08,1.032,.986),resolved)*diffuse)*ao;
        let clear = sat(deep+rift*.33+.32*icePath);
        col *= vec3f(1.)-vec3f(.56,.28,.14)*icePath;
        col += transmitted*1.23+vec3f(.19,.248,.31)*lip*frost*diffuse*ao;
        let glint: f32 = min(1.8,mineralGlint(normal,ray,light,.77 - .43*clear));
        col += vec3f(.036,.156,.206)*day*scatter*(.45 + back + .28*rift)*ao*resolved;
        col += (iceTransmission(wall,clear,nl,back)*day + planetLight*parentDisc*clear*side + vec3f(.55,.69,.78)*glint*day*shadow)*resolved*ao;
        col += vec3f(.796,.931,1.)*(spec*(.17 + .62*wall + .41*rift) + side*bounce*.109)*ao*resolved;
      }
    }
  }
  col += localLamps(rd,worldNormal,t,albedo*ao);
  return col;
}

// A vertical vent anchored to a real position on the crust. Integrate a
// short chord across the expanding column, clipped by the terrain depth.
fn vent(bg: vec3f, eye: vec3f, ray: vec3f, source: vec3f, limit: f32, lava: bool, seed: f32) -> vec3f {
  var v: vec3f = eye - source;
  let planar: f32 = max(.00001,dot(ray.xy,ray.xy));
  var t: f32 = clamp(-dot(v.xy,ray.xy)/planar,0.,limit);
  let q: vec3f = v + ray*t;
  let extent: f32 = select(11.,8.4,lava);
  let width: f32 = select(.047 + .072*q.z,.37 + .097*q.z + .048*q.z*q.z,lava);
  if(((q.z<-.6 || q.z>extent + 1.) || length(q.xy)>width*3. + .16)){
    return bg;
  }
  let halfSpan: f32 = min(12.,2.4*max(.16,width)*inverseSqrt(planar));
  let start: f32 = max(0.,t - halfSpan);
  let stop: f32 = min(limit,t + halfSpan);
  var density: f32 = 0.;
  var fire: f32 = 0.;
  let clock: f32 = wrap1(uFrame.time,256.);
  for(var i=0; i<8; i++){
    let s: vec3f = v + ray*mix(start,stop,(f32(i) + .5)/8.);
    var z: f32 = s.z;
    if((z<0. || z>extent)){
      continue;
    }
    let w: f32 = select(.047 + .072*z,.37 + .097*z + .048*z*z,lava);
    let flow: vec3f = vec3f(s.xy/vec2f(max(.12,w)),z - clock*(select(2.6,.93,lava)));
    let n: f32 = noise(flow*1.92 + vec3f(seed));
    let particles: f32 = noise(flow*6.1 + vec3f(n*2.));
    var r: f32 = length(s.xy + vec2f(.052*z*(select(-.34,1.15,lava)),0.))/w;
    var k: f32 = exp(-r*r*(select(1.28,1.45,lava)))*(1. - smoothstep(.41*extent,extent,z));
    k *= smoothstep(.16,.84,n + .47*(particles - .5))*smoothstep(0.,.21,z);
    density += k/max(.23,w);
    if(lava){
      fire += k*exp(-z*.96)*particles;
    }
  }
  let cover: f32 = 1. - exp(-density*(stop - start)*(select(.203,.155,lava)));
  var tint: vec3f = select(vec3f(.748,.945,1.12),vec3f(.136,.084,.063),lava);
  if(!lava){
    let light: vec3f = normalize(uFrame.sun)*landscape;
    let phase: f32 = pow(sat(dot(ray,light)),8.);
    let lit: f32 = smoothstep(-.19,.12,dot(satAxis,light))*parentLight(uFrame.nearID,vec3f(0.));
    tint *= .077 + lit*(.93 + 1.62*phase);
  }
  return mix(bg,tint,(select(cover*.77,sqrt(cover),lava))) + vec3f(1.41,.28,.035)*fire;
}

fn satelliteView(bg: vec3f, in_rd: vec3f, in_sunDir: vec3f, in_local: bool, disc: f32) -> vec3f {
  let rd = in_rd;
  let sunDir = in_sunDir;
  let local = in_local;
  landscape = uFrame.satelliteFrames[uFrame.nearID - 10];
  satRadius = radii[uFrame.nearID];
  satAxis = -normalize(uFrame.center[uFrame.nearID])*landscape;
  satWeight = satWeights(satAxis);
  let ray: vec3f = rd*landscape;
  var y: f32 = dot(ray,satAxis);
  satPixel = 2.*uFrame.fov*f32(vec2i(textureDimensions(terrainMap,0)).x)/uFrame.size.y;
  satEye = uFrame.satAltitude + .003;
  var limit: f32 = select(disc,1.e8,disc<0.);
  var col: vec3f = bg;
  if(local){
    if(uFrame.nearID==12){
      waterBelow = step(uFrame.satAltitude - uFrame.alt,.000001);
    }
    var point: vec3f;
    var t: f32 = satTrace(ray,y,&point);
    let radial: f32 = satRadius + satEye;
    let d2: f32 = satRadius*satRadius - radial*radial*(1. - y*y);
    let farHit: f32 = select(-1.,-radial*y - sqrt(d2),(y<0. && d2>=0.));
    if(t>0.){
      groundRange = t*1000.;
      limit = t;
      col = satSurface(rd,ray,point,sunDir,t);
    }else{
      if(farHit>=satRange){
        limit = farHit;
        let n: vec3f = normalize(landscape*(satAxis*radial + ray*farHit));
        col = satelliteOrbit(uFrame.nearID,n,rd,sunDir,farHit);
      }
    }
  }
  if((uFrame.nearID==12 && uFrame.alt<210.)){
    // Enter the haze above the terrain range. As the slant path shortens,
    // the nearest headlands emerge first, through the same moving banks.
    let layer: f32 = 1. - smoothstep(titanCeiling,210.,uFrame.alt);
    let s: f32 = dot(sunDir,landscape*satAxis);
    let day: f32 = smoothstep(-.22,.16,s)*parentLight(12,rd*min(30.,limit));
    let bankPoint: vec3f = satAxis*(satRadius + satEye) + ray*min(limit*.48,18.);
    var bank: f32 = fbm(bankPoint*.066 + vec3f(uFrame.time*.009,0.,0.));
    let mist: f32 = noise(bankPoint*.29 + vec3f(bank*1.8));
    var density: f32 = .035 + .034*bank + .012*mist;
    let path: f32 = 1. - exp(-limit*density)*(1. - smoothstep(64.,titanCeiling,limit));
    var haze: vec3f = titanDome(ray,satAxis,sunDir*landscape);
    haze = mix(haze,vec3f(.925,.598,.293)*(.71 + .42*bank + .16*mist),smoothstep(3.,61.,uFrame.alt));
    haze += vec3f(.092,.058,.028)*(bank - .5)*smoothstep(.7,5.,uFrame.alt);
    col = mix(col,haze*(.028 + day*.89),path*layer);
  }
  if((uFrame.nearID==11 || uFrame.nearID==13)){
    let eye: vec3f = (satAxis - vec3f(0,0,1))*satRadius + satAxis*satEye;
    if(length(eye)<300.){
      var v: vec3f = col;
      if(uFrame.nearID==11){
        v = vent(v,eye,ray,vec3f(ioVent,1.83),limit,true,4.);
      }else{
        v = vent(v,eye,ray,vec3f(-1.52,5.,-.34),limit,false,7.);
        v = vent(v,eye,ray,vec3f(-1.35,6.3,-.35),limit,false,14.);
        v = vent(v,eye,ray,vec3f(-1.91,8.7,-.38),limit,false,41.);
      }
      col = mix(col,v,1. - smoothstep(155.,300.,length(eye)));
    }
  }
  return col;
}
