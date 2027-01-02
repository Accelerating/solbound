// The third axis is the centre of the Great Red Spot. Convert back to
// planetographic coordinates only when sampling the cylindrical base map.
// Each octave fades out as its wavelength falls below a few pixels.
// Folded strands in the vortex and the adjacent zonal jets share this filter.
fn jetNoise(in_p: vec3f, in_width: f32) -> f32 {
  var p = in_p;
  var width = in_width;
  var value: f32 = 0.;
  var gain: f32 = .54;
  for(var i=0; i<4; i++){
    if(width>=.55){
      break;
    }
    value += gain*(noise(p) - .5)*(1. - smoothstep(.12,.55,width));
    width *= 2.06;
    p = p.yzx*2.06 + vec3f(17.2);
    gain *= .5;
  }
  return value;
}

fn jetThreads(in_p: vec3f, width: f32) -> f32 {
  var p = in_p;
  let sweep: f32 = jetNoise(p,width);
  let fold: f32 = jetNoise(p.yzx*.86 + vec3f(32.),width);
  p += vec3f(fold,-sweep,sweep)*2.18;
  let stream: f32 = jetNoise(p*2.65,width*3.5);
  let lace: f32 = jetNoise(p*7.4 + vec3f(stream*3.4),width*15.);
  return sweep*.52 + stream*.91 + lace*.75;
}

fn jupiterJets(in_c: vec3f, geo: vec3f, q: vec3f, footprint: f32) -> vec3f {
  var c = in_c;
  let xy: vec2f = spotPosition(q);
  let r: f32 = select(10.,length(xy),q.z>0.);
  let close: f32 = 1. - smoothstep(25.,206.,footprint);
  var width: f32 = footprint/1480.;
  var jet: f32 = 0.;
  if(close>0.){
    var p: vec3f = geo*vec3f(30.,83.,30.);
    let parts1 = rot(.043*sin(p.y*.77 + .35) + .0005*uFrame.time)*p.xz;
    p.x = parts1.x;
    p.z = parts1.y;
    jet = jetThreads(p,width);
  }
  if(r<2.2){
    // Preserve the colour and brightness variations in the underlying map.
    // The warm pigment diffuses into the surrounding cream and blue clouds.
    // Let nearby eddies break up the elliptical outline and pull streaks
    // of the neighbouring bands through the outer part of the storm.
    let shear: vec2f = vec2f(jetNoise(vec3f(xy*2.2,14.),width),jetNoise(vec3f(xy*2.9,3.5),width));
    let displaced: vec2f = xy + .16*shear;
    let band: f32 = 1. - smoothstep(.48,1.28,length(displaced));
    let light: f32 = dot(c,vec3f(.33,.53,.14));
    let rust: vec3f = vec3f(.76,.358,.235)*(.53 + .65*light);
    c = mix(c,rust,band*.72);
    if(close>0.){
      let v: vec2f = rot(-3.56/(.81 + dot(displaced,displaced)) - .009*uFrame.time)*displaced;
      var p: vec3f = vec3f(v*vec2f(4.1,5.1),5.7 + shear.y);
      let swirl: f32 = jetThreads(p,width*(1. + .39*smoothstep(.35,1.,r)));
      jet = mix(jet,swirl,1. - smoothstep(.5,1.68,length(displaced)));
      // A pale, shredded collar surrounds the rust-coloured centre.
      let rim = length(displaced)+.12*swirl;
      let collar = exp(-pow(abs(rim-1.03)*8.,2.));
      c += vec3f(.16,.163,.134)*collar*close*(.69+.98*swirl);
      c *= 1.-.18*close*exp(-rim*rim*5.);
    }
  }
  c += (c*.41 + vec3f(.145,.18,.202))*jet*close;
  return c;
}

// The orbital relief and the volume use the same columns. Coordinates are
// kilometres on the sphere in the rotating storm frame, not screen UVs.
fn jovianWeather(km: vec3f) -> vec2f {
  return km.xy + vec2f(.13,.7)*(km.z - 69911.) + vec2f(.86,-.38)*uFrame.time;
}

