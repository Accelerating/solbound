// The tile origins are reduced in double precision on the CPU. Blend the
// strongest of the three projections, so slopes stay fixed when banking.
var<private> tileWeights: vec3f;
var<private> earthPixel: f32;
fn soilTile(p: vec3f, i: i32, t: f32) -> vec4f {
  let tile: vec4f = uFrame.earthTile[i];
  let uv: vec3f = tile.xyz + p*tile.w;
  let lod: f32 = log2(max(1.,earthPixel*t*tile.w));
  var v: vec4f = vec4f(0);
  if(tileWeights.x>0.){
    v += tileWeights.x*textureSampleLevel(terrainMap,tiled,uv.zy,lod);
  }
  if(tileWeights.y>0.){
    v += tileWeights.y*textureSampleLevel(terrainMap,tiled,uv.xz,lod);
  }
  if(tileWeights.z>0.){
    v += tileWeights.z*textureSampleLevel(terrainMap,tiled,uv.yx,lod);
  }
  return v;
}

fn soilHeight(p: vec3f, i: i32, t: f32) -> f32 {
  // Resolve metre-scale terraces on the three broadest layers without
  // forcing full-resolution sampling beyond the near slope.
  if((i<3 && t<.24)){
    let tile: vec4f = uFrame.earthTile[i];
    let fade: f32 = smoothstep(1.,2.,max(t/.12,2.*earthPixel*t*tile.w));
    if(fade<1.){
      let h: f32 = preciseHeight(terrainMap,tile.xyz + p*tile.w,tileWeights);
      if(fade==0.){
        return h - .315;
      }
      return mix(h,relief(soilTile(p,i,t)),fade) - .315;
    }
  }
  return relief(soilTile(p,i,t)) - .315;
}

const earthScale: array<vec3f,6> = array<vec3f,6>(vec3f(2.66,88.,140.),vec3f(.416,22.,44.),vec3f(.045,3.,8.),vec3f(.0054,.53,1.1),vec3f(.00086,.081,.17),vec3f(.000092,.009,.021));
fn soilGain(i: i32, t: f32) -> f32 {
  let k: vec3f = earthScale[i];
  return k.x*(1. - smoothstep(k.y,k.z,t));
}

// Skew the wave profile to give the dunes a long windward slope and a
// sharper slip face. Integral frequencies keep the crests fixed on wrap.
fn dunes(p: vec3f) -> f32 {
  let uv: vec3f = uFrame.earthTile[1].xyz + p*uFrame.earthTile[1].w;
  let bend: f32 = sin(dot(uv,vec3f(7.,4.,5.))*2.*PI);
  let arc: f32 = cos(dot(uv,vec3f(12.,9.,-4.))*2.*PI + .82*bend);
  let phase: f32 = fract(dot(uv,vec3f(23.,-16.,21.)) + .29*bend + .14*arc);
  let h: f32 = min(phase/.64,(1. - phase)/.36);
  return h*h*(2.7 - 1.7*h)*(.78 + .18*arc);
}

var<private> sandCover: f32;
fn upland(p: vec3f, t: f32) -> f32 {
  var height: f32 = 0.;
  for(var i=0; i<6; i++){
    if(t>=earthScale[i].z){
      break;
    }
    height += soilHeight(p,i,t)*soilGain(i,t);
  }
  if(sandCover>.01){
    height += .085*sandCover*(dunes(p) - .34);
  }
  return height;
}

fn landDatum(scaleH: f32) -> f32 {
  return max(.015,.56 + scaleH*upland(vec3f(0),0.));
}

