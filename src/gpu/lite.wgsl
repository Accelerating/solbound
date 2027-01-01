// One offscreen pass per map. Only the seeded randMap from sky.glsl is sampled.
// Evaluate weather and continents in unit sphere coordinates to close the seam.
fn ridge(p: vec3f) -> f32 {
  return 1. - abs(2.*fbm(p) - 1.);
}

fn continents(n: vec3f, night: bool) -> vec3f {
  var q: vec3f = n + .24*vec3f(fbm(n*3.),fbm(n*5. + vec3f(16.)),fbm(n*4. + vec3f(7.)));
  var h: f32 = fbm(q*2.65 + vec3f(35.2)) + .15*(fbm(n*31.) - .5);
  let latitude: f32 = abs(n.y);
  let land: f32 = smoothstep(.535,.55,h);
  let ice: f32 = smoothstep(.9,.96,latitude + .14*(fbm(n*19.) - .5));
  if(night){
    let settlement: f32 = smoothstep(.52,.76,fbm(n*28. + vec3f(9.)))*(1. - smoothstep(.55,.71,h));
    let streets: f32 = smoothstep(.54,.84,noise(n*267.) + .21*noise(n*85.));
    return vec3f(land*(1. - ice)*settlement*streets);
  }
  let sand: f32 = smoothstep(.2,.37,latitude)*smoothstep(.0,.21,.62 - latitude);
  let arid: f32 = smoothstep(.42,.74,fbm(q*10.) + .18*sand);
  var soil: vec3f = mix(vec3f(.105,.215,.095),vec3f(.74,.57,.36),arid);
  let mountain: f32 = smoothstep(.59,.76,h + .09*(ridge(n*54.) - .5));
  soil = mix(soil,vec3f(.87,.85,.8),mountain)*(.68 + .59*noise(n*121.));
  let ocean: vec3f = mix(vec3f(.045,.126,.36),vec3f(.105,.51,.66),smoothstep(.475,.548,h));
  return mix(mix(ocean,soil,land),vec3f(.91,.94,.98),ice);
}

fn clouds(n: vec3f) -> f32 {
  var q: vec3f = n + .19*vec3f(fbm(n*4.),fbm(n*5. + vec3f(18.)),fbm(n*7. + vec3f(5.)));
  let parts1 = rot(.23*sin(10.*q.y) + .12*noise(n*8.))*q.xz;
  q.x = parts1.x;
  q.z = parts1.y;
  let fronts: f32 = fbm(q*vec3f(9.,19.,9.));
  let billows: f32 = fbm(q*43.);
  return smoothstep(.42,.74,fronts + .52*(billows - .49))*(.35 + .82*billows);
}

// Stratified craters. Return the signed rim profile and fresh ejecta.
fn basin(uv: vec2f, count: f32, seed: f32) -> vec2f {
  let p: vec2f = uv*vec2f(count,count*.5) + vec2f(seed);
  var cell: vec2f = floor(p);
  cell.x = wrap1(cell.x,count);
  var local: vec2f = fract(p) - vec2f(.5);
  let offset: vec2f = vec2f(hash(cell + vec2f(seed)),hash(cell + vec2f(seed) + vec2f(7.))) - vec2f(.5);
  let radius: f32 = .07 + .29*hash(cell + vec2f(11.));
  var d: f32 = length(local - offset*(.77 - 1.8*radius))/radius;
  let rim: f32 = exp(-17.*abs(1. - d));
  let floorH: f32 = 1. - smoothstep(.5,1.,d);
  let fresh: f32 = hash(cell + vec2f(5.));
  return vec2f(.41*rim - floorH,rim*.47 + exp(-4.*abs(d - 1.))*.47 - floorH*.25)*fresh;
}

