fn vortexCoord(q: vec3f) -> vec2f {
  var p: vec2f = q.xy*vec2f(neptuneRadius/6500.,neptuneRadius/3300.);
  p.y += .073*p.x + .052*sin(3.*p.x);
  return p;
}

fn companionCloud(q: vec3f) -> f32 {
  if(q.z<.78){
    return 0.;
  }
  var p: vec2f = vortexCoord(q);
  var r: f32 = length(p);
  let edge: f32 = 1. - smoothstep(.023,.21,abs(r - 1.043));
  let crest: f32 = smoothstep(-.65,.81,p.y);
  let tail: f32 = 1. - smoothstep(.04,.32,abs(p.y - .79 + .51*p.x));
  return max(edge*(.12 + .88*crest),tail*strip(p.x,.39,1.73,.25)*.77);
}

// Break the bright cap into ragged arcs and wisps. Both their thickness
// and their displacement from the oval grow with the pixel footprint.
fn methaneIce(q: vec3f, curls: f32, fray: f32, px: f32) -> f32 {
  if(q.z<.7){
    return 0.;
  }
  var p: vec2f = vortexCoord(q);
  let w: f32 = min(.11,px/3440.);
  let edge: f32 = length(p) + .057*curls + .039*fray;
  let cap: f32 = strip(edge,.973,1.087,.043 + w)*smoothstep(.26,.91,p.y);
  let filaments: f32 = strip(edge,1.111,1.176,.032 + w)*smoothstep(.38,1.16,p.y);
  var x: f32 = p.x + .04*fray;
  let trail: f32 = p.y + .47*x + .051*curls + .045*fray;
  let east: f32 = strip(trail,.973,1.085,.061 + w)*strip(x,.55,1.83,.44);
  let west: f32 = strip(edge,.91,1.,.05 + w)*strip(p.y,-.81,.25,.25)*smoothstep(.1,.7,-p.x);
  return (.65*cap + .56*filaments + .63*east + .32*west)*smoothstep(-.29,.23,curls + fray*.66 + .15*x);
}

// Kilometre-scale columns and long sheared bands. Keep a third coordinate
// so the wind field remains textured at the poles and along both limbs.
fn methaneWeather(km: vec3f) -> vec3f {
  return km + vec3f(1.39*uFrame.time,-.095*uFrame.time,.31*uFrame.time);
}

fn methaneBanks(p: vec3f) -> f32 {
  var q: vec3f = p*vec3f(.0068,.020,.012);
  q.y += .49*sin(q.x*1.27 + q.z*.56);
  return .57*noise(q) + .29*noise(q.yzx*2.19 + vec3f(9.)) + .14*noise(q.zxy*4.81 - vec3f(5.));
}

fn methaneDensity(p: vec3f, h: f32, spacing: f32, front: f32) -> f32 {
  // Detached high cirrus with a clear slot above a denser rolling deck.
  var sheet: f32 = 0.;
  var deck: f32 = 0.;
  if(h>13.){
    let column: f32 = methaneBanks(p);
    let peak: f32 = 47. + 36.*smoothstep(.33,.76,column);
    sheet = 1. - abs(h - peak)/(7. + front*17.);
    sheet = min(sheet,(column - .48 + .18*front)*3.5);
    deck = (16. + 45.*smoothstep(.34,.73,column) - h)*.065;
    if(h>peak + 28.){
      return 0.;
    }
  }
  var q: vec3f = p*vec3f(.027,.061,.041);
  q.x += .061*h + .17*sin(uFrame.time*.9 + h*.21);
  q.y += .024*h + .39*sin(.16*h + q.x*.21);
  q.z += h*.076;
  let mass: f32 = .56*noise(q) + .295*noise(q.yzx*2.13 + vec3f(11.)) + .145*noise(q.zxy*4.94 - vec3f(5.));
  let profile: f32 = max(.85*sheet,min(1.,deck)*.84);
  let lower: f32 = .55 + .34*cos(h*.118 + .38*sin(h*.065));
  let shape: f32 = mix(lower,profile,smoothstep(10.,24.,h));
  var d: f32 = mass - .712 + .346*shape;
  if((spacing>0. && d>-.12)){
    let ridge: f32 = .165 - abs(noise(q*7.32) - .5);
    d += ridge*.36/(1. + spacing*.22);
    if((spacing<4. && uFrame.detail>0)){
      d += (noise(q.zxy*18.7) - .5)*.084*(1. - smoothstep(1.,4.,spacing));
    }
  }
  return max(d,0.)*smoothstep(-.018,.09,d)*(1. - smoothstep(90.,102.,h));
}

