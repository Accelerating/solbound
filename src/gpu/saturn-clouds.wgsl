fn saturnWeather(km: vec3f) -> vec2f {
  let local: vec2f = vec2f(dot(km.xz,vec2f(.523,-.852)),km.y);
  return local*vec2f(.84,1.22) + vec2f(1.54,-.19)*uFrame.time;
}

fn polarVortex(c: vec3f, q: vec3f, footprint: f32) -> vec3f {
  let p: vec2f = q.xz;
  let theta: f32 = atan2(p.y,p.x) + .0011*uFrame.time;
  let r: f32 = length(p);
  var edge: f32 = cos(wrap1(theta + PI/6.,PI/3.) - PI/6.)*r;
  let width: f32 = footprint/820.;
  let spiral: vec2f = rot(.52/(r + .063) - uFrame.time*.003)*p;
  let eddy: f32 = jetNoise(vec3f(spiral*52.,1.2),width);
  edge += eddy*.031;
  let core: f32 = r + .006*eddy;
  let outline: f32 = 1. - smoothstep(.213,.238,edge);
  var region: vec3f = mix(c,vec3f(.39,.497,.475) + vec3f(eddy*.28),outline*.9);
  region += vec3f(.34,.27,.16)*strip(edge,.221,.235,.009);
  region += vec3f(.045,.065,.064)*cos(edge*260. + eddy*5.)*outline;
  region = mix(region,vec3f(.594,.501,.36) + vec3f(eddy*.34),1. - smoothstep(.05,.087,core));
  region = mix(region,vec3f(.064,.106,.133),1. - smoothstep(.019,.035,core));
  return mix(c,region,1. - smoothstep(.265,.34,r));
}

fn saturnOrbit(n: vec3f, rd: vec3f, light: vec3f) -> vec3f {
  let q: vec3f = n*uFrame.saturnAxes;
  let l: vec3f = light*uFrame.saturnAxes;
  let normal: vec3f = saturnNormal(n);
  let mu: f32 = sat(dot(normal,-rd));
  let L: f32 = dot(normal,light);
  let distanceKm: f32 = length(uFrame.center[6]*saturnRadius + n*cloudRadius(q));
  let footprint: f32 = distanceKm*max(.00115,2.*uFrame.fov/uFrame.size.y)/sqrt(max(.08,mu));
  var geo: vec3f = q;
  let parts1 = rot(.62 - .00017*uFrame.time)*geo.xz;
  geo.x = parts1.x;
  geo.z = parts1.y;
  let uv: vec2f = sphereUV(geo);
  let lod: f32 = max(0.,log2(max(.001,footprint*f32(vec2i(textureDimensions(map6,0)).x)/365880.)));
  let base: vec3f = textureSampleLevel(map6,globe,uv,lod).rgb;
  let smoothBase: vec3f = textureSampleLevel(map6,globe,uv,lod + 2.87).rgb;
  var c: vec3f = (base - vec3f(.7))*1.16 + vec3f(.67) + (base - smoothBase)*.64;
  let lat: f32 = q.y;
  let wind: f32 = jetNoise(geo*vec3f(12.,36.,12.),footprint/1710.);
  let y: f32 = lat + wind*.015;
  let belts: f32 = jetNoise(vec3f(y*54.,10.,1.),footprint/1030.);
  let shear: f32 = jetNoise(vec3f(y*220.,.5,4.),footprint/266.);
  c *= vec3f(1.,.951,.877) + belts*vec3f(.29,.38,.49) + vec3f(.164*shear);
  c = mix(c,vec3f(.44,.534,.58) + vec3f(belts*.17),smoothstep(.78,1.,abs(y))*.62);
  if(lat>.93){
    c = polarVortex(c,q,footprint);
  }
  if(footprint<195.){
    var jet: vec3f = geo*vec3f(19.,93.,19.);
    let parts2 = rot(.048*sin(lat*64.) + .00055*uFrame.time)*jet.xz;
    jet.x = parts2.x;
    jet.z = parts2.y;
    let thread: f32 = jetThreads(jet,footprint/1320.);
    c += (vec3f(.12,.175,.216) + c*.24)*thread*(1. - smoothstep(45.,195.,footprint));
  }
  if(footprint<64.){
    let shift: f32 = sqrt(mu*mu + .00103) - mu;
    let upper: vec3f = normalize(n - rd*shift)*uFrame.saturnAxes;
    let anchor: f32 = 1. - smoothstep(1100.,4400.,distanceKm);
    let bank: f32 = cloudBanks(saturnWeather(upper*saturnRadius));
    let cell: vec3f = upper*vec3f(144.,323.,144.) + uFrame.time*vec3f(.004,0.,.002);
    let billow: f32 = jetNoise(cell,footprint/307.);
    let current: vec3f = cell*3.8 + vec3f(billow,0.,-billow)*2.9;
    let ridge: f32 = jetNoise(current,footprint/79.);
    let relief: f32 = ridge - jetNoise(current + l*.39,footprint/79.);
    let curl: f32 = jetNoise(current*4.3 + vec3f(ridge*3.1),footprint/19.);
    let mass: f32 = .58*billow + .61*ridge + .67*curl;
    let detailWeight: f32 = 1. - smoothstep(9.,64.,footprint);
    c = mix(c,vec3f(.867,.692,.414),anchor*.45);
    c *= 1. + detailWeight*(mass*.6 + .43*relief) + anchor*(bank - .5)*.93;
    c += vec3f(.13,.161,.21)*smoothstep(.11,.38,mass)*detailWeight;
  }
  let trans: f32 = saturnTransmission(q,l,footprint);
  // Rings attenuate the direct beam. Cooler scattered light still reaches
  // the cloud tops and the upper haze, particularly along the limb.
  let day: f32 = pow(sat(L),.55);
  let dusk: f32 = smoothstep(-.17,.19,L);
  var fill: vec3f = mix(vec3f(.021,.028,.047),vec3f(.172,.131,.089),dusk);
  let scatter: vec3f = mix(vec3f(.216,.297,.435),vec3f(1.),trans);
  // Broad ring light reaches the winter hemisphere at low latitudes.
  let ringLight: f32 = exp(-abs(q.y)*4.6)*smoothstep(.0,.28,abs(l.y));
  fill += vec3f(.071,.059,.046)*ringLight*smoothstep(-.86,.37,L);
  c *= fill + vec3f(.959,.976,1.)*day*scatter;
  let glow: f32 = smoothstep(-.2,.39,L)*mix(.72,1.,trans);
  c = mix(c,vec3f(.94,.751,.507)*(.02 + glow*.88),exp(-mu*7.7)*.77);
  c += vec3f(.58,.766,1.)*exp(-mu*19.)*(.028 + .51*glow);
  return c;
}