fn rock(n: vec3f, uv: vec2f) -> vec3f {
  let p: vec2f = uv + vec2f((fbm(n*12.) - .5)*.006);
  var scars: vec2f = basin(p,21.,4.) + .58*basin(p,51.,5.) + .34*basin(p,129.,1.) + .19*basin(p,260.,21.);
  scars *= 1. - smoothstep(.92,1.,abs(n.y));
  let base: f32 = fbm(n*4. + vec3f(19.));
  let hills: f32 = fbm(n*34.);
  let grain: f32 = noise(n*297.);
  if(uFrame.layer==11){
    return vec3f(.52 + .62*(base - .49) + .26*(hills - .49) + .016*(grain - .5) + scars.x*.21);
  }
  let maria: f32 = (1. - smoothstep(.33,.54,base))*.082;
  let mineral: f32 = .49 - maria + .44*(hills - .48) + .12*(grain - .5) + .31*scars.y;
  return vec3f(1.015,1.,.97)*mineral;
}

// The two halves of map9 share the same basin masks, ridges and crater rims.
// Sketch the broad near-side plains with overlapping spherical caps.
fn lunarField(n: vec3f, uv: vec2f, height: bool) -> f32 {
  var q: vec3f = n + .085*(vec3f(fbm(n*12.),fbm(n*9. + vec3f(.4)),fbm(n*14. + vec3f(31.))) - vec3f(.5));
  var d: f32 = length(q - vec3f(-.25,.55,.80)) - .325;
  d = min(d,length((q - vec3f(-.72,.23,.66))*vec3f(1.,.66,1.)) - .29);
  d = min(d,length(q - vec3f(-.35,-.31,.89)) - .24);
  d = min(d,length(q - vec3f(.28,.46,.84)) - .194);
  d = min(d,length(q - vec3f(.49,.13,.86)) - .235);
  d = min(d,length(q - vec3f(.85,.30,.43)) - .147);
  d = min(d,length(q - vec3f(.77,-.13,.61)) - .17);
  let mountains: f32 = fbm(n*24.) - .5;
  let mare: f32 = 1. - smoothstep(-.055,.045,d + .21*mountains);
  let grain: f32 = fbm(n*103.) - .5;
  let p: vec2f = uv + vec2f(mountains,grain)*.003;
  // Large basins are worn down and partly buried. Reserve the bright rims
  // for smaller, more recent impacts embedded in the highland relief.
  let old: vec2f = basin(p,23.,4.) + .69*basin(p,47.,5.);
  let fresh: vec2f = basin(p,95.,16.) + .61*basin(p,185.,2.) + .35*basin(p,370.,7.);
  var scars: vec2f = old*vec2f(.49,.19) + fresh*vec2f(.44,.76);
  scars *= (1. - smoothstep(.87,1.,abs(n.y)))*(1. - .72*mare);
  if(height){
    let km: f32 = 1.2 + 4.*(fbm(n*4. + vec3f(17.)) - .5) + 7.9*mountains + 2.35*grain;
    return (10. + mix(km,-2.9 + mountains,mare) + 6.2*scars.x)/21.;
  }
  // A spray of radial ejecta across the southern highlands.
  let delta: vec3f = n - vec3f(-.14,-.69,.71);
  let r: f32 = length(delta);
  let rays: f32 = pow(noise(delta/vec3f(max(.001,r))*28.),4.)*exp(-r*4.);
  return .605 - .238*mare + .23*mountains + .22*grain + .24*scars.y + .41*rays;
}

// Approximate the Tharsis rise and its shield volcanoes in map space.
// The procedural brightness and elevation share the calderas and rifts.
fn shield(p: vec2f, center: vec2f, radius: f32) -> f32 {
  var d: f32 = length((p - center)*vec2f(.96,1.))/radius;
  return pow(max(0.,1. - d),1.4) - .21*(1. - smoothstep(.055,.145,d));
}

