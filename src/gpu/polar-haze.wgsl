// Distant ice platelets. Sample their directions in the local sky, so a
// head turn cannot drag a reflection around with the glass.
fn plateGlint(ray: vec3f, sun: vec3f, h: f32) -> f32 {
  let visibility = smoothstep(-26.,15.,h)*(1.-smoothstep(84.,149.,h));
  if(visibility<=0. || abs(ray.z)>.94){return 0.;}
  let sky = vec2f(atan2(ray.y,ray.x),asin(ray.z))*32.;
  let uv = sky+vec2f(.81*uFrame.time,h*.095);
  let tile = floor(uv);
  let seed = hash(tile);
  let offset = vec2f(hash(tile+1.),hash(tile-2.));
  let d = (fract(uv)-.2-.6*offset)*vec2f(sqrt(1.-ray.z*ray.z),1.);
  if(seed<.69 || dot(d,d)>.027){return 0.;}
  // Light and the eye must agree on the same rotating facet normal.
  let az = 2.*PI*offset.x;
  let angle = offset.y*PI+uFrame.time*(.37+.42*seed);
  let facet = vec3f(cos(az)*sin(angle),sin(az)*sin(angle),cos(angle));
  let alignment = dot(reflect(sun,facet),ray);
  let flash = smoothstep(.977,.999,alignment);
  let w = max(.036,49.*uFrame.fov/uFrame.size.y);
  let point = exp(-dot(d,d)/(w*w));
  let spikes = exp(-min(abs(d.x),abs(d.y))*101.-length(d)*15.);
  return visibility*flash*(point*1.1+spikes*.43);
}

// Each stream lies in a different latitude plane. Project the ray onto
// that plane and follow the curve of the planet through the column.
fn capStream(eye: vec3f, rd: vec3f, latitude: f32, top: f32, width: f32) -> f32 {
  let t = (latitude*uranusRadius-eye.y)/select(rd.y,.00001,abs(rd.y)<.00001);
  if(t<8. || t>1250.){return 0.;}
  let point = eye+t*rd;
  let km = polarWeather(point);
  let z = length(point)-uranusRadius-top;
  let curl = noise(km*.0058);
  let height = z+16.*(curl-.5)+5.5*sin(km.x*.024);
  let u = height/width;
  if(abs(u)>4.){return 0.;}
  let wind = vec3f(km.x*.047,km.z*.033,u*2.8);
  let fold = noise(wind+curl*3.8);
  let filament = noise(wind*vec3f(2.3,2.7,5.8)+vec3f(fold*2.));
  let profile = abs(u+.48*(fold-.5)+.23*(filament-.5));
  let comb = noise(wind*vec3f(7.1,6.8,12.)+vec3f(2.*filament));
  let plume = exp(-profile*1.28)*smoothstep(.23,.8,fold+.29*filament)*(.4+comb);
  let thread = exp(-profile*8.)*(.45+.82*filament)+.29*exp(-16.*abs(u-.54*fold-.14*comb));
  return (.55*plume+thread)*smoothstep(8.,65.,t)*exp(-t*.0019)*(1.-smoothstep(820.,1250.,t));
}

