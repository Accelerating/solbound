fn saturnWeather(km: vec3f) -> vec2f {
  let local: vec2f = vec2f(dot(km.xz,vec2f(.523,-.852)),km.y);
  return local*vec2f(.84,1.22) + vec2f(1.54,-.19)*uFrame.time;
}

fn polarVortex(c: vec3f, q: vec3f, footprint: f32) -> vec3f {
  let p = q.xz;
  let r = length(p);
  let theta = atan2(p.y,p.x+1.e-7) + .0011*uFrame.time;
  // A meandering six-sided jet surrounds a separate, round cyclone.
  let spiral = rot(.52/(r+.063)-uFrame.time*.003)*p;
  let eddy = jetNoise(vec3f(spiral*52.,1.2),footprint/820.);
  let edge = r*(1.+.061*cos(6.*theta))+.021*eddy;
  let blur = min(.08,footprint/saturnRadius);
  let cap = 1.-smoothstep(.213-blur,.251+blur,edge);
  let jet = strip(edge,.216,.237,.014+blur);
  let haze = mix(c,vec3f(.57,.535,.47)+vec3f(.19*eddy),.46*cap);
  var region = haze*(1.+.26*eddy*cap)+vec3f(.063,.051,.036)*jet;
  let core = r+.008*eddy;
  region = mix(region,vec3f(.48,.397,.31)+vec3f(.24*eddy),.56*(1.-smoothstep(.026,.082+blur,core)));
  region *= 1.-.46*(1.-smoothstep(.005,.032+blur,core));
  return mix(c,region,1.-smoothstep(.275,.34,r));
}

fn saturnOrbit(n: vec3f, rd: vec3f, light: vec3f) -> vec3f {
  let q: vec3f = n*uFrame.saturnAxes;
  let l: vec3f = light*uFrame.saturnAxes;
  let normal: vec3f = saturnNormal(n);
  let mu: f32 = sat(dot(normal,-rd));
  let L: f32 = dot(normal,light);
  let distanceKm: f32 = length(uFrame.center[6]*saturnRadius + n*cloudRadius(q));
  let footprint: f32 = distanceKm*(2.*uFrame.fov/uFrame.size.y)/sqrt(max(.08,mu));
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
  c *= vec3f(.934,.883,.824) + belts*vec3f(.29,.38,.49) + vec3f(.164*shear);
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
  // High ammonia streaks brighten the north and south jet boundaries.
  let swept = rot(.62-.00017*uFrame.time)*l.xz;
  let sunLocal = vec3f(swept.x,l.y,swept.y);
  let ribbon = exp(-abs(abs(y)-.52)*20.)+.72*exp(-abs(y-.17)*27.);
  c = jetCirrus(c,geo,sunLocal,footprint,saturnRadius,3.35,wind+belts,.065+.44*ribbon+.25*abs(belts),vec3f(1.,.914,.726));
  let trans: f32 = saturnTransmission(q,l,footprint);
  // Round the cosine at grazing incidence before applying the cloud
  // response. Match both value and slope to the daylight and night sides.
  let width = .125;
  let t = sat((L+width)/(2.*width));
  let day = pow(max(L-width,0.)+width*t*t,.72);
  let dusk = smoothstep(-.24,.35,L);
  let scatter = mix(vec3f(.215,.265,.34),vec3f(1.),trans);
  let ringLight = exp(-abs(q.y)*3.8)*smoothstep(0.,.28,abs(l.y));
  let fill = mix(vec3f(.023,.031,.048),vec3f(.164,.137,.108),dusk)
           + vec3f(.085,.074,.058)*ringLight*smoothstep(-1.,.34,L);
  // Use the oblate normal for both the cloud deck and the thin haze.
  let limb = .48+.52*sqrt(mu);
  c *= limb*(fill+vec3f(.967,.979,1.)*day*scatter);
  let glow = smoothstep(-.19,.42,L)*mix(.55,1.,trans);
  c = mix(c,vec3f(.96,.796,.575)*(.018+.59*glow),exp(-mu*7.7)*.68);
  c += vec3f(.61,.76,1.)*exp(-mu*19.)*(.012+.32*glow);
  return c;
}
