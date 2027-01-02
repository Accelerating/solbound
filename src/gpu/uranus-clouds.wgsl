fn polarWeather(in_km: vec3f) -> vec3f {
  var km = in_km;
  let parts1 = rot(.000069*uFrame.time)*km.xz;
  km.x = parts1.x;
  km.z = parts1.y;
  return km;
}

fn polarBanks(km: vec3f) -> f32 {
  var p: vec3f = km*vec3f(.005,.027,.004);
  p.y += .57*sin(p.x*.9 + p.z*.72);
  return .58*noise(p) + .29*noise(p.zxy*2.32 + vec3f(11.)) + .13*noise(p.yzx*5.07);
}

fn polarDensity(km: vec3f, h: f32, spacing: f32, front: f32) -> f32 {
  var shelf: f32 = 1.;
  if(h>0.){
    let pile: f32 = polarBanks(km);
    let roll: f32 = smoothstep(.31,.76,pile);
    let cirrus: f32 = 1. - abs(h - 58. - 22.*roll)/(6. + front*8.);
    let deck: f32 = (16. + 36.*roll - h)*.069;
    shelf = max(min(cirrus,(pile - .44)*4.5),min(1.,deck));
    if(shelf<-.95){
      return 0.;
    }
  }
  var p: vec3f = km*vec3f(.031,.084,.036);
  let parts2 = vec2f(.048,-.022)*h;
  p.x += parts2.x;
  p.z += parts2.y;
  p.y += .093*h + .33*sin(.27*p.z + .12*h);
  let folds: f32 = noise(p)*.56 + noise(p.zxy*2.21 + vec3f(7.))*.3 + noise(p.yzx*4.6)*.14;
  let waves: f32 = .52 + .43*cos(.138*h + .8*folds);
  let layer: f32 = mix(waves,shelf,smoothstep(-13.,13.,h));
  var d: f32 = folds - .737 + .352*layer;
  if((d>-.12 && spacing>0.)){
    d += (.16 - abs(.48 - noise(p*8.32)))*.385/(1. + .25*spacing);
    if((spacing<3. && uFrame.detail>0)){
      d += (noise(p.yzx*22.) - .5)*.087*(1. - smoothstep(.45,3.,spacing));
    }
  }
  return max(d,0.)*smoothstep(-.026,.123,d)*(1. - smoothstep(87.,102.,h));
}

