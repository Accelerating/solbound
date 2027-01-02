// The exterior is rendered directly into the cloud resolve's sampler.
// Damage stays in glass coordinates while the world turns behind it.
fn lineDistance(p: vec2f, end: vec2f) -> f32 {
  return length(p - end*clamp(dot(p,end)/dot(end,end),0.,1.));
}

// Six dendrites per nucleus. Branches are laid out in the local crystal
// frame so their tiny shadows never swim when the ship starts to roll.
fn fern(pos: vec2f) -> f32 {
  let cell: vec2f = floor(pos);
  let seed: f32 = hash(cell);
  let delta: vec2f = fract(pos) - vec2f(.5);
  var angle: f32 = atan2(delta.y,delta.x) + seed*5.;
  angle = wrap1(angle + PI/6.,PI/3.) - PI/6.;
  let p: vec2f = vec2f(cos(angle),abs(sin(angle)))*length(delta);
  var vein: f32 = abs(p.y);
  let branch: f32 = p.x - .578*p.y;
  let ribs: f32 = abs(fract(branch*13.) - .5)/13.;
  let span: f32 = min(.43 - p.x,.035 + .46*branch);
  vein = min(vein,max(ribs,p.y - span));
  return exp(-vein*97.)*(1. - smoothstep(.18 + .24*seed,.51,length(delta)));
}

// An out-of-focus reflection of the two illuminated instrument scales.
// The faint second image is offset by the thickness of the laminate.
fn gauges(p: vec2f) -> vec3f {
  let x: f32 = abs(p.x);
  var y: f32 = p.y + .84 - .24*(x - .57) + .37*(x - .61)*(x - .61);
  let s: f32 = (x - .36)/.44;
  let mask: f32 = smoothstep(0.,.065,s)*(1. - smoothstep(.91,1.,s));
  let fill: f32 = select(uFrame.instruments.z,uFrame.instruments.y,p.x<0.);
  let lit: f32 = 1. - smoothstep(fill - .02,fill + .025,s);
  let tick: f32 = .42 + .58*smoothstep(.03,.32,abs(fract(s*21.) - .5));
  var bars: f32 = exp(-abs(y)*94.)*mask*tick*(.19 + .81*lit);
  bars += .31*exp(-abs(y - .018)*150.)*mask;
  bars += .44*exp(-abs(y + .044)*79.)*mask*lit;
  let led: vec3f = select(vec3f(.37,.82,1.),vec3f(.99,.66,.29),p.x<0.);
  let lamp: f32 = exp(-length(vec2f(p.x - .293,y - .064)*vec2f(43.,108.)));
  return led*bars + vec3f(1.,.76,.32)*uFrame.instruments.w*lamp;
}