fn martianField(n: vec3f, uv: vec2f, height: bool) -> f32 {
  let p: vec2f = (uv - vec2f(.5))*vec2f(360.,-180.);
  let grit: f32 = fbm(n*119.) - .5;
  let reliefNoise: f32 = fbm(n*12.) - .5;
  let rise: f32 = 1. - smoothstep(8.,39.,distance(p,vec2f(-108.,2.)));
  let lava: f32 = 19.6*shield(p,vec2f(-133.8,18.65),6.8) + 12.6*shield(p,vec2f(-104.,11.8),5.) + 10.8*shield(p,vec2f(-113.,.8),4.) + 11.4*shield(p,vec2f(-121.,-8.8),5.);
  let axis: f32 = p.y + 10. + .153*(p.x + 70.) + .73*sin(p.x*.44) + 2.*grit;
  let gorge: f32 = min(abs(axis),abs(axis - 3. + 1.9*sin(.17*p.x)));
  let rift: f32 = (1. - smoothstep(.4,2.6,gorge))*(1. - smoothstep(16.,32.,abs(p.x + 68.)));
  let upland: f32 = 1. - smoothstep(-.1,.41,n.y + reliefNoise*.51);
  var scars: vec2f = basin(uv,41.,8.) + .69*basin(uv,96.,4.) + .32*basin(uv,208.,9.);
  scars *= upland*(1. - smoothstep(.88,1.,abs(n.y)));
  if(height){
    var h: f32 = -3.84 + upland*5.1 + reliefNoise*6.7 + grit*1.5 + scars.x*3.3;
    h += rise*5.75 + lava - rift*7.2;
    return min((h + 8.5)/18.,.75 + (h - 5.)/66.);
  }
  let mineral: f32 = fbm(n*4. + vec3f(.74*fbm(n*17.)));
  let a: f32 = .14 + .25*smoothstep(.33,.68,mineral) + .28*reliefNoise + .17*grit;
  return mix(a + .075*scars.y - .094*rift + .005*lava,.78,smoothstep(.965,.997,abs(n.y) + grit*.05));
}

