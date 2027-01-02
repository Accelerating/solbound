// Radii (km) and normal optical depths, shared by the rings and their shadow.
const innerEdges: vec4f = vec4f(74658.,92000.,117580.,122170.);
// C, B, Cassini Division
const outerEdges: vec4f = vec4f(122170.,136775.,140115.,140325.);
// A, gap, F
const innerTau: vec3f = vec3f(.155,1.46,.042);
const outerTau: vec2f = vec2f(.62,.23);
// Integrate narrower ringlets into the background density once a pixel
// spans a few of them. The reflected and transmitted light use the same gaps.
fn ringDepth(r: f32, px: f32) -> f32 {
  let w: f32 = max(.8,px*.63);
  let c: f32 = strip(r,innerEdges.x,innerEdges.y,w);
  let b: f32 = strip(r,innerEdges.y,innerEdges.z,w);
  let a: f32 = strip(r,outerEdges.x,outerEdges.y,w);
  let div: f32 = strip(r,innerEdges.z,innerEdges.w,w);
  var band: f32 = innerTau.x*c + innerTau.y*b + outerTau.x*a + innerTau.z*div;
  band += outerTau.y*strip(r,outerEdges.z,outerEdges.w,w);
  band *= 1. - .98*strip(r,133425.,133750.,w);
  band *= 1. - .84*strip(r,136487.,136525.,w);
  band *= 1. - .76*strip(r,77800.,78270.,w);
  band *= 1. - .71*strip(r,87230.,87540.,w);
  let broad: f32 = noise(vec3f(r*.00064,8.,11.)) - .5;
  let narrow: f32 = noise(vec3f(r*.0031,71.,9.)) - .5;
  let lines: f32 = noise(vec3f(r*.015,16.,1.)) - .5;
  let fine: f32 = noise(vec3f(r*.089,24.,13.)) - .5;
  band *= 1. + broad*.9*(1. - smoothstep(550.,2300.,px)) + narrow*.76*(1. - smoothstep(72.,580.,px)) + lines*.59*(1. - smoothstep(22.,125.,px)) + fine*.57*(1. - smoothstep(2.,23.,px));
  return max(0.,band);
}

// Project each ring edge onto the Sun as seen from a cloud. The fraction
// of the disc between two edges is their difference, even at equinox.
// Work along the solar azimuth to avoid dividing by the Sun's elevation.
fn ringEdgeLight(radii: vec4f, along: f32, side2: f32, y: f32, light: vec2f, sunAngle: f32, pixelKm: f32) -> vec4f {
  let run: vec4f = sqrt(radii*radii - vec4f(side2)) - vec4f(along);
  let offset: vec4f = run*light.y + vec4f(y*light.x);
  // Compressed orbits make the apparent Sun unusually large. Give the
  // bright core more weight so the Cassini Division can still transmit a
  // soft ribbon of light. Both profiles include the cloud pixel footprint.
  let width2: vec4f = (run*run + vec4f(y*y))*(sunAngle*sunAngle);
  let disc: vec4f = offset*inverseSqrt(width2 + vec4f(pixelKm*pixelKm));
  let core: vec4f = offset*inverseSqrt(.13*width2 + vec4f(pixelKm*pixelKm));
  return mix(smoothstep(vec4f(-1.),vec4f(1.),disc),smoothstep(vec4f(-1.),vec4f(1.),core),.54);
}

fn saturnTransmission(q: vec3f, l: vec3f, footprint: f32) -> f32 {
  let p: vec3f = q*cloudRadius(q);
  let horizontal: f32 = length(l.xz);
  let along: f32 = dot(p.xz,l.xz)/max(.0001,horizontal);
  let side2: f32 = max(0.,dot(p.xz,p.xz) - along*along);
  let sunAngle: f32 = 696340./length(uFrame.sun - uFrame.center[6]*saturnRadius);
  let light: vec2f = vec2f(horizontal,l.y);
  let inner: vec4f = ringEdgeLight(innerEdges,along,side2,p.y,light,sunAngle,.72*footprint);
  let outer: vec4f = ringEdgeLight(outerEdges,along,side2,p.y,light,sunAngle,.72*footprint);
  // Even an opaque ring leaves the uncovered part of the disc at full brightness.
  let incidence: f32 = sqrt(l.y*l.y + .25*sunAngle*sunAngle);
  // The sparse C and A rings have unresolved openings between ringlets.
  let blocked: vec3f = abs(inner.yzw - inner.xyz)*(vec3f(1.) - exp(-innerTau/vec3f(incidence)))*vec3f(.76,1.,1.);
  let thin: vec2f = abs(outer.yw - outer.xz)*(vec2f(1.) - exp(-outerTau/vec2f(incidence)))*vec2f(.91,1.);
  // As the Sun straddles the ring plane the two penumbrae overlap.
  // Fade their contrast across the bright core to avoid a subpixel seam.
  let contrast: f32 = smoothstep(0.,.5*sunAngle,abs(l.y));
  return sat(1. - contrast*(blocked.x + blocked.y + blocked.z + thin.x + thin.y));
}

