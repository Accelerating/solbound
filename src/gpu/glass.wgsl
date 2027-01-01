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
  if(((((uFrame.nearID==7 || uFrame.nearID==8)) && uFrame.alt<1850.) && rim>.64)){
    let chill: f32 = (1. - smoothstep(0.,1850.,uFrame.alt))*(1. - smoothstep(.075,.31,uFrame.fall));
    let fog: f32 = noise(vec3f(q*9.,31.));
    let coverage: f32 = smoothstep(.83,1.04,rim + .22*(fog - .5))*chill;
    if(coverage>0.){
      var ice: f32 = fern(rot(.24)*q*3.14 + vec2f(fog*.39)) + .66*fern(rot(.92)*q*7.5 + vec2f(.23) + vec2f(fog*.63));
      sheen += vec3f(.48,.79,.92)*coverage*(.17 + .55*ice);
    }
  }
  return scene + max(vec3f(0.),vec3f(1.) - scene)*sheen*live;
}

fn frost(in_scene: vec3f, q: vec2f, rim: f32) -> vec3f {
  var scene = in_scene;
  let t: f32 = smoothstep(.06,.896,uFrame.fall);
  if(t<=0.){
    return scene;
  }
  let cloud: f32 = fbm(vec3f(q*4.,31.));
  let clump: f32 = noise(vec3f(q*21.,32.));
  let boundary: f32 = mix(rim,length(screen)*.93,.61) + .43*(cloud - .54) + .17*(clump - .5);
  let front: f32 = 1.18 - 1.09*t;
  let film: f32 = smoothstep(front - .16,front + .18,boundary);
  let crystal: f32 = fern(rot(.24)*q*3.14 + vec2f(cloud*.39)) + .66*fern(rot(.92)*q*7.5 + vec2f(.23));
  let grit: f32 = noise(vec3f(q*127.,17.));
  let edge: f32 = exp(-abs(boundary - front)*9.);
  let fog: f32 = film*(.27 + .52*clump + .38*grit);
  let tint: vec3f = vec3f(.52,.806,.886)*(.34 + .37*cloud + uFrame.incident.z*.18);
  scene = mix(scene,tint,sat(fog)*.89);
  scene += vec3f(.49,.81,.9)*(.12 + .58*crystal)*(.56*edge + .32*film);
  return scene*(1. - .68*smoothstep(.52,.989,uFrame.fall))*(1. - smoothstep(.971,.998,uFrame.fall));
}