fn cloudBanks(p: vec2f) -> f32 {
  var q: vec3f = vec3f(p*vec2f(.011,.016),7.2);
  q.y += .52*sin(q.x*1.6 + q.y*.43);
  return .56*noise(q) + .29*noise(q.yzx*2.17 + vec3f(17.)) + .15*noise(q.zxy*4.74 - vec3f(3.));
}

fn jupiterOrbit(n: vec3f, rd: vec3f, light: vec3f) -> vec3f {
  let mu: f32 = sat(-dot(n,rd));
  let L: f32 = dot(n,light);
  let dist: f32 = length(uFrame.center[5] + n)*69911.;
  let px: f32 = 2.*uFrame.fov*dist/uFrame.size.y;
  var q: vec3f = n*uFrame.jupiterAxes;
  var geo: vec3f = q;
  let parts2 = rot(-spotCenter.y)*geo.yz;
  geo.y = parts2.x;
  geo.z = parts2.y;
  // Displace the broad colour map with the finer currents. This
  // breaks up compression blocks without sharpening their outlines.
  let footprint = px/sqrt(max(.09,mu));
  let flowUV = vec2f(4.*sphereUV(geo).x,geo.y*1.72);
  let drift = textureSampleLevel(jetMap,tiled,flowUV,log2(max(.001,footprint/66.))).xw;
  let warp = (drift-vec2f(.5))*(1.-smoothstep(82.,263.,footprint))*(1.-smoothstep(.74,.92,abs(geo.y)));
  let uv = sphereUV(geo)+vec2f(spotCenter.x/(2.*PI),0.)+warp*vec2f(.0024,.0032);
  let w: f32 = f32(vec2i(textureDimensions(map5,0)).x);
  let lod: f32 = max(0.,log2(max(.001,px*w/(439264.*max(.18,mu)))));
  let map: vec3f = textureSampleLevel(map5,globe,uv,lod).rgb;
  let soft: vec3f = textureSampleLevel(map5,globe,uv,lod + 2.65).rgb;
  // Retain the blue-grey shadows of the white zones while deepening the
  // rust-coloured belts. Match the contrast across the preview and HD mips.
  var c: vec3f = map + (map - soft)*.43;
  c = (c - vec3f(.68))*1.24 + vec3f(.55);
  let rust: f32 = smoothstep(.028,.235,map.r - map.b);
  c *= mix(vec3f(.94,.99,1.),vec3f(1.03,.90,.77),rust);
  c = clamp(c,vec3f(.105),vec3f(1.));
  c = jupiterJets(c,geo,q,footprint);
  var beam = light*uFrame.jupiterAxes;
  let localSun = rot(-spotCenter.y)*beam.yz;
  beam = vec3f(beam.x,localSun);
  c = jetCirrus(c,geo,beam,footprint,69911.,1.72,rust,.57+.35*rust,vec3f(1.,.94,.83));
  if((footprint<56. || dist<4600.)){
    // A second deck 30 km higher. Project along the actual line of sight,
    // including on grazing passes where the parallax is strongest.
    let diff: f32 = sqrt(mu*mu + .00086) - mu;
    let upper: vec3f = normalize(n - rd*diff)*uFrame.jupiterAxes;
    let anchor: f32 = 1. - smoothstep(900.,4600.,dist);
    if(anchor>0.){
      let column: f32 = cloudBanks(jovianWeather(upper*69911.));
      c = mix(c,c*(.49 + .98*column) + vec3f(.2*smoothstep(.56,.83,column)),anchor);
    }
    let wind: vec3f = vec3f(.025,.003,-.008)*uFrame.time;
    let cell: vec3f = upper*91. + wind*.11;
    let flow: vec2f = vec2f(jetNoise(cell,footprint/760.),jetNoise(cell.yzx + vec3f(31.8),footprint/760.));
    let cloud: vec3f = cell*5.2 + vec3f(flow*2.6,0.) + wind*.27;
    let eddy: f32 = .5 + jetNoise(cloud,footprint/227.);
    let ridge: vec3f = cloud*3.6 + vec3f(eddy*3.1);
    let billow: f32 = .5 + jetNoise(ridge,footprint/112.);
    var cover: f32 = (eddy - .5)*.39 + (billow - .5)*.49;
    var relief: f32 = (billow - .5 - jetNoise(ridge + vec3f(-.41,.26,.2),footprint/112.))*.44;
    let close: f32 = 1. - smoothstep(1.,12.,footprint);
    if(close>0.){
      let crest: vec3f = ridge*5.3 + vec3f(billow*4.) + wind;
      let mist: f32 = fbm(crest);
      let fine: f32 = fbm(crest*5.1 + vec3f(mist*3.7));
      cover += close*((mist - .5)*.59 + (fine - .5)*.45);
      relief += close*(mist - fbm(crest + vec3f(-.51,.34,.17)))*.61;
      c = mix(c,vec3f(.91,.73,.55),close*.19);
    }
    let blend: f32 = 1. - smoothstep(3.,56.,footprint);
    c *= 1. + blend*(cover + relief)*.69;
    c += blend*vec3f(.23,.245,.26)*smoothstep(.11,.37,cover);
  }
  // Wind up the small weather structures around the Great Red Spot.
  let pos = spotPosition(q);
  let r2 = dot(pos,pos);
  if(q.z>0. && r2<2.89){
    let curl = jetNoise(vec3f(pos*4.8,11.),footprint/1190.);
    let spiral = rot(-3.7/(.85+r2)+.18*curl-.002*uFrame.time)*pos;
    let uvStorm = spiral*vec2f(.31,.26)+vec2f(.36,.63);
    let g = jetSample(uvStorm,.004*(light*uFrame.jupiterAxes).xy,log2(max(.001,footprint/21.)));
    let small = jetSample(spiral*.83+vec2f(.21,.48),.004*beam.xy,log2(max(.001,footprint/7.)));
    let strands = (small.x-.5)*.46+.21*(small.y-.23)+.22*small.w;
    let radial = sqrt(r2)+.18*(g.x-.5)+.072*curl;
    let collar = exp(-abs(radial-.96)*15.);
    let streak = jetNoise(vec3f(radial*36.,spiral*3.8),footprint/170.);
    let ochre = mix(vec3f(.47,.126,.068),vec3f(1.,.662,.347),sat(g.x+.4*streak+.26*curl));
    let storm = mix(c,ochre,.55*(1.-smoothstep(.6,1.04,radial)));
    c = mix(c,storm*(.81+.27*g.x+.26*g.z+.23*streak+strands)+vec3f(.36,.34,.29)*collar,
      (1.-smoothstep(1.14,1.68,radial))*(1.-smoothstep(250.,840.,footprint)));
  }
  let day: f32 = pow(max(.0,L),.52);
  let sunset: f32 = smoothstep(-.115,.14,L);
  let dusk: vec3f = mix(vec3f(.022,.029,.053),vec3f(.23,.139,.092),sunset);
  // High ammonia decks intercept grazing light above the dark belts.
  let crest: f32 = smoothstep(.44,.94,c.g);
  let grazing: f32 = exp(-abs(L)*5.5)*sunset;
  c *= dusk*(.67 + .41*crest) + day*vec3f(.89,.91,.96);
  c += vec3f(.48,.251,.118)*grazing*crest;
  let rim: f32 = exp(-mu*9.);
  c = mix(c,vec3f(.85,.71,.56)*(.035 + .9*smoothstep(-.18,.52,L)),rim*.76);
  c += vec3f(.53,.7,.86)*exp(-mu*23.)*(.026 + .62*smoothstep(-.22,.59,L));
  let backlight: f32 = exp((dot(rd,normalize(uFrame.sun)) - 1.)*88. - mu*12.);
  c += vec3f(.58,.33,.16)*backlight*smoothstep(-.24,.04,L + mu);
  return c;
}