fn soilSlope(p: vec3f, east: vec3f, north: vec3f, t: f32) -> vec3f {
  var sum: vec3f = vec3f(0.);
  for(var i=0; i<6; i++){
    if(t>=earthScale[i].z){
      break;
    }
    let e: f32 = max(1./uFrame.earthTile[i].w,t*earthPixel)/f32(vec2i(textureDimensions(terrainMap,0)).x);
    let u: vec3f = east*e;
    var v: vec3f = north*e;
    let a: f32 = soilHeight(p - u,i,t);
    let b: f32 = soilHeight(p + u,i,t);
    var c: f32 = soilHeight(p - v,i,t);
    let d: f32 = soilHeight(p + v,i,t);
    let cavity: f32 = a + b + c + d - 4.*soilHeight(p,i,t);
    sum += vec3f(.5*(a - b),.5*(c - d),cavity)*soilGain(i,t)/vec3f(e);
  }
  if(sandCover>.01){
    let e: f32 = max(.001,t*uFrame.fov/uFrame.size.y);
    let parts1 = .0425*sandCover*vec2f(dunes(p - e*east) - dunes(p + e*east),dunes(p - e*north) - dunes(p + e*north))/vec2f(e);
    sum.x += parts1.x;
    sum.y += parts1.y;
  }
  return sum;
}

// The night atlas only tells us where a settlement is. Subdivide it into
// curved arterial roads, residential blocks and isolated pinpoints of light.
fn cityStreets(p: vec3f, up: vec3f, t: f32, city: vec3f) -> vec3f {
  let uv: vec3f = uFrame.earthTile[1].xyz + p*uFrame.earthTile[1].w;
  let a: vec3f = abs(up);
  var v: vec2f = select(select(uv.xy,uv.xz,a.y>a.z),uv.zy,a.x>max(a.y,a.z));
  var district: vec2f = vec2f(2.*v.x + v.y,2.*v.y - v.x);
  district += .013*sin(2.*PI*district.yx*2.) + .004*cos(6.*PI*district);
  let pixelKm: f32 = t*2.*uFrame.fov/uFrame.size.y;
  let blocks: vec2f = fract(district*28.);
  let cell: f32 = hash(floor(fract(district)*28.));
  let d: vec2f = abs(blocks - vec2f(.5));
  let b: f32 = 5.*pixelKm;
  let streets: f32 = (1. - smoothstep(.002,.019 + b,min(d.x,d.y)))*(.016/(.016 + b));
  let route: vec2f = abs(fract(district*5. + vec2f(.37)) - vec2f(.5));
  let road: f32 = (1. - smoothstep(.001,.008 + pixelKm,min(route.x,route.y)))*(.009/(.009 + pixelKm));
  let lot: vec2f = fract(district)*448.;
  let lamp: f32 = hash(floor(lot));
  let radius: f32 = length(fract(lot) - vec2f(.5));
  var windows: f32 = smoothstep(.62,.97,lamp)*smoothstep(.23,.77,cell);
  windows *= exp(-radius*radius*19.);
  let lights: f32 = windows*(1. - smoothstep(.005,.022,pixelKm)) + .61*streets + .93*road;
  let tint: vec3f = mix(vec3f(1.,.415,.096),vec3f(.64,.847,1.),smoothstep(.55,.92,cell));
  return (tint*sqrt(city.r)*lights + city*.034)*smoothstep(.018,.47,t);
}

// Long swell carries the short waves. Use the same displacement function
// for parallax and normals so the reflection follows the moving crests.
fn swell(p: vec3f) -> f32 {
  var v: vec3f = (uFrame.earthTile[3].xyz + p*uFrame.earthTile[3].w)*(2.*PI);
  let a: f32 = dot(v,vec3f(5.,-3.,4.)) + uFrame.time*1.09;
  let b: f32 = dot(v,vec3f(3.,7.,-6.)) + uFrame.time*1.53;
  var c: f32 = dot(v,vec3f(18.,2.,-9.)) - uFrame.time*2.2;
  return .000245*sin(a + .47*sin(b)) + .000113*sin(b) + .000051*sin(c + sin(a));
}