fn breach(in_scene: vec3f, q: vec2f, aspect: f32) -> vec3f {
  var scene = in_scene;
  let p: f32 = uFrame.fall;
  let blast: f32 = smoothstep(.703,.788,p);
  let point: vec2f = q - vec2f(aspect*.65,.211);
  var angle: f32 = atan2(point.y,point.x);
  var r: f32 = length(point);
  let zig: f32 = noise(vec3f(q*37.,1.))*.012 + noise(vec3f(q*11.,3.))*.045;
  let edge: f32 = abs(sin(9.*angle + 1.7*r + 11.*zig))*r;
  let spokes: f32 = (1. - smoothstep(.001,.019,edge))*exp(-1.7*r);
  let band: f32 = abs(fract(r*6.41 + .23*sin(6.*angle) + 3.42*zig) - .5);
  let web: f32 = (1. - smoothstep(.001,.031,band))*exp(-4.*r);
  let crack: f32 = smoothstep(.488,.575,p)*(spokes + .74*web);
  // Each impact has its own start time. The pits precede the main fracture.
  let grid: vec2f = rot(.174)*q*vec2f(4.,4.7);
  let id: vec2f = floor(grid);
  let seed: f32 = hash(id);
  let pit: vec2f = fract(grid) - vec2f(.16) - .68*vec2f(hash(id + vec2f(9.)),hash(id - vec2f(1.)));
  let size: f32 = .28 + .81*pow(hash(id + vec2f(27.)),3.);
  let dist: f32 = length(pit)/size;
  let split: f32 = abs(sin(atan2(pit.y,pit.x)*(3. + floor(4.*seed)) + 31.*seed + dist*3.));
  let star: f32 = exp(-split*19.)*(1. - smoothstep(.031,.212,dist));
  let chip: f32 = exp(-dist*32.) + .68*exp(-abs(dist - .046)*92.);
  let age: f32 = p - .093 - .69*seed;
  let damage: f32 = step(0.,age)*(chip + star)*(.69 + 1.31*exp(-abs(age)*63.));
  var ice: f32 = 0.;
  for(var i=0; i<3; i++){
    let k: f32 = f32(i);
    var path: vec2f = vec2f(q.x + .16*q.y + uFrame.time*(4.2 + 1.72*k),q.y + .21*q.x);
    path *= vec2f(1.9,66.)*(1. + .61*k);
    let ray: vec2f = fract(path) - vec2f(.5);
    ice += step(.924,hash(floor(path)))*exp(-abs(ray.x)*6. - abs(ray.y)*12.);
  }
  let hole: f32 = smoothstep(0.,.04,blast)*(1. - smoothstep(.0,.092,r - blast*(1.45 + .17*sin(7.*angle) + 5.*zig)));
  scene += vec3f(.58,.836,1.)*(.26 + uFrame.incident.z)*ice;
  scene += vec3f(.72,.88,1.)*(.73 + uFrame.incident.z)*(crack + .54*damage)*(1. - hole);
  if(blast>0.){
    let channel: vec2f = vec2f(point.x,point.y - .245*point.x);
    let spray: vec3f = vec3f(channel*vec2f(1.7,6.8) + vec2f(9.*uFrame.time,0.),uFrame.time*1.62);
    let gas: f32 = fbm(spray);
    let mist: f32 = fbm(spray*2.76 + vec3f(gas*2.63));
    let trail: f32 = exp(-abs(channel.y)*1.41)*smoothstep(-.063,.81,blast);
    let fog: vec3f = vec3f(.45,.736,.958)*(.14 + .78*mist + .54*gas + uFrame.incident.z);
    scene = mix(scene,fog,sat((.66*hole + trail + .49*smoothstep(.8,.978,p))*gas*1.89));
    scene += vec3f(.75,.895,1.)*ice*(.58 + .84*mist)*blast;
    // Airborne shards pass closer than the fractured outer pane.
    let squall: f32 = noise(vec3f(channel*vec2f(.83,17.) + vec2f(16.*uFrame.time,1.8*uFrame.time),uFrame.time));
    scene += blast*vec3f(.147,.229,.311)*squall*(.46 + gas);
    scene = mix(scene,vec3f(.87,.952,1.)*(.53 + .42*gas),smoothstep(.918,1.,p));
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
    scene += vec3f(.41,.52,.68)*uFrame.incident.y*stress*.18;
    return scene*(1. - smoothstep(.974,.981,uFrame.fall));
  }
  if(uFrame.nearID==0){
    let heat: f32 = load*.17 + .83*uFrame.fall;
    let steam: vec3f = vec3f(q*5.6,uFrame.time*2.1);
    let eddy: f32 = fbm(steam);
    let curl: f32 = fbm(steam*1.77 + vec3f(eddy*3.));
    let warp: vec2f = (vec2f(eddy,curl) - vec2f(.5))*heat*(.025 + .14*rim);
    var glass: vec3f = textureSampleLevel(sceneColor,clamped,uv + warp,0.).rgb;
    glass.b = textureSampleLevel(sceneColor,clamped,uv + 1.48*warp,0.).b;
    let hot: f32 = heat*(.28 + rim*.71 + .32*eddy);
    let seam: vec3f = vec3f(1.,.28,.049)*exp(-78.*abs(curl - .62))*smoothstep(.4,1.,hot);
    scene = mix(scene,glass,load) + seam + .26*pow(hot,4.)*vec3f(1.31,.846,.29);
    return mix(scene,vec3f(1.),smoothstep(.773,.986,uFrame.fall));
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