fn canopy(scene: vec3f) -> vec3f {
  let live: f32 = 1. - smoothstep(.0,.32,uFrame.fall);
  let p: vec2f = screen - uFrame.seat.xy*.69 + uFrame.seat.z*screen*.55;
  let rim: f32 = max(abs(p.x),abs(p.y));
  if((live<=0. || rim<.42)){
    return scene;
  }
  let q: vec2f = p*vec2f(uFrame.size.x/uFrame.size.y,1.);
  let edge: f32 = smoothstep(.42,1.,rim);
  var sheen: vec3f = vec3f(0.);
  // Light from the far side of the curved window spills into the rim.
  // Use wide, defocused taps to avoid a second sharp planetary limb.
  var r: vec2f = vec2f(.5) - p*(.33 - .073*dot(p,p));
  let d: vec2f = vec2f(.037,.072);
  let outside: vec3f = textureSampleLevel(sceneColor,clamped,r + d,0.).rgb + textureSampleLevel(sceneColor,clamped,r - d,0.).rgb + textureSampleLevel(sceneColor,clamped,r + vec2f(-d.y,d.x),0.).rgb + textureSampleLevel(sceneColor,clamped,r + vec2f(d.y,-d.x),0.).rgb;
  // Half-float solar samples can exceed white. Keep their sharp image
  // faint and let the wide lens reflection carry the excess light.
  sheen += min(outside,vec3f(4.))*(.015*edge*edge);
  if((uFrame.bloomActive!=0)){
    let curved: vec2f = r + .057*p*dot(p,p);
    let reflected: vec3f = textureSampleLevel(bloomColor,clamped,curved,0.).rgb;
    sheen += vec3f(.062,.078,.092)*edge*edge*reflected/(vec3f(1.) + reflected);
  }
  if((uFrame.instruments.x>.5 && p.y<-.52)){
    sheen += (gauges(p) + .34*gauges(p + vec2f(.006,.019)))*.124;
  }
  let glancing: f32 = max(0.,dot(normalize(vec3f(q*uFrame.fov,1.)),uFrame.optics.xyz));
  let glare: f32 = uFrame.optics.w*smoothstep(.56,.98,glancing)*edge;
  if(glare>.001){
    // Stationary wipe arcs, trapped grit and fine scratches catch
    // sunlight only from the corresponding side of the pane.
    var arc: vec2f = rot(.51)*q;
    arc.y += .19*arc.x*arc.x;
    let grease: f32 = noise(vec3f(arc*vec2f(3.,74.),23.));
    let smudge: f32 = smoothstep(.48,.83,noise(vec3f(q*6.,7.)));
    let hair: f32 = noise(vec3f(arc*vec2f(11.,620.),52.));
    let dust: f32 = noise(vec3f(q*214.,63.));
    let scatter: f32 = smudge*(.016 + .055*grease) + .24*smoothstep(.84,.97,hair) + .34*smoothstep(.87,.984,dust);
    sheen += vec3f(1.,.91,.76)*glare*scatter;
  }
  if((uFrame.nearID==0 && uFrame.alt<82000.)){
    let heat: f32 = (1. - smoothstep(0.,82000.,uFrame.alt))*smoothstep(.62,1.,rim);
    let filament: f32 = noise(vec3f(q*8.,uFrame.time*.42));
    sheen += vec3f(.31,.076,.016)*heat*(.36 + .64*filament);
  }
  return scene + max(vec3f(0.),vec3f(1.) - scene)*sheen*live;
}

// One tapered stem with staggered branches, each bearing smaller teeth.
// Only the tips advance. Mature branches stay locked to the glass.
fn rime(p: vec2f, age: f32, seed: f32) -> f32 {
  let id = floor(p.x);
  let k = hash(vec2f(id,seed));
  let split = hash(vec2f(seed+3.,id));
  let root = .23+.54*split;
  let y = p.y;
  let lean = (.5-root)*.67+(.5-k)*.29;
  let x = fract(p.x)-root-lean*y+.043*sin(y*6.2+k*6.);
  let tip = min(1.55,(age-.36*k)*(.73+.53*split));
  if(y<0. || y>tip || abs(x)>.42){return 0.;}
  let side = abs(x);
  let axial = y-(.58+.29*k)*side+.011*sin(36.*y+seed);
  let spacing = .046+.063*k;
  let rank = axial/spacing+.39*sign(x);
  let index = floor(rank+.5);
  let jitter = hash(vec2f(index+seed,id+sign(x)));
  let limit = min(.37,(tip-axial)*.6)*(.18+.82*jitter);
  let rib = (rank-index)*spacing;
  let taper = smoothstep(0.,.17,tip-y);
  let stem = exp(-abs(x)*mix(232.,78.,taper));
  let branch = exp(-abs(rib)*143.)*(1.-smoothstep(limit-.033,limit,side));
  let barb = abs(fract((side-.66*abs(rib))*42.+jitter)-.5);
  let teeth = exp(-barb*6.)*(1.-smoothstep(.004,.035,abs(rib)))
    *smoothstep(.02,.068,side)*(1.-smoothstep(.0,.027,side-limit));
  let border = smoothstep(.0,.089,min(fract(p.x),1.-fract(p.x)));
  return (stem+.85*branch+.64*teeth)*smoothstep(0.,.052,tip-y)*border;
}