fn waterSurface(in_p: vec3f, up: vec3f, rd: vec3f, light: vec3f, t: f32, s: f32, shelf: f32, shadow: f32) -> vec3f {
  var p = in_p;
  // Swell and capillary waves travel at different velocities. Filter the
  // steep components out into a broader reflection as distance grows.
  var normal: vec3f = up;
  var crest = 0.;
  if(t<.63){
    let weight: f32 = 1. - smoothstep(.12,.63,t);
    let shift: vec3f = (rd - up*dot(up,rd))/vec3f(min(-.068,dot(up,rd)));
    let start: vec3f = p;
    for(var j=0; j<3; j++){
      p = start + shift*weight*swell(p);
    }
    let e: vec3f = vec3f(.00037,0.,0.);
    let lift = swell(p);
    crest = weight*smoothstep(.00011,.00036,lift);
    normal += weight*(vec3f(lift) - vec3f(swell(p + e),swell(p + e.yxy),swell(p + e.yyx)))/vec3f(e.x);
  }
  var foam: f32 = 0.;
  for(var i=1; i<7; i++){
    if(t>2.3/uFrame.earthTile[i].w){
      break;
    }
    let tile: vec4f = uFrame.earthTile[i];
    let wind: vec3f = select(vec3f(.56,-.28,.91),vec3f(.84,.44,-.49),i%2==1);
    var v: vec3f = tile.xyz + p*tile.w + wind*(uFrame.time*.0049*sqrt(tile.w));
    let lod: f32 = log2(max(1.,earthPixel*t*tile.w*.64));
    var slope: vec3f = vec3f(0.);
    if(tileWeights.x>0.){
      let parts2 = tileWeights.x*(textureSampleLevel(terrainMap,tiled,v.zy,lod).ba - vec2f(.5));
      slope.z += parts2.x;
      slope.y += parts2.y;
    }
    if(tileWeights.y>0.){
      let parts3 = tileWeights.y*(textureSampleLevel(terrainMap,tiled,v.xz,lod).ba - vec2f(.5));
      slope.x += parts3.x;
      slope.z += parts3.y;
    }
    if(tileWeights.z>0.){
      let parts4 = tileWeights.z*(textureSampleLevel(terrainMap,tiled,v.yx,lod).ba - vec2f(.5));
      slope.y += parts4.x;
      slope.x += parts4.y;
    }
    // Resolve each wave train into the broad specular lobe before
    // the sampling cutoff, including steep, short wind waves.
    let visible = 1.-smoothstep(1.15,2.3,t*tile.w);
    normal += visible*slope*vec3f(.237,.197,.237)*(.51 + .61*smoothstep(1.,3.,f32(i)));
    foam += visible*length(slope)*.3;
  }
  normal = normalize(normal-up*dot(normal-up,up));
  let reflected: vec3f = reflect(rd,normal);
  let vertical: f32 = abs(dot(reflected,up));
  let fresnel: f32 = .031 + .84*pow(1. - sat(-dot(normal,rd)),4.6);
  let day: f32 = earthDay(s);
  let sunset: vec3f = earthSun(s);
  let haze: vec3f = mix(vec3f(.76,.864,.954),sunset,exp(-abs(s)*7.));
  var sky: vec3f = mix(haze,vec3f(.107,.348,.617),1. - exp(-4.5*vertical));
  let alignment: f32 = sat(dot(reflected,light));
  let reflectedRay: vec3f = reflected + up*(vertical - dot(reflected,up));
  let reflectedCloud: f32 = cloudProbe(earthR*up,reflectedRay);
  let deck: vec3f = mix(vec3f(.302,.389,.511),sunset,.33 + .54*pow(alignment,12.));
  sky = mix(sky,deck,.83*reflectedCloud);
  let water: vec3f = mix(vec3f(.006,.107,.161),vec3f(.046,.416,.401),shelf);
  // Ground coordinates wrap every 512 km. Half-integer frequencies
  // keep the noise continuous when flying across that boundary.
  let flow = uFrame.groundX+p+vec3f(.0021,0.,-.0014)*uFrame.time;
  let wakes = noise(flow*47.);
  let breaking = smoothstep(.36,.66,foam+.17*crest+.095*shelf+.11*(wakes-.5));
  let shallows = shelf*(.45+.55*noise(flow*3.5));
  let scatter = vec3f(.024,.122,.119)*(crest+.66*shallows)*(.35+.65*alignment);
  var c = mix(water+scatter,sky,fresnel);
  if(breaking>0.){
    let froth = noise(flow*290.+vec3f(2.3*wakes));
    let lacing = smoothstep(.18,.76,froth+.36*breaking);
    let cap = breaking*mix(lacing,.61,smoothstep(.3,1.3,t));
    c = mix(c,vec3f(.73,.861,.89)+sky*.16,cap*.87);
  }
  c *= 1. - shadow*.48;
  let roughness: f32 = smoothstep(.8,17.,t);
  let glint: f32 = pow(alignment,35.)*.21 + pow(alignment,552.)*.78 + pow(alignment,3210.)*(2.68 - 2.27*roughness);
  c += sunset*glint*(1. - shadow*.84)*(1. - .65*reflectedCloud)*smoothstep(-.04,.045,s);
  c *= .62 + .38*shipShadow(rd,light,t);
  let spray: vec3f = vec3f(.058,.122,.154) + vec3f(.36,.6,.72)*foam;
  return c*(.066 + .934*day) + vec3f(.002,.005,.012) + localLamps(rd,normal,t,spray);
}

