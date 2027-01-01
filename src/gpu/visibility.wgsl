var<private> geometry: vec4f;
fn main() {
  let rd: vec3f = ray();
  let sunlight: vec3f = normalize(uFrame.sun);
  var col: vec3f = textureLoad(map0,vec2i(fragCoord.xy),0).rgb*(uFrame.photometry.y/.58);
  var closest: f32 = 1.e12;
  var hit: i32 = -1;
  var normal: vec3f = vec3f(0);
  let satelliteTerrain = localMoon();
  for(var i=0; i<worldCount; i++){
    if((satelliteTerrain && i==uFrame.nearID)){
      continue;
    }
    var v: vec3f = uFrame.center[i];
    if(i==2){
      v *= venusRadius/venusShell;
    }
    var dir: vec3f = rd;
    var unit: f32 = select(radii[i],venusShell,i==2);
    if(i==0){
      unit = length(uFrame.sun)/max(1.,length(v));
    }
    if(i==6){
      let ratio: f32 = uFrame.saturnSize.x/uFrame.saturnSize.y;
      v = polarStretch(v,ratio)*(saturnRadius/uFrame.saturnSize.x);
      dir = polarStretch(rd,ratio);
      unit = uFrame.saturnSize.x/length(dir);
      dir = normalize(dir);
    }
    let t: f32 = dot(dir,v);
    if(t<0.){
      continue;
    }
    let delta: vec3f = dir*t - v;
    let d2: f32 = dot(delta,delta);
    if(d2>2.1){
      continue;
    }
    let h: f32 = sqrt(max(0.,1. - d2));
    let depth: f32 = (t - h)*unit;
    if(depth>=closest){
      continue;
    }
    if(d2<=1.){
      hit = i;
      closest = depth;
      normal = delta - dir*h;
      if(i==6){
        normal = polarStretch(normal,uFrame.saturnSize.y/uFrame.saturnSize.x);
      }
      normal = normalize(normal);
    }else{
      if(((i!=0 && i!=3) && i!=4)){
        let l: vec3f = normalize(uFrame.sun - uFrame.center[i]*radii[i]);
        col += atmosphere(i,sqrt(d2) - 1.,normalize(delta),l,rd)*smoothstep(0.,.22,t);
      }
    }
  }
  let spaceCol = col;
  let sunRadius: f32 = 1./length(uFrame.center[0]);
  // Below a few pixels, integrate a smooth limb instead of undersampling
  // the solar atlas and individual prominences.
  let resolved: f32 = smoothstep(.006,.018,sunRadius);
  if(hit==0){
    if((resolved>0. && uFrame.skySun<1.)){
      col = photosphere(normal,rd,sat(dot(-rd,normal)));
    }
  }
  if(((hit<=0 && resolved>0.) && uFrame.skySun<1.)){
    col = solarAtmosphere(col,rd,closest/solarRadius,hit==0);
  }
  let exposure: f32 = uFrame.photometry.z;
  let nearSun: f32 = length(rd - uFrame.crescent.xyz);

  if((hit<=0 && ((resolved<1. || uFrame.skySun>0.)))){
    let d: f32 = length(rd - sunlight);
    let pixel: f32 = uFrame.fov/uFrame.size.y;
    // Keep a subpixel star visible as the sample grid moves across it.
    let apparent: f32 = max(sunRadius,pixel);
    let disc: f32 = 1. - smoothstep(apparent - pixel,apparent + pixel,d);

    let unresolved: f32 = 1. - smoothstep(pixel,3.*pixel,sunRadius);
    let r: f32 = d/apparent;
    let mu: f32 = sqrt(max(0.,1. - r*r));
    let surface: vec3f = mix(vec3f(.94,.32,.055),vec3f(1.38,.89,.32),mu);
    let corona: f32 = exp(-3.6*max(0.,r - 1.));
    var compact: vec3f = mix(spaceCol,surface,disc) + vec3f(.32,.14,.038)*corona*exposure;
    // A distant point source spreads over adjacent samples in the optics.
    compact += vec3f(1.,.88,.64)*unresolved*exposure*exp(-.38*r*r);
    col = mix(compact,col,resolved);
    col = mix(col,spaceCol,uFrame.skySun);
  }
  if((uFrame.nearID!=0 && exposure>0.)){
    // The last light is concentrated on the visible side of the disc.
    // The lens veil follows that point even when the planet is not nearest.
    let gap: f32 = uFrame.crescent.w;
    let sunset: f32 = 1. - smoothstep(.14,.52,abs(gap));
    let bloom: f32 = exp(-nearSun/(.053 + .82*sunRadius))*sqrt(exposure);
    let streak: f32 = exp(-abs(dot(rd - uFrame.crescent.xyz,uFrame.view[1]))*310. - nearSun*4.);
    let tint: vec3f = mix(vec3f(1.,.39,.13),vec3f(1.,.84,.61),exposure);
    col += tint*sunset*((select(1.42,1.04,(uFrame.hdrScene!=0)))*bloom + .29*streak*exposure)*(select(1.,.19,hit==0))*(select(1.,1. - uFrame.skySun,hit<=0));
  }
  if((hit<=0 && uFrame.skySun<1.)){
    let filterStrength: f32 = smoothstep(.04,.39,sunRadius);
    let strength: f32 = select(1. - .73*filterStrength,mix(.56,.055,filterStrength),hit==0);
    col += glare(rd,uFrame.crescent.xyz,sunRadius)*exposure*mix(.23,strength,resolved)*(1. - uFrame.skySun);
  }
  // A narrow glint in the optics follows the last exposed crescent across
  // the limb. Its energy reaches zero at both totality and full sunlight.
  if((((uFrame.nearID!=0 && exposure>0.) && exposure<1.) && uFrame.alt>120.)){
    let contact: f32 = smoothstep(0.,.022,exposure)*(1. - smoothstep(.04,.32,exposure));
    let ray: f32 = abs(dot(rd - uFrame.crescent.xyz,uFrame.view[1]));
    let flare: f32 = exp(-nearSun*33.) + .28*exp(-ray*410. - nearSun*5.);
    col += vec3f(1.,.658,.338)*flare*contact*smoothstep(120.,480.,uFrame.alt);
  }
  geometry = vec4f(normal*f32(hit + 1),closest);
  pixel = vec4f(col,1.);
}