fn frost(scene: vec3f, q: vec2f, rim: f32) -> vec3f {
  let p = uFrame.fall;
  let age = smoothstep(.13,.82,p);
  if(age<=0.){return scene;}
  let aspect = uFrame.size.x/uFrame.size.y;
  let sill = 1.-abs(q.y);
  let jamb = aspect-abs(q.x);
  let cloud = fbm(vec3f(q*4.,31.));
  let chill = .2*(cloud-.5)+.14*(noise(vec3f(q*13.,32.))-.5);
  // Nucleation at the lower port gasket, then the opposite jamb.
  let root = smoothstep(.64,1.5,-screen.x-screen.y)+.67*smoothstep(.56,1.,screen.x);
  let reach = age*1.04+.44*root*smoothstep(.13,.36,p)+chill;
  let edge = min(sill,jamb);
  let cover = smoothstep(.09,.41,reach-edge);
  // The angled families overlap in the corners. Each one runs out
  // before the midline, leaving a ragged patch of thinner ice.
  let seed = select(2.,13.,q.y>0.);
  let side = select(8.,25.,q.x>0.);
  let stems = vec2f(q.x+.39*sill+.048*cloud,sill);
  let basal = rime(stems*2.06,reach*2.03,seed);
  let lateral = rime(vec2f(q.y-.33*jamb,jamb)*2.35,reach*2.26,side);
  let fork = rime(vec2f(q.x-.63*sill,sill)*2.93,reach*2.6,seed+34.);
  let bud = rime(vec2f(q.y+.5*jamb,jamb)*3.62,reach*2.79,side+9.);
  let branches = max(max(basal,lateral),.76*max(fork,bud));
  let grit = noise(vec3f(q*178.,7.));
  let needles = fern(rot(.67)*q*8.+vec2f(chill))*.41;
  let tip = 1.-smoothstep(.11,.66,reach-edge);
  let crystals = (.52+.82*grit)*branches*(.35+.65*tip)+cover*(needles+.26*grit);
  let frostLight = vec3f(.59,.893,.973)*(.7+.22*cloud);
  let lobe = smoothstep(.24,.84,rim);
  let glass = mix(scene,vec3f(.093,.217,.263)*(.38+1.1*cloud),cover*.85);
  let reflected = .44+.39*lobe+.21*dot(uFrame.lamp.xy,screen);
  let iced = glass+frostLight*crystals*reflected*smoothstep(.13,.23,p);
  return iced*(1.-.73*smoothstep(.46,.94,p))*(1.-smoothstep(.969,.994,p));
}

// A narrow fracture grows from the last blow to each pre-existing pit.
// Keep the endpoints fixed as the cracks lengthen, including on narrow panes.
fn splitPane(point: vec2f, span: vec2f, age: f32, jag: f32, pixelWidth: f32) -> f32 {
  let u = dot(point,span)/dot(span,span);
  let side = dot(point,normalize(vec2f(-span.y,span.x)));
  let offset = jag*.033*sin(PI*sat(u));
  let range = smoothstep(0.,.054,age);
  return step(0.,age)*smoothstep(-.016,0.,u)*(1.-smoothstep(range,range+.016,u))*(1.-smoothstep(.0,pixelWidth,abs(side-offset)));
}