fn uranusOrbit(n: vec3f, rd: vec3f, light: vec3f) -> vec3f {
  let q: vec3f = n*uFrame.uranusAxes;
  let mu: f32 = sat(dot(n,-rd));
  let L: f32 = dot(n,light);
  let dist: f32 = length(uFrame.center[7] + n)*uranusRadius;
  let px: f32 = dist*(2.*uFrame.fov/uFrame.size.y)/sqrt(max(.095,mu));
  let geo: vec3f = polarWeather(q);
  let uv: vec2f = sphereUV(geo);
  let lod: f32 = log2(max(1.,px*f32(vec2i(textureDimensions(map7,0)).x)/(2.*PI*uranusRadius)));
  let albedo: vec3f = textureSampleLevel(map7,globe,uv,lod).rgb;
  // Long, low-contrast zones under a milky blue-green methane haze.
  var jet: vec3f = geo*vec3f(9.,48.,9.);
  let parts3 = rot(.084*sin(geo.y*31.) + .47*smoothstep(.81,1.,geo.y))*jet.xz;
  jet.x = parts3.x;
  jet.z = parts3.y;
  let roll: f32 = jetNoise(jet,px/989.);
  let wake: f32 = jetNoise(jet.yzx*3.29 + vec3f(roll*2.48),px/290.);
  let lat: f32 = q.y + .013*roll + .006*wake;
  let belts: f32 = jetNoise(vec3f(lat*18.,6.,1.1),px/1330.);
  let lines: f32 = jetNoise(vec3f(lat*121.,12.,7.),px/306.);
  var c: vec3f = mix(vec3f(.298,.623,.728),vec3f(.511,.797,.81),smoothstep(-.85,.65,lat));
  c += .49*(albedo - vec3f(.65,.845,.89));
  c += vec3f(.176,.141,.098)*(belts + lines*.57 + .43*roll + .19*wake);
  c += vec3f(.057,.058,.032)*dustRing(lat,.0,.134);
  c -= vec3f(.066,.066,.029)*dustRing(abs(lat),.43,.093);
  // Broad summer hood, a darker annular lane and a pearl centre.
  let edge: f32 = smoothstep(.787,.875,lat);
  let cap: f32 = smoothstep(.885,.962,lat);
  let lane: f32 = dustRing(lat,.879,.026);
  c = mix(c,vec3f(.742,.866,.84),.63*edge);
  c -= vec3f(.214,.164,.125)*lane;
  c = mix(c,vec3f(.873,.926,.875),cap*.86);
  c += vec3f(.072,.063,.056)*(dustRing(lat,.918,.009) + .51*dustRing(lat,.999,.004));
  c += vec3f(edge*(.17*roll + .13*wake + .088*lines));
  c += vec3f(.061,.049,.031)*dustRing(lat,.853,.006);
  // Detached ice wisps with parallax over the collar. The same footprint
  // filters their streamers and the underlying clouds at orbital range.
  let upper: vec3f = normalize(n - rd*(sqrt(mu*mu + .00528) - mu))*uFrame.uranusAxes;
  var km: vec3f = polarWeather(upper*uranusRadius);
  var veil: vec3f = km*vec3f(.00057,.00491,.00072);
  veil.y += .77*roll + .28*sin(veil.z*1.37 + veil.x*.73);
  let eddy: f32 = jetNoise(veil,px/390.);
  let thread: f32 = jetNoise(veil*3.76 + vec3f(eddy*2.35),px/176.);
  let band: f32 = upper.y + .009*eddy + .004*thread;
  let plume: f32 = dustRing(band,.768,.032)*smoothstep(-.18,.26,roll + .37*belts);
  var fronts: f32 = dustRing(band,.899,.024) + .62*dustRing(band,.813,.012);
  fronts += .52*dustRing(band,-.579,.019) + .39*dustRing(band,.326,.012);
  var cover: f32 = (.141 + .69*fronts + plume)*smoothstep(-.038,.36,eddy + .5*thread + .12*roll);
  // Sparse, long ice clouds at the edge of the polar hood. Resolve them
  // at the same rate as the haze so they never float above a blurry disk.
  let belt: f32 = dustRing(band,.828,.014) + .83*dustRing(band,.725,.009) + .66*dustRing(band,-.375,.015);
  let clumps: f32 = jetNoise(geo*vec3f(5.,20.,5.) + vec3f(4.1),px/1030.);
  let streak: f32 = smoothstep(-.075,.184,eddy + .59*thread + .28*roll);
  cover += 1.16*belt*streak*smoothstep(-.01,.226,clumps)*(1. - smoothstep(89.,322.,px));
  if(px<113.){
    let fray: vec3f = veil*vec3f(5.6,7.8,5.6) + vec3f(eddy,thread,wake)*2.36;
    let filaments: f32 = jetNoise(fray,px/98.);
    let drift: f32 = jetNoise(fray.zxy*.49 + vec3f(filaments*1.22),px/213.);
    let fine: f32 = (1. - smoothstep(46.,113.,px))*(.48*drift + .74*filaments + .36*thread);
    cover *= 1. + 1.26*fine;
    c += vec3f(fine*(.099 + .058*edge));
  }
  if(px<55.){
    // Match the large clouds traced inside the upper atmosphere. Shading
    // across each ridge follows sunlight, independent of the camera.
    let closeView: f32 = 1. - smoothstep(4.,55.,px);
    let bank: f32 = (polarBanks(km) - .5)*(1. - smoothstep(5.,24.,px));
    let flow: vec3f = km*vec3f(.006,.014,.0053) + 1.48*vec3f(roll,wake,eddy);
    let fold: f32 = jetNoise(flow,px/78.);
    let top: vec3f = flow*4.73 + vec3f(fold*2.4);
    let ridge: f32 = jetNoise(top,px/15.);
    let shadow: f32 = jetNoise(top + (light*uFrame.uranusAxes)*.57,px/15.);
    let curl: f32 = jetNoise(top*5.16 + vec3f(ridge*2.63),px/3.8);
    let peak: f32 = fold + .55*ridge + .69*bank;
    cover += closeView*(.55*smoothstep(.066,.49,peak) + .19*curl);
    let sunward: f32 = ridge - shadow;
    c *= 1. + closeView*(.33*peak + .31*ridge + .65*sunward + .28*curl);
    c -= vec3f(.164,.111,.063)*closeView*smoothstep(-.1,.32,shadow - ridge - .24*peak);
  }
  // Isolated methane-ice plumes break up the clear polar collar.
  let collar = dustRing(band,.852,.024)+.48*dustRing(band,-.38,.027);
  c = jetCirrus(c*vec3f(.81,.938,.972),upper,light*uFrame.uranusAxes,px,uranusRadius,2.55,wake+.6*roll,.08+.49*collar+.14*fronts,vec3f(.833,.989,1.));
  cover *= 1.+.51*thread*(1.-smoothstep(31.,128.,px));
  c = mix(c,vec3f(.961,1.001,.984),1. - exp(-1.62*max(0.,cover)));
  let dusk: f32 = smoothstep(-.151,.206,L);
  let day: f32 = pow(.5*(L + sqrt(L*L + .0064)),.54)*smoothstep(-.226,.081,L)*uranusTransmission(q,light*uFrame.uranusAxes);
  c *= mix(vec3f(.025,.037,.052),vec3f(.091,.157,.189),dusk) + day*vec3f(.881,.851,.83);
  let glow: f32 = smoothstep(-.19,.56,L);
  c = mix(c,vec3f(.512,.849,.921)*(.025 + .834*glow),exp(-mu*5.47)*.84);
  c += vec3f(.394,.775,.883)*exp(-mu*16.)*(.023 + .432*glow);
  let polarMist: f32 = smoothstep(.62,.94,abs(q.y))*exp(-mu*3.8);
  c += vec3f(.34,.71,.72)*polarMist*glow*(.28 + .67*pow(sat(dot(rd,light)),6.));
  return c;
}
