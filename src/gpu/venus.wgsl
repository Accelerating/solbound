// Venus. Flight altitude is always relative to solid ground. From space the
// visible sphere is the opaque cloud deck, about 66 km above that reference.
const venusRadius: f32 = 6052.;
const venusShell: f32 = venusRadius + 66.;
fn venusHalo(limb: f32, light: f32) -> vec3f {
  let day: f32 = smoothstep(-.18,.43,light);
  let tint: vec3f = mix(vec3f(1.,.43,.15),vec3f(1.,.93,.79),day);
  return tint*(.014 + .98*smoothstep(-.32,.14,light))*(1.32*exp(-limb*510.) + .35*exp(-limb*118.) + .047*exp(-limb*32.));
}

fn venusOrbit(n: vec3f, rd: vec3f, light: vec3f) -> vec3f {
  let mu: f32 = sat(dot(-rd,n));
  let sunUp: f32 = dot(n,light);
  let rangeKm: f32 = max(0.,dot(uFrame.center[2],rd)*venusRadius - mu*venusShell);
  let footprint: f32 = 2.*uFrame.fov*rangeKm/uFrame.size.y;
  // Differential zonal winds stretch the temperate clouds. Low latitudes
  // retain their irregular convective cells. Sample the veil on a higher shell.
  var q: vec3f = n*uFrame.venusAxes;
  let parts1 = rot(-.047)*q.xy;
  q.x = parts1.x;
  q.y = parts1.y;
  let lat: f32 = abs(q.y);
  let wind: f32 = uFrame.time*.000017;
  let shear: f32 = 1.35*sqrt(lat*lat + .007) + .09*sin(q.y*7.1 + 1.6);
  let parts2 = rot(.61 + wind + shear)*q.xz;
  q.x = parts2.x;
  q.z = parts2.y;
  let swirls: f32 = fbm(q*5.9 + vec3f(5.3,7.,wind*18.));
  var stream: vec3f = q;
  let parts3 = rot((swirls - .5)*.33)*stream.xz;
  stream.x = parts3.x;
  stream.z = parts3.y;
  stream.y += (swirls - .5)*.089;
  let uv: vec2f = sphereUV(normalize(stream));
  let lod: f32 = max(0.,log2(max(.001,footprint)*f32(vec2i(textureDimensions(map2,0)).x)/(38500.*sqrt(max(.09,mu)))));
  let cloud: vec3f = textureSampleLevel(map2,globe,uv,lod).rgb;
  let height: f32 = (cloud.g - .74)*2.26;
  let stretch: f32 = 1. + 3.4*smoothstep(.08,.65,lat);
  // Advect the long streaks in the wind frame. Both hemispheres bend
  // towards the equator while the high veil drifts at a different speed.
  var jet: vec3f = stream;
  jet.y += .061*sin(3.7*q.z + q.x*2. + q.y*4.) + .023*noise(q*14.);
  let parts4 = rot(1.6*shear)*jet.xz;
  jet.x = parts4.x;
  jet.z = parts4.y;
  let lane: f32 = fbm(jet*vec3f(4.2,20.,4.2) + vec3f(.41*swirls));
  let p: vec3f = jet*vec3f(12.,22.*stretch,12.);
  let rolls: f32 = fbm(p + vec3f(.57*noise(p*1.8)) + vec3f(lane*1.37));
  let t: f32 = sqrt(mu*mu + .0026) - mu;
  var upper: vec3f = normalize(n - t*rd)*uFrame.venusAxes;
  let parts5 = rot(1.7*wind)*upper.xz;
  upper.x = parts5.x;
  upper.z = parts5.y;
  let v: vec3f = upper*vec3f(69.,82.*stretch,69.) + vec3f(swirls,rolls,swirls)*2.6;
  let silk: f32 = fbm(v);
  var tufts: f32 = 0.;
  if(footprint<10.){
    let a: vec3f = upper*460. + vec3f(silk,swirls,rolls)*4.;
    let cells: f32 = fbm(a);
    let crest: f32 = fbm(a + (light*uFrame.venusAxes)*.41);
    tufts = ((cells - .49)*.27 + (cells - crest)*.42)*(1. - smoothstep(1.,10.,footprint));
    if((footprint<3. && uFrame.detail!=0)){
      tufts += (fbm(a*6. + vec3f(cells)) - .49)*.19*(1. - smoothstep(.6,3.,footprint));
    }
  }
  let vapor: f32 = clamp(.53 + height + .24*(swirls - .5) + .66*(lane - .5) + .415*(rolls - .5) + .24*(silk - .5) + tufts,.025,1.);
  let ramp: f32 = smoothstep(-.27,.15,sunUp);
  let power: f32 = pow(.5*(sunUp + .13 + sqrt((sunUp + .13)*(sunUp + .13) + .016)),.49);
  let cream: vec3f = mix(vec3f(.697,.516,.312),vec3f(1.145,1.112,1.03),vapor);
  let sunset: vec3f = mix(vec3f(1.,.64,.39),vec3f(1.,.986,.938),smoothstep(-.09,.37,sunUp));
  let day: vec3f = cream*sunset*(.18 + .83*power);
  let night: vec3f = vec3f(.043,.036,.047)*(.14 + vapor);
  var c: vec3f = mix(night,day,ramp);
  c += vec3f(1.,.77,.51)*ramp*pow(sat(dot(rd,light)),12.)*(.31 + .48*vapor)*exp(-mu*3.);
  let limb: f32 = exp(-mu*6.);
  c = mix(c,sunset*(.029 + 1.13*ramp),limb*.81);
  c += vec3f(1.,.69,.44)*exp(-mu*25.)*(.035 + .71*smoothstep(-.27,.03,sunUp));
  return c;
}