fn breach(in_scene: vec3f, q: vec2f, aspect: f32) -> vec3f {
  var scene = in_scene;
  let p = uFrame.fall;
  let hits = uFrame.iceStrikes;
  let scale = vec2f(aspect,1.);
  let point = q-hits[3].xy*scale;
  let r = length(point);
  let angle = atan2(point.y,point.x);
  let age = p-hits[3].z;
  let blast = smoothstep(0.,.084,age);
  let width = 2.6/uFrame.size.y;
  var ice = 0.;
  for(var i=0; i<3; i++){
    let k = f32(i);
    var path = vec2f(q.x + .16*q.y + uFrame.time*(4.2 + 1.72*k),q.y + .21*q.x);
    path *= vec2f(1.9,66.)*(1. + .61*k);
    let ray = fract(path) - vec2f(.5);
    ice += step(.924,hash(floor(path)))*exp(-abs(ray.x)*6. - abs(ray.y)*12.);
    // Three incoming pellets travel with the spray and stop at the glass.
    let delta = q-hits[i].xy*scale;
    let t = p-hits[i].z;
    if(t<0. && t>-.018){
      let travel = delta+vec2f(89.,-18.)*t;
      ice += 2.8*exp(-abs(travel.x)*11.-abs(travel.y+.21*travel.x)*152.);
    }
    if(t>=0. && length(delta)<.27){
      let dist = length(delta);
      let ring = abs(dist-.017-.003*sin(atan2(delta.y,delta.x)*7.));
      let rays = abs(sin(atan2(delta.y,delta.x)*(4.+k)+k+dist*9.))*dist;
      let span = (.098+.065*k)*smoothstep(0.,.012,t);
      let chip = exp(-dist*97.)+.61*exp(-ring*314.);
      let cracks = (1.-smoothstep(0.,width*3.,rays))*(1.-smoothstep(.0,span+.001,dist));
      scene += vec3f(.62,.86,1.)*(chip+cracks)*(.76+1.5*exp(-t*88.))*(1.-blast);
    }
  }
  scene += vec3f(.65,.824,1.)*(.32+uFrame.incident.z)*ice;
  let spread = p-hits[2].z;
  if(spread<0.){return scene;}
  let jag = noise(vec3f(q*41.,1.))-.5+2.4*(noise(vec3f(q*13.,3.))-.5);
  let theta = angle+.031*jag+.087*sin(angle*3.+.8);
  let sector = floor(theta*2.07+.5);
  let seed = hash(vec2f(sector,3.));
  let radial = abs(fract(theta*2.07+.5)-.5)*r;
  let reach = (.32+1.34*seed)*smoothstep(0.,.055+.147*seed,spread);
  let spokes = (1.-smoothstep(.0,width*1.91,radial))*(1.-smoothstep(.7*reach,reach+.001,r));
  let ring = abs(fract(r*(4.1+seed)+.18*sin(angle*6.)+.057*jag)-.5);
  let web = (1.-smoothstep(.0,width*6.,ring))*exp(-r*2.8)*smoothstep(.03,.24,reach-r);
  let bridges = splitPane(point,(hits[0].xy-hits[2].xy)*scale,spread,jag,width)
    +splitPane(point,(hits[1].xy-hits[2].xy)*scale,spread-.022,jag,width);
  let lip = r-blast*(1.31+.24*seed+.093*sin(7.*angle)+.041*jag);
  let hole = smoothstep(.0,.03,blast)*(1.-smoothstep(-width,.013+.19*blast,lip));
  let crack = (spokes+.65*web+.74*bridges)*exp(-.92*r);
  let glint = .47+.32*seed+uFrame.incident.z+.44*uFrame.incident.y;
  scene += vec3f(.69,.875,1.)*glint*crack*(1.-hole);
  if(blast>0.){
    let channel = vec2f(point.x,point.y-.245*point.x);
    let spray = vec3f(channel*vec2f(1.7,6.8)+vec2f(9.*uFrame.time,0.),uFrame.time*1.62);
    let gas = fbm(spray);
    let mist = fbm(spray*2.76+vec3f(gas*2.63));
    let front = smoothstep(.0,.64,age*51.-r+.51*(gas-.5))*smoothstep(0.,.012,age);
    let trail = exp(-abs(channel.y)*1.91)*front;
    let fog = vec3f(.43,.703,.978)*(.16+.78*mist+.54*gas+uFrame.incident.z);
    scene = mix(scene,fog,sat((.51*hole+trail+.55*smoothstep(.8,.978,p))*gas*1.89));
    let edge = exp(-abs(lip)*104.)*(1.-blast)*smoothstep(.0,.04,blast);
    scene += vec3f(.75,.895,1.)*(ice*(.58+.84*mist)*front+edge);
    scene = mix(scene,vec3f(.87,.952,1.)*(.53+.42*gas),smoothstep(.918,1.,p));
  }
  return scene;
}