fn polarHaze(rd: vec3f, sunlight: vec3f) -> vec3f {
  let axis = -normalize(uFrame.center[7]);
  let pole = uFrame.uranusAxes[1];
  let side = cross(pole,axis);
  let east = select(normalize(side),uFrame.uranusAxes[0],length(side)<.001);
  let frame = mat3x3f(east,cross(axis,east),axis);
  let ray = rd*frame;
  let sun = sunlight*frame;
  let h = uFrame.alt-uFrame.depthKm;
  let eye = -uFrame.center[7]*uranusRadius*uFrame.uranusAxes;
  let dir = rd*uFrame.uranusAxes;
  let day = smoothstep(-.24,.54,sun.z);
  let clear = smoothstep(-42.,6.,h);
  let light = day*(.1+.9*smoothstep(-88.,8.,h));
  let d = length(rd-sunlight);
  let glow = exp(-d*d*1.86);
  let up = smoothstep(-.39,.94,ray.z);
  let horizon = exp(-abs(ray.z+sqrt(max(0.,2.*h/uranusRadius)))*5.);
  let deep = vec3f(.006,.037,.059);
  let teal = mix(vec3f(.023,.241,.286),vec3f(.197,.589,.568),up);
  var sky = deep+light*(teal+vec3f(.126,.19,.168)*horizon);
  sky += light*vec3f(.547,.324,.267)*glow;
  let radius = 1./length(uFrame.center[0]);
  let disc = 1.-smoothstep(radius-.002,radius+.002,d);
  sky += clear*day*vec3f(.88,1.,.94)*(.88*disc+.43*exp(-d*64.)+.19*exp(-d*6.));
  // Thin high streamers over a lower, diffusely lit ocean of vapour.
  let cloud = polarWeather(eye+dir*(152.+.6*h));
  let swath = cloud*vec3f(.008,.055,.009);
  let eddy = noise(swath*.57);
  let cirrus = noise(swath+vec3f(eddy*2.3));
  let silk = noise(swath*vec3f(2.4,4.6,2.2)+vec3f(2.1*cirrus));
  let mist = .57*eddy+.32*cirrus+.11*silk;
  sky += vec3f(.19,.28,.24)*(mist-.45)*(.24+.76*light);
  let lane = capStream(eye,dir,.92855,78.,14.);
  let upper = capStream(eye,dir,.923,101.,17.);
  sky += vec3f(.69,.929,.91)*light*clear*(lane+.39*upper)*(.56+.74*mist);
  let highIce = noise(swath*vec3f(6.,8.,5.)+vec3f(cirrus*1.62));
  sky += vec3f(.147,.194,.176)*light*(highIce-.45)*smoothstep(.44,.8,mist);
  // Integrate a shallow deck below the wisps. Below the last band the
  // wind is still legible in diffuse light, even between discharges.
  let base = max(0.,h/max(.001,-ray.z));
  var trans = 1.;
  var radiance = vec3f(0.);
  if(base<650.){
    let origin = polarWeather(eye);
    let travel = polarWeather(dir);
    let steps = select(13,21,uFrame.detail>0);
    let stride = mix(39.,136.,smoothstep(-5.,94.,h))/f32(steps);
    let jitter = fract(52.982*fract(dot(fragCoord.xy,vec2f(.06711056,.00583715))));
    for(var i=0;i<21;i++){
      if(i>=steps || trans<.02){break;}
      let t = base+(f32(i)+.27+.46*jitter)*stride;
      let z = h+t*ray.z+(1.-ray.z*ray.z)*t*t/(2.*uranusRadius);
      if(z>0. && ray.z>0.){break;}
      let km = origin+travel*t;
      let q = km*vec3f(.021,.132,.038)+vec3f(.043,.075,-.038)*z;
      let roll = noise(q);
      let fold = noise(q.zxy*2.63+vec3f(1.56*roll));
      let wisp = noise(q.yzx*7.8+vec3f(fold*2.));
      let field = .57*roll+.31*fold+.12*wisp;
      let plume = smoothstep(.28,.69,field)*smoothstep(0.,16.,-z);
      let alpha = 1.-exp(-stride*(.038*smoothstep(0.,4.,-z)+.15*plume));
      let edge = smoothstep(.37,.72,field)*exp(min(0.,(z+19.)*.049));
      let tint = mix(vec3f(.032,.176,.204),vec3f(.48,.829,.767),edge);
      let veil = mix(deep+tint*light,sky,1.-exp(-t*.005));
      radiance += trans*alpha*veil;
      trans *= 1.-alpha;
    }
  }
  let sparkle = plateGlint(ray,sun,h)*day;
  let flash = .051*uFrame.lightning.z;
  let result = radiance+trans*sky+vec3f(.88,1.,.97)*(flash+sparkle);
  return result*(1.-smoothstep(.41,.83,uFrame.fall));
}