fn neptuneOrbit(n: vec3f, rd: vec3f, light: vec3f) -> vec3f {
  var q: vec3f = n*uFrame.neptuneAxes;
  let mu: f32 = sat(dot(n,-rd));
  let L: f32 = dot(n,light);
  let dist: f32 = length(uFrame.center[8] + n)*neptuneRadius;
  let px: f32 = dist*(2.*uFrame.fov/uFrame.size.y)/sqrt(max(.08,mu));
  let geo: vec3f = vec3f(q.x,dot(n,uFrame.neptunePole),dot(n,cross(uFrame.neptuneAxes[0],uFrame.neptunePole)));
  var p: vec2f = vortexCoord(q);
  let gate: f32 = select(0.,1. - smoothstep(1.03,1.76,length(p)),q.z>0.);
  var r: f32 = length(p);
  var jet: vec3f = geo*vec3f(7.,33.,7.);
  let parts1 = rot(.082*sin(geo.y*27.) - .00071*uFrame.time)*jet.xz;
  jet.x = parts1.x;
  jet.z = parts1.y;
  let shear: f32 = jetNoise(jet,px/1020.);
  let braid: f32 = jetNoise(jet.yzx*2.64 + vec3f(shear*3.),px/386.);
  var core: f32 = 0.;
  var spiral: f32 = 0.;
  if(gate>0.){
    let bend: vec2f = vec2f(shear,braid);
    let v: vec2f = p + .128*bend;
    r = length(v);
    let whirl: vec2f = rot(.68/(.34 + r*r) + uFrame.time*.0023)*v;
    spiral = jetNoise(vec3f(whirl*vec2f(5.,8.),5.) + vec3f(braid),px/560.);
    core = (1. - smoothstep(.65,1.14,r + .09*spiral))*gate;
  }
  let flow: f32 = gate*p.y*(1. - .37*core);
  let lat: f32 = geo.y + .018*shear + .009*braid - .049*flow;
  let belt: f32 = jetNoise(vec3f(lat*27.,.31,28.),px/980.);
  let line: f32 = jetNoise(vec3f(lat*127.,11.,3.),px/213.);
  var haze: vec3f = mix(vec3f(.465,.73,.838),vec3f(.253,.502,.681),smoothstep(.3,.93,abs(lat)));
  haze += vec3f(.226,.177,.115)*(belt + .61*line + .37*shear);
  haze -= vec3f(.061,.066,.017)*exp(-pow(abs(abs(lat) - .42)*8.,2.));
  let edgeWind: f32 = jetNoise(geo*vec3f(24.,76.,24.) + vec3f(shear,flow,-shear)*3.5,px/406.);
  core = sat(core + edgeWind*gate*.13);
  let inner: vec3f = mix(vec3f(.11,.315,.55),haze,.203 + .12*shear) + vec3f(.11,.149,.18)*(spiral + .53*braid + .36*shear + .57*edgeWind);
  // Trace the winds around the same oval that defines the close pass.
  let bands = textureSampleLevel(jetMap,tiled,vec2f(atan2(p.y,p.x)/PI+.026*uFrame.time,
    r*1.74+.06*spiral+.035*braid),log2(max(.001,px*.42)));
  let whirl = bands.x+.23*bands.y+.18*bands.z;
  let basin = vec3f(.021,.064,.189)+vec3f(.086,.176,.31)*whirl*whirl;
  var c = mix(haze*vec3f(.78,.85,.99),mix(inner,basin,.83),core);
  // Intersect the upper shell before evaluating the fast wisps. Shift
  // their shadows across the low deck according to the local sun angle.
  let rise: f32 = sqrt(mu*mu + .00537) - mu;
  let upper: vec3f = normalize(n - rd*rise)*uFrame.neptuneAxes;
  let front: f32 = companionCloud(upper);
  let upperLat: f32 = dot(upper,uFrame.neptunePole*uFrame.neptuneAxes);
  let curl: f32 = jetNoise(upper*vec3f(13.,49.,14.) + vec3f(uFrame.time*.002),px/608.);
  let wave: f32 = upperLat + curl*.014 - .031*flow;
  var train: f32 = .74*strip(abs(wave),.647,.68,.031) + .39*strip(wave,-.061,-.022,.025);
  train += .68*strip(wave,-.824,-.785,.025)*smoothstep(-.25,.45,q.x);
  var wisps: vec3f = upper*vec3f(15.,114.,27.);
  wisps.y += curl*1.1 + .29*sin(upper.x*33. + wave*8.) - flow*4.33;
  wisps.x += uFrame.time*.009;
  let high: f32 = jetNoise(wisps,px/266.);
  let streak: f32 = jetNoise(wisps*3.18 + vec3f(high*1.9),px/82.);
  let cirrus: f32 = smoothstep(.015,.39,high + .51*streak + .16*curl + .092*front);
  // Long striations break the leading edge of the ice cap. Follow the
  // curvature of the jet; do not sharpen the spot independently of it.
  let thread: vec3f = wisps*vec3f(3.,5.8,3.) + vec3f(high,streak,curl)*1.66;
  let lace: f32 = jetNoise(thread,px/65.);
  let ridge: f32 = methaneIce(upper,curl + .52*high,streak + .78*high + lace,px);
  var cover: f32 = cirrus*(.087 + .69*front + train) + .13*front + ridge*.88;
  cover *= 1. + .87*lace + .27*edgeWind;
  let wake: f32 = strip(abs(wave),.642,.661,.009)*smoothstep(-.13,.18,high + .57*curl);
  cover += .37*wake;
  let shadowOffset: f32 = sqrt(L*L + .00537) - L;
  if(L>0.){
    let below: vec3f = normalize(n + light*shadowOffset)*uFrame.neptuneAxes;
    c *= 1. - .142*companionCloud(below) - .19*methaneIce(below,curl,streak,px);
  }
  if(px<99.){
    // The same physical columns are sampled inside the volume at entry.
    let km: vec3f = methaneWeather(upper*neptuneRadius);
    let closeView: f32 = 1. - smoothstep(2.,55.,px);
    let column: f32 = mix(.5,methaneBanks(km),1. - smoothstep(4.,21.,px));
    let t: vec3f = km*vec3f(.0018,.0049,.0029);
    let roll: f32 = jetNoise(t,px/212.);
    let flow: vec3f = t*4.9 + vec3f(roll*2.53);
    let curls: f32 = jetNoise(flow,px/51.);
    let fine: f32 = jetNoise(flow*4.73 + vec3f(curls*3.1),px/11.);
    let relief: f32 = curls - jetNoise(flow + (light*uFrame.neptuneAxes)*.39,px/51.);
    let curtain: f32 = smoothstep(.31,.73,column + .25*roll + .28*curls);
    let resolve: f32 = 1. - smoothstep(1050.,4550.,dist);
    let granular: f32 = 1. - smoothstep(7.,36.,px);
    c *= 1. + closeView*(roll*.21 + granular*(.32*curls + fine*.46 + .39*relief));
    c += vec3f(.102,.128,.139)*closeView*curtain;
    cover = mix(cover,curtain*(.14 + .67*front + .34*cirrus) + .18*ridge,resolve);
    cover += closeView*granular*(.19 + front*.38)*(curls + .72*fine + .51*relief);
    if(px<13.){
      let crest: vec3f = flow*9.6 + vec3f(roll,curls,fine)*2.46 + vec3f(.053*uFrame.time,0.,0.);
      let spume: f32 = jetNoise(crest,px/7.2);
      let rim: f32 = spume - jetNoise(crest + (light*uFrame.neptuneAxes)*.54,px/7.2);
      let mist: f32 = jetNoise(crest*3.74 + vec3f(spume*3.),px/2.32);
      let resolveIce: f32 = 1. - smoothstep(1.4,12.,px);
      c *= 1. + resolveIce*(.33*spume + .23*rim + .28*mist);
      cover += resolveIce*(.15 + front*.45)*(spume + .6*rim + .52*mist);
    }
  }
  // Wind shears bright filaments away from the dark vortex rim.
  let collar = gate*exp(-abs(r-.99+.12*spiral)*8.);
  c *= 1.-.14*core*(1.-smoothstep(70.,204.,px));
  let east = uFrame.neptuneAxes[0];
  let north = uFrame.neptunePole;
  let frame = mat3x3f(east,north,cross(east,north));
  let localCloud = (uFrame.neptuneAxes*upper)*frame;
  c = jetCirrus(c*vec3f(.62,.776,.98),localCloud,light*frame,px,neptuneRadius,2.26,braid+flow,
    .31+.56*collar+.45*front,vec3f(.792,.956,1.06));
  cover = max(0.,cover+.29*collar*smoothstep(-.11,.31,spiral+braid));
  // Break the crest into fine methane streaks above the dark oval.
  let crestUV = vec2f(sphereUV(upper).x*3.,wave*3.8+.043*curl-.1*flow);
  let crystals = textureSampleLevel(jetMap,tiled,crestUV,log2(max(.001,px/20.)));
  let resolveCrest = 1.-smoothstep(88.,311.,px);
  cover *= 1.+resolveCrest*(1.42*(crystals.x-.5)+.87*(crystals.z-.22));
  let jetRadius = length(p)+.022*spiral+.012*braid;
  let silver = dustRing(jetRadius,.987,.038)+.41*dustRing(jetRadius,1.064,.022);
  cover = cover*(1.-.87*core)+gate*silver*(.22+.95*whirl)*smoothstep(-.47,.59,p.y);
  cover = 1.-exp(-1.43*max(0.,cover));
  c = mix(c,vec3f(.962,1.,1.052),cover);
  let day: f32 = pow(sat(L),.51);
  let dusk: f32 = smoothstep(-.128,.165,L);
  c *= mix(vec3f(.026,.036,.061),vec3f(.082,.151,.204),dusk) + day*vec3f(.89,.91,.935);
  c += cover*vec3f(.084,.065,.057)*day;
  let sunlight: f32 = smoothstep(-.18,.54,L);
  c = mix(c,vec3f(.49,.778,.91)*(.027 + .833*sunlight),exp(-mu*5.6)*.83);
  c += vec3f(.319,.691,.98)*exp(-mu*17.)*(.036 + .46*sunlight);
  // High cirrus stays lit across the terminator above the methane deck.
  let highSun: f32 = smoothstep(-.143,.17,L);
  c += vec3f(.48,.734,1.08)*cover*highSun*(.17 + .39*exp(-abs(L)*8.));
  return c;
}

// Trace nearby suspended ice in the east/north/up frame. Elongation is
// along the wind, so a pilot turning sideways sees it stream across the bow.
fn blowingIce(col: vec3f, ray: vec3f, h: f32, day: f32, pulse: f32) -> vec3f {
  let layer: f32 = smoothstep(-82.,-9.,h)*(1. - smoothstep(51.,115.,h));
  if(layer<=0.){
    return col;
  }
  var wind: vec3f = vec3f(2.34*uFrame.time,.25*sin(.82*uFrame.time),-.7*uFrame.time);
  var vapor: f32 = 0.;
  for(var i=0; i<3; i++){
    var p: vec3f = ray*(3.6 + f32(i)*3.4);
    p = p*vec3f(.96,5.35,8.1) + wind + vec3f(f32(i)*73.);
    let eddy: f32 = noise(p*.34);
    let ice: f32 = noise(p + vec3f(eddy*1.34));
    vapor += smoothstep(.51,.91,ice)*smoothstep(.42,.8,eddy);
    wind.x *= 1.61;
  }
  let tint: vec3f = vec3f(.51,.814,1.)*(day*.76*smoothstep(-74.,61.,h) + .055 + pulse*.49);
  return mix(col,tint,layer*min(.19,.119*vapor));
}