fn belts(n: vec3f) -> vec3f {
  if(uFrame.layer==5){
    // Long waves steer the belts. Finer eddies vary their colour without
    // introducing jagged boundaries on the generated 1024-pixel map.
    var jet: vec3f = n*vec3f(10.,18.,10.);
    let shear: f32 = .72*noise(jet) + .28*noise(jet.yzx*1.94 + vec3f(8.));
    let parts2 = rot(.23*(shear - .5))*jet.xz;
    jet.x = parts2.x;
    jet.z = parts2.y;
    let flow: vec3f = jet*1.76 + vec3f(shear*2.2);
    let folds: f32 = .66*noise(flow) + .34*noise(flow.zxy*2.14 + vec3f(6.7));
    let wisps: f32 = fbm(flow*vec3f(1.9,4.8,1.9) + vec3f(folds*3.7)) - .5;
    var local: vec3f = n;
    let parts3 = rot(spotCenter.x)*local.xz;
    local.x = parts3.x;
    local.z = parts3.y;
    let parts4 = rot(spotCenter.y)*local.yz;
    local.y = parts4.x;
    local.z = parts4.y;
    let xy: vec2f = spotPosition(local);
    let r: f32 = select(10.,length(xy),local.z>0.);
    // Pull the sample toward the centre so adjacent belts bend outwards.
    let bend: f32 = 1. - smoothstep(.48,2.45,r);
    var lat: f32 = n.y + .062*(shear - .5) + .042*(folds - .5);
    lat = mix(lat,sin(spotCenter.y),bend*.56);
    let bands: f32 = .69*noise(vec3f(lat*41.,8.,3.)) + .31*noise(vec3f(lat*105.,7.,14.));
    let tint: f32 = .5 + .87*(bands - .5) + .42*(folds - .5) + .27*wisps;
    let tropical: f32 = 1. - smoothstep(.043,.108,abs(abs(lat) - .205));
    let temperate: f32 = 1. - smoothstep(.015,.054,abs(abs(lat) - .439));
    let belt: f32 = smoothstep(.32,1.12,tint + .34*tropical + .21*temperate);
    var c: vec3f = mix(vec3f(.78,.802,.804),vec3f(.67,.549,.44),belt);
    c = mix(c,vec3f(.647,.61,.56),smoothstep(.44,.67,abs(lat)));
    c = mix(c,vec3f(.53,.558,.55),smoothstep(.73,.98,abs(lat)));
    if(r<1.8){
      let swirl: vec2f = rot(-3.2/(.75 + r*r))*xy;
      let curl: f32 = fbm(vec3f(swirl*3.2,6.3)) - .5;
      let edge: f32 = r + curl*.28;
      let patchColor: vec3f = mix(vec3f(.737,.616,.513),vec3f(.784,.746,.688),smoothstep(.65,1.22,edge));
      c = mix(c,patchColor + vec3f(curl*.115),1. - smoothstep(1.01,1.69,edge));
    }
    return c + vec3f(.148*wisps) + vec3f(.09*(folds - .5));
  }
  var lat: f32 = n.y;
  var q: vec3f = n;
  let parts5 = rot(.14*sin(23.*q.y) + .17*fbm(n*7.))*q.xz;
  q.x = parts5.x;
  q.z = parts5.y;
  let f: f32 = fbm(q*vec3f(13.,45.,13.));
  let t: f32 = lat + (f - .5)*.022;
  let zones: f32 = .51*noise(vec3f(t*15.,7.,.1)) + .34*noise(vec3f(t*43.,3.,9.)) + .15*noise(vec3f(t*208.,7.,8.));
  if(uFrame.layer==7){
    return vec3f(.65,.845,.89)*(.898 + .072*zones + .079*f + .048*t);
  }
  // Saturn's high haze mutes the belts, with a broad bright equatorial
  // zone, a honey-coloured mid-latitude belt and cooler polar caps.
  let tropics: f32 = 1. - smoothstep(.075,.31,abs(t + .041));
  var haze: vec3f = mix(vec3f(.808,.69,.55),vec3f(.984,.88,.697),tropics);
  haze = mix(haze,vec3f(.648,.628,.557),smoothstep(.49,.98,abs(t)));
  return haze + vec3f(.174*(zones - .5)) + vec3f(.052*(f - .5));
}

fn main() {
  var uv: vec2f = screen*.5 + vec2f(.5);
  let height: bool = uv.y>=.5;
  if((uFrame.layer==4 || uFrame.layer==9)){
    uv.y = fract(uv.y*2.);
  }
  let angle: vec2f = vec2f((uv.x - .5)*2.,.5 - uv.y)*PI;
  let n: vec3f = vec3f(sin(angle.x)*cos(angle.y),sin(angle.y),cos(angle.x)*cos(angle.y));
  var c: vec3f;
  if(uFrame.layer==0){
    c = vec3f(0);
  }else{
    // No external survey in this edition.
    if(uFrame.layer==9){
      c = vec3f(lunarField(n,uv,height));
    }else{
      if((uFrame.layer==1 || uFrame.layer==11)){
        c = rock(n,uv);
      }else{
        if((uFrame.layer==3 || uFrame.layer==8)){
          c = continents(n,uFrame.layer==8);
        }else{
          if(uFrame.layer==10){
            c = vec3f(clouds(n));
          }else{
            if(uFrame.layer==2){
              var q: vec3f = n;
              let parts6 = rot(n.y*1.7 + .38*fbm(n*7.))*q.xz;
              q.x = parts6.x;
              q.z = parts6.y;
              let m: f32 = fbm(q*vec3f(6.,17.,6.)) + .33*fbm(q*52.);
              // Leave headroom for the separate convective cells and high haze.
              c = mix(vec3f(.735,.59,.32),vec3f(1.,.848,.624),smoothstep(.245,.96,m));
            }else{
              if(uFrame.layer==4){
                c = vec3f(martianField(n,uv,height));
              }else{
                c = belts(n);
              }
            }
          }
        }
      }
    }
  }
  pixel = vec4f(c,1.);
}