fn windowLight(in_scene: vec3f, uv: vec2f) -> vec3f {
  var scene = in_scene;
  let load: f32 = uFrame.incident.x;
  let aspect: f32 = uFrame.size.x/uFrame.size.y;
  let q: vec2f = screen*vec2f(aspect,1.);
  let rim: f32 = max(abs(screen.x),abs(screen.y));
  let stress: f32 = uFrame.fall*uFrame.fall;
  // Off-axis laminations catch a little reflected light close to the rim.
  let scratch: f32 = noise(vec3f(q*vec2f(8.,336.),41.));
  scene += vec3f(.029,.049,.067)*smoothstep(.62,1.,rim)*scratch*load;
  if(uFrame.nearID==5){
    var arc: vec2f = screen*(stress*.017 + uFrame.incident.y*.004)*rim*rim;
    var bent: vec3f = textureSampleLevel(sceneColor,clamped,uv + arc,0.).rgb;
    bent.r = textureSampleLevel(sceneColor,clamped,uv + 1.25*arc,0.).r;
    scene = mix(scene,bent,stress);
    // Narrow, separating laminations under the two yielding supports.
    let crown = length((screen-vec2f(.25,1.))*vec2f(.63,1.));
    let port = length((screen+vec2f(1.,0.))*vec2f(1.,.54));
    let fold = min(crown+.083*(1.-smoothstep(.32,.38,uFrame.fall)),
      port+.29*(1.-smoothstep(.64,.67,uFrame.fall)));
    let strain = smoothstep(.32,.66,uFrame.fall);
    let lip = fold+.018*noise(vec3f(q*29.,4.))+.007*scratch;
    let fringe = exp(-abs(lip-.19-.096*strain)*135.)+.41*exp(-abs(lip-.166-.098*strain)*214.);
    scene += vec3f(.41,.52,.68)*fringe*strain*(.052+uFrame.incident.z);
    scene += vec3f(.23,.089,.035)*uFrame.incident.y*stress*smoothstep(.55,1.,rim);
    return scene*(1. - smoothstep(.974,.981,uFrame.fall));
  }
  if(uFrame.nearID==0){
    let heat: f32 = load*.17 + .83*uFrame.fall;
    let soft = smoothstep(.33,.85,uFrame.fall);
    let steam: vec3f = vec3f(q*5.6,uFrame.time*.55);
    let eddy: f32 = fbm(steam);
    let curl: f32 = fbm(steam*1.77 + vec3f(eddy*3.));
    let front = smoothstep(.86,.99,rim+.15*(eddy-.5)+soft*.35);
    let warp = (vec2f(eddy,curl)-vec2f(.5))*heat*(.009+.14*front);
    var glass: vec3f = textureSampleLevel(sceneColor,clamped,uv + warp,0.).rgb;
    glass.b = textureSampleLevel(sceneColor,clamped,uv + 1.48*warp,0.).b;
    let hot: f32 = heat*(.28 + rim*.71 + .32*eddy);
    let seam = vec3f(1.,.28,.049)*exp(-78.*abs(curl-.62))*smoothstep(.4,1.,hot)*front;
    scene = mix(scene,glass,load)+seam+.26*pow(hot,4.)*vec3f(1.31,.846,.29);
    return mix(scene,vec3f(1.),smoothstep(.82,.992,uFrame.fall+.065*front));
  }
  if(uFrame.nearID==6){
    // Short lateral smear at the two structural breaks.
    let shock: f32 = uFrame.incident.y;
    let stepUV: vec2f = vec2f(.026,.008)*shock;
    scene = mix(scene,.48*textureSampleLevel(sceneColor,clamped,uv + stepUV,0.).rgb + .52*textureSampleLevel(sceneColor,clamped,uv - stepUV,0.).rgb,shock*.59);
    return scene + shock*vec3f(.42,.24,.061)*exp(-length(q - vec2f(-.64,.3))*.94);
  }
  if(uFrame.nearID==7){
    return frost(scene,q,rim);
  }
  if(uFrame.nearID==8){
    return mix(scene,breach(scene,q,aspect),load);
  }
  return scene;
}