fn dryness(base: vec3f) -> f32 {
  return smoothstep(.045,.154,base.r - base.b)*smoothstep(.38,.64,base.r);
}

// Coastlines and dune strength belong to the point on the ground. Using
// the colour under the ship here makes a moving ring at the sampling cutoff.
fn earthElevation(up: vec3f, p: vec3f, t: f32, sea: ptr<function,f32>) -> f32 {
  let base: vec3f = textureSampleLevel(map3,globe,sphereUV(earthFrame(normalize(up + p/vec3f(earthR)))),0.).rgb;
  (*sea) = earthWater(base);
  if((*sea)>=1.){
    return 0.;
  }
  sandCover = dryness(base);
  return (1. - (*sea))*max(.015,.56 + (1. - .24*sandCover)*upland(p,t));
}

fn earthGround(in_up: vec3f, in_rd: vec3f, in_light: vec3f, in_y: f32, height: f32, weight: f32, distanceKm: ptr<function,f32>, n: ptr<function,vec3f>, c: ptr<function,vec3f>) -> bool {
  let up = in_up;
  let rd = in_rd;
  let light = in_light;
  var y = in_y;
  var w: vec3f = abs(up);
  let peak: f32 = max(max(w.x,w.y),w.z);
  w = smoothstep(vec3f(peak - .24),vec3f(peak),w);
  tileWeights = w/vec3f((w.x + w.y + w.z));
  earthPixel = 2.*uFrame.fov*f32(vec2i(textureDimensions(terrainMap,0)).x)/uFrame.size.y;
  let stride: vec3f = rd - y*up;
  let centre: vec3f = textureSampleLevel(map3,globe,sphereUV(earthFrame(up)),0.).rgb;
  let ocean: f32 = earthWater(centre);
  waterBelow = ocean;
  var dry: f32 = dryness(centre);
  sandCover = dry;
  var scaleH: f32 = 1. - .24*dry;
  var eye: f32 = weight*.003 + height;
  if(ocean<1.){
    eye += weight*(1. - ocean)*landDatum(scaleH);
  }
  if(((ocean==1. && y>.16) && height<1.)){
    return false;
  }
  var t: f32 = select(.0003,(eye - 2.6)/max(.00001,-y),eye>2.6);
  var previous: f32 = 0.;
  var above: f32 = height + .003;
  var hit: bool = false;
  var plain: f32 = 0.;
  // Only bypass the coast/relief search when the entire local cap is
  // sea. Rationalise the near root so metre-scale heights retain precision.
  if((uFrame.openOcean!=0)){
    let toward: f32 = -(earthR + eye)*y;
    let radialTerm = eye*(2.*earthR + eye);
    let disc: f32 = toward*toward - radialTerm;
    if((toward<=0. || disc<0.)){
      return false;
    }
    t = radialTerm/(toward + sqrt(disc));
    hit = t<=100.;
  }else{
    for(var i=0; i<83; i++){
      if((t>100. || eye + y*t>2.62)){
        break;
      }
      var p: vec3f = stride*t;
      var sea: f32;
      var z: f32 = earthElevation(up,p,t,&sea);
      var diff: f32 = eye + y*t + sphereDrop(dot(p,p),earthR) - weight*z;
      if(diff<=0.){
        // Keep the same coastal blend while refining this first intersection.
        for(var j=0; j<7; j++){
          let m: f32 = .5*(t + previous);
          let point: vec3f = stride*m;
          plain = earthElevation(up,point,m,&sea);
          let dh: f32 = eye + y*m + sphereDrop(dot(point,point),earthR) - weight*plain;
          if(dh>0.){
            previous = m;
            above = dh;
          }else{
            t = m;
            diff = dh;
          }
        }
        t = surfaceHit(previous,t,above,diff);
        hit = true;
        break;
      }
      previous = t;
      above = diff;
      var slope: f32 = select(select(.68,1.14,t<.15),.06,sea>=1.);
      let stepSize: f32 = diff/max(.24,slope - y);
      var growth: f32 = select(.021,.052,uFrame.detail==0);
      if((diff<.03 && abs(y)<.25)){
        growth *= .56;
      }
      t += max(t*growth + .00008,stepSize);
    }
  }
  if(!hit){
    return false;
  }
  var p: vec3f = stride*t;
  (*n) = normalize(up*(earthR + eye) + rd*t);
  groundRange = t*1000.;
  (*distanceKm) = t;
  (*c) = vec3f(0);
  if(t>=60.){
    return true;
  }
  let uv: vec2f = sphereUV(earthFrame((*n)));
  let base: vec3f = textureSampleLevel(map3,globe,uv,0.).rgb;
  var sea: f32 = earthWater(base);
  var s: f32 = dot((*n),light);
  let day: f32 = earthDay(s);
  var shade: f32 = cloudShade((*n),light,s,0.);
  if(s>0.){
    shade = mix(shade,cloudProbe(earthR*(*n),light),.84*smoothstep(0.,.17,s));
  }
  if(sea<1.){
    dry = dryness(base);
    sandCover = dry;
    scaleH = 1. - .24*dry;
    let east: vec3f = normalize(cross(up,select(vec3f(1,0,0),vec3f(0,1,0),abs(up.y)<.92)));
    let north: vec3f = cross(east,up);
    var slope: vec3f = soilSlope(p,east,north,t)*scaleH;
    var normal: vec3f = normalize((*n) + east*slope.x + north*slope.y);
    let ao: f32 = clamp(1. - slope.z*.85,.4,1.);
    let cliff: f32 = smoothstep(.12,.64,length(slope.xy))*(1. - .94*dry);
    let grain: f32 = soilHeight(p,6,t);
    let soil: f32 = soilHeight(p,2,t);
    let scrub: f32 = soilHeight(p,3,t);
    let grit: f32 = soilHeight(p,4,t) + soilHeight(p,5,t) + grain;
    let snow: f32 = smoothstep(.57,.88,base.b + .13*soil + .19*max(0.,plain - .98));
    let sand: f32 = smoothstep(.02,.105,base.r - base.b)*smoothstep(.35,.61,base.r);
    var grass: vec3f = mix(vec3f(.094,.183,.067),vec3f(.382,.419,.19),sat(.53 + soil + scrub));
    grass *= mix(.51,1.12,smoothstep(.21,.55,base.g));
    var albedo: vec3f = mix(grass,base*vec3f(.933,.761,.566)*(.89 + .19*dunes(p)),sand);
    albedo = mix(albedo,vec3f(.359,.33,.292)*(.89 + .7*soil),cliff);
    albedo = mix(albedo,vec3f(.885,.919,.953),snow*(1. - cliff*.7));
    albedo *= clamp(.96 + (.43*soil + .53*scrub + .52*grit)*(1. - .52*sand),.49,1.39);
    // Broken canopy on sheltered slopes, wind-scoured outcrops above
    // it. The same canopy height shades the ground and lights the crowns.
    let lush = (1.-sand)*(1.-snow)*(1.-cliff)*smoothstep(.005,.083,base.g-base.r);
    let near = 1.-smoothstep(.45,2.3,t);
    if(near>0.){
      let field = uFrame.groundX+p;
      let grove = noise(field*7.+vec3f(1.6*scrub));
      let twig = field*119.+vec3f(2.7*grove);
      let crown = noise(twig);
      let cover = lush*smoothstep(.21,.74,grove+.37*(soil+scrub));
      let foliage = mix(vec3f(.037,.093,.031),vec3f(.271,.375,.114),sat(.19+.74*crown+.34*grain));
      let gap = smoothstep(.26,.65,crown+.28*grove);
      let shadeLeaf = sat(.56+1.27*(crown-noise(twig+.68*light)));
      albedo = mix(albedo,foliage*(.46+.69*shadeLeaf+.24*gap),near*cover);
      let band = sin(plain*487.+scrub*6.+grove*3.);
      let exposed = cliff*(1.-snow)*near*(1.-smoothstep(.25,1.2,t));
      albedo *= 1.+exposed*(.12*band+.34*(crown-.5));
    }
    var shadow: f32 = 1.;
    if(((uFrame.detail!=0 && s>0.) && s<.83)){
      let sunward: vec3f = light - up*s;
      var stepKm: f32 = max(.009,t*.006);
      for(var i=0; i<5; i++){
        let horizon: f32 = .56 + scaleH*upland(p + sunward*stepKm,t + stepKm);
        shadow = min(shadow,smoothstep(-.04,.12,s + (plain - horizon)/stepKm));
        stepKm *= 3.6;
      }
    }
    let diffuse: f32 = sat(dot(normal,light));
    let sunlit: f32 = diffuse*shadow*(1. - .61*shade)*shipShadow(rd,light,t);
    let ambient: vec3f = mix(vec3f(.58,.754,1.),vec3f(.987,.878,.862),sand);
    let skyView: f32 = .5 + .5*sat(dot((*n),normal));
    let indirect: vec3f = ambient*(.082 + .338*day)*skyView + vec3f(.31,.232,.156)*(1. - skyView)*day;
    let sheen: f32 = min(.54,mineralGlint(normal,rd,light,.84 - .23*cliff - .31*snow));
    (*c) = albedo*indirect*ao*ao + (albedo*.87 + vec3f(sheen*.28))*earthSun(s)*sunlit*day*mix(ao,1.,.45*sand);
    (*c) += localLamps(rd,normal,t,albedo*ao);
    if(day<1.){
      let city: vec3f = earthCity(uv,0.);
      if(city.r>.001){
        (*c) += cityStreets(p,up,t,city)*(1. - day);
      }
    }
  }
  if(sea>0.){
    let shallow: f32 = smoothstep(.223,.421,base.g);
    (*c) = mix((*c),waterSurface(p,(*n),rd,light,t,s,shallow,shade),sea);
  }
  let haze: f32 = 1. - exp(-t*mix(.091,.045,sea)/(1. + height*.27));
  (*c) = mix((*c),earthHaze(s,dot(rd,light)),haze);
  return true;
}