fn saturnRings(in_base: vec3f, rd: vec3f, closest: f32) -> vec3f {
  var base = in_base;
  let ray: vec3f = rd*uFrame.saturnAxes;
  let v: f32 = abs(ray.y);
  let height: f32 = abs(uFrame.ringEye.y);
  if((height<4. && v<.19)){
    // Beyond the last resolved fragments a layer of fine grains still
    // intercepts shallow rays, even with the cockpit exactly in the plane.
    let tau: f32 = ringDepth(length(uFrame.ringEye.xz),25.);
    let horizon: f32 = exp(-abs(ray.y + uFrame.ringEye.y/40.)*51.);
    let side: f32 = smoothstep(-.81,.86,uFrame.ringEye.y);
    let tint: vec3f = mix(vec3f(.121,.113,.115),vec3f(.62,.55,.432),side);
    base = mix(base,tint,horizon*(1. - smoothstep(1.3,4.,height))*(1. - exp(-tau*1.67)));
  }
  if(v<.0000001){
    return base;
  }
  let k: f32 = -uFrame.ringEye.y/ray.y;
  if((k<=0. || k>=closest)){
    return base;
  }
  let point: vec2f = uFrame.ringEye.xz + ray.xz*k;
  let r: f32 = length(point);
  let px: f32 = 2.*uFrame.fov*k/uFrame.size.y;
  if((r<73600. - px || r>141400. + px)){
    return base;
  }
  let width: f32 = px*length(vec2f(1.,dot(point/vec2f(max(1.,r)),ray.xz)/ray.y));
  let depth: f32 = ringDepth(r,min(width,6400.));
  if(depth<=.0001){
    return base;
  }
  let p: vec3f = vec3f(point.x,0.,point.y)/vec3f(saturnRadius);
  let light: vec3f = normalize((uFrame.sun - uFrame.center[6]*saturnRadius)*uFrame.saturnAxes);
  let stretched: vec3f = normalize(light*vec3f(1.,uFrame.saturnSize.x/uFrame.saturnSize.y,1.));
  let across: f32 = length(cross(p,stretched))*saturnRadius/uFrame.saturnSize.x;
  let behind: f32 = max(0.,-dot(p,stretched))*saturnRadius/uFrame.saturnSize.x;
  let blur: f32 = max(.0002,behind*696340./length(uFrame.sun - uFrame.center[6]*saturnRadius));
  let direct: f32 = select(1.,smoothstep(1. - blur,1. + blur,across),behind>0.);
  // A dense B ring is bright in reflection and dark in transmission.
  let phase: f32 = sat(.5 + .5*dot(ray,light));
  let scatter: f32 = .93 - .46*phase + .64*pow(phase,11.);
  // The sunlit side swaps at equinox. Average over the finite solar
  // disc instead of switching the whole ring system in one frame.
  let angular: f32 = 696340./length(uFrame.sun - uFrame.center[6]*saturnRadius);
  let sameSide: f32 = smoothstep(-angular,angular,light.y*clamp(uFrame.ringEye.y/1.3,-1.,1.));
  var illumination: f32 = mix(.17 + .58*exp(-depth*1.8),1.,sameSide);
  illumination *= .35 + .65*smoothstep(0.,.17,abs(light.y));
  let color: f32 = smoothstep(.06,1.4,depth);
  var ice: vec3f = mix(vec3f(.625,.562,.53),vec3f(1.,.943,.84),color);
  let grain: f32 = noise(vec3f(point*.069,6.)) - .5;
  let gravel: f32 = noise(vec3f(point*.77,1.)) - .5;
  let frost: f32 = noise(vec3f(point*8.31,15.)) - .5;
  var speck: f32 = grain*.45*(1. - smoothstep(2.,24.,px)) + gravel*.62*(1. - smoothstep(.2,2.,px)) + frost*.83*(1. - smoothstep(.02,.2,px));
  if(k<440.){
    let grains: f32 = textureSampleLevel(randMap,tiled,point*.184,0.).r - .5;
    speck = mix(speck*.54 + .48*grains,speck,smoothstep(16.,440.,k));
  }
  // Resolve narrow radial density waves inside the larger bands.
  let fineBand = (noise(vec3f(r*.012,3.,29.))-.5)*(1.-smoothstep(11.,56.,width));
  let broadBand = (noise(vec3f(r*.0027,17.,4.))-.5)*(1.-smoothstep(60.,235.,width));
  let lightness = .77+.18*color+.19*(noise(vec3f(r*.00047,8.,0.))-.5)
    +.21*fineBand+.16*broadBand;
  var shade: vec3f = mix(vec3f(.052,.058,.082),vec3f(.082,.072,.06),color);
  // Light reflected from the sunlit hemisphere onto the inner rings.
  let planetshine: f32 = diffusePhase(-normalize(p),light)/dot(p,p);
  let forward: f32 = pow(phase,24.)*exp(-depth*1.6);
  shade += vec3f(.19,.134,.076)*planetshine;
  ice = ice*(shade + vec3f(direct*(illumination*scatter*(lightness + speck) + forward*.74)));
  var alpha: f32 = 1. - exp(-depth/(.087 + v));
  // Break up the unresolved sheet on the transition to individual bodies.
  // Use ray distance so the horizon stays visible during the crossing.
  alpha *= smoothstep(3.,28.,k)*smoothstep(.25,1.9,height)*min(1.,1. + speck*.82);
  ringRange = k*1000.;
  return mix(base,ice,alpha);
}

// The same advected columns feed the orbital relief and the close-up volume.
