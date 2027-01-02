// Active regions are shared by the surface bake and the ray/loop intersections.
// Each local frame has its X axis along the pair of magnetic footpoints.
const regionCount: i32 = 12;
const regionPole: array<vec3f,regionCount> = array<vec3f,regionCount>(vec3f(.9522,-.2736,.1356),vec3f(.8896,-.3800,.2533),vec3f(.8794,-.0608,.4721),vec3f(.2883,-.1470,.9462),vec3f(.3260,-.2196,-.9195),vec3f(.7234,-.3375,-.6023),vec3f(.2609,.9648,.0313),vec3f(-.8290,.3335,-.4489),vec3f(-.7805,-.0514,.6230),vec3f(-.1940,.4901,-.8498),vec3f(-.8423,.4934,.2171),vec3f(.5759,-.7422,.3429));
// Tilt, half span, apex height in solar radii.
const regionShape: array<vec3f,regionCount> = array<vec3f,regionCount>(vec3f(-2.878,.057,.046),vec3f(-2.696,.036,.021),vec3f(-2.517,.084,.067),vec3f(-1.911,.129,.137),vec3f(1.679,.081,.074),vec3f(2.934,.092,.06),vec3f(.183,.063,.04),vec3f(-1.76,.073,.051),vec3f(1.741,.105,.12),vec3f(-1.693,.072,.043),vec3f(1.536,.124,.082),vec3f(-.579,.075,.047));
fn solarFrame(pole: vec3f, angle: f32) -> mat3x3f {
  var y: vec3f = normalize(pole);
  let east: vec3f = normalize(cross(vec3f(0,1,0),y));
  var x: vec3f = east*cos(angle) + cross(y,east)*sin(angle);
  return mat3x3f(x,y,cross(x,y));
}

const solarRadius: f32 = 696340.;
// Compress the radiance range like a solar filter. Keep distinct warm
// midtones even where hot plasma is superimposed on the photosphere.
fn solarColor(t: f32) -> vec3f {
  let red: vec3f = mix(vec3f(.115,.014,.009),vec3f(.87,.226,.023),smoothstep(-.28,.34,t));
  let gold: vec3f = mix(red,vec3f(1.055,.727,.237),smoothstep(.18,.66,t));
  return mix(gold,vec3f(1.13,1.065,.86),smoothstep(.58,1.07,t));
}

fn sunFrame(p: vec3f) -> vec3f {
  return p*uFrame.solarAxes;
}

fn solarCells(p: vec3f, w: vec3f, pixelScale: f32) -> f32 {
  var uv: vec3f = p/vec3f(32.);
  let lod: f32 = log2(max(1.,pixelScale*f32(vec2i(textureDimensions(solarMap,0)).y)/32.));
  var value: f32 = 0.;
  if(w.x>0.){
    value += w.x*textureSampleLevel(solarMap,tiled,uv.zy*vec2f(.5,1.),lod).a;
  }
  if(w.y>0.){
    value += w.y*textureSampleLevel(solarMap,tiled,uv.xz*vec2f(.5,1.),lod).a;
  }
  if(w.z>0.){
    value += w.z*textureSampleLevel(solarMap,tiled,uv.yx*vec2f(.5,1.),lod).a;
  }
  return value - .52;
}

fn photosphere(n: vec3f, rd: vec3f, mu: f32) -> vec3f {
  let distanceR: f32 = max(0.,dot(uFrame.center[0],rd) - mu);
  let footprint: f32 = 2.*uFrame.fov*distanceR/(uFrame.size.y*sqrt(max(.045,mu)));
  let q: vec3f = sunFrame(n);
  var w: vec3f = max(abs(q) - vec3f(.39),vec3f(0));
  w *= w;
  w *= w;
  w /= vec3f(dot(w,vec3f(1.)));
  let lod: f32 = log2(max(1.,footprint*f32(vec2i(textureDimensions(solarMap,0)).x)/(2.*PI)));
  let flow: vec3f = vec3f(noise(q*71. + vec3f(uFrame.time*.061)),noise(q*74. - vec3f(uFrame.time*.04)),noise(q*79. + vec3f(21.3))) - vec3f(.5);
  var uv: vec2f = sphereUV(normalize(q + .0026*flow));
  // Longitude repeats. At the poles keep the global field off the opposite
  // edge of the tile (the alpha/granulation channel repeats on both axes).
  let inset: f32 = min(.5,exp2(ceil(lod))*.5/f32(vec2i(textureDimensions(solarMap,0)).y));
  uv.y = clamp(uv.y,inset,1. - inset);
  let map: vec3f = textureSampleLevel(solarMap,tiled,uv,lod).rgb;
  let hot: f32 = map.g;
  var light: f32 = .493 + .63*(map.r - .48) + .43*hot;
  var p: vec3f = q*114. + flow*.83;
  let eddy: f32 = fbm(p + vec3f(uFrame.time*.033)) - .5;
  light += (.41 + .32*hot)*eddy*(1. - smoothstep(.003,.016,footprint));
  let cellsWide = solarCells(p+vec3f(eddy),w,footprint*114.);
  let contrast = 1.-smoothstep(.002,.013,footprint);
  light += (.42+.16*contrast)*cellsWide;
  // Faculae stand out around the foreshortened rim of the disc.
  light += .145*hot*(1.-mu)*contrast*(1.-map.b);
  if(footprint<.003){
    let a: vec3f = q*685. + flow*2.3 + vec3f(eddy);
    let churn: f32 = fbm(a*1.4 + vec3f(uFrame.time*.22)) - .5;
    let cells: f32 = solarCells(a + vec3f(churn*.64),w,footprint*685.);
    var fine: f32 = .3*churn + .92*cells;
    if(footprint<.00048){
      let b: vec3f = a*6.39 + vec3f(churn*2.3);
      let plume: f32 = fbm(b + vec3f(uFrame.time*.32)) - .5;
      fine += (.5*plume + .48*solarCells(b + vec3f(plume),w,footprint*4377.))*(1. - smoothstep(.00009,.00048,footprint));
      if((uFrame.detail!=0 && footprint<.00012)){
        fine += .31*(fbm(b*7.3 + vec3f(plume*4.) + vec3f(uFrame.time*.61)) - .5)*(1. - smoothstep(.00002,.00012,footprint));
      }
    }
    light += fine*(1. - smoothstep(.00048,.003,footprint));
  }
  let limb: f32 = sqrt(mu);
  light += .19*limb - .094;
  light = mix(light,-.21 + .24*eddy,map.b);
  // The cores of hot cells and active regions retain energy above white.
  let core: f32 = smoothstep(.43,1.09,light);
  let surface: vec3f = solarColor(light)*(.68 + .32*limb)*(.96 + .46*core*core + .17*hot);
  // Near the limb the ray grazes a much longer column of the chromosphere.
  let veil: f32 = exp(-mu*9.)*(.78 + eddy*.54);
  return mix(surface,vec3f(1.27,.69,.21),veil);
}

// Intersect each folded sheet of plasma in the local frame of its two
// footpoints. Clip the back of the arch against the opaque photosphere.
fn solarArches(origin: vec3f, ray: vec3f, limit: f32) -> vec3f {
  var emission: vec3f = vec3f(0);
  for(var i=0; i<regionCount; i++){
    let pole: vec3f = regionPole[i];
    let shape: vec3f = regionShape[i];
    let toPole: vec3f = pole - origin;
    let t: f32 = clamp(dot(ray,toPole),0.,limit);
    let delta: vec3f = toPole - t*ray;
    if(dot(delta,delta)>4.*shape.y*shape.y){
      continue;
    }
    let basis: mat3x3f = solarFrame(pole,shape.x);
    var p: vec3f = -toPole*basis;
    var d: vec3f = ray*basis;
    let seed: f32 = 31.*f32(i);
    for(var j=-1; j<=1; j++){
      let layer: f32 = f32(j);
      let tilt: f32 = .35*layer + .21*sin(seed + uFrame.time*.097);
      let incidence: f32 = d.z - d.y*tilt;
      if(abs(incidence)<.025){
        continue;
      }
      let s: f32 = (p.y*tilt + shape.y*.042*layer - p.z)/incidence;
      if((s<=0. || s>limit)){
        continue;
      }
      let pos: vec3f = p + d*s;
      var v: vec2f = pos.xy/shape.yz;
      v.y += shape.y*shape.y*.5/shape.z;
      let rim: f32 = length(v);
      if((v.y<0. || rim>1.8)){
        continue;
      }
      let top: f32 = v.y;
      v.x += top*(.23*sin(seed + .15*uFrame.time) + .12*layer + .09*v.x);
      v.y *= 1. + .21*v.x + .19*layer;
      let angle: f32 = atan2(v.y,v.x);
      let flow: f32 = angle*2.5 + uFrame.time*.32 + seed;
      let wave: f32 = fbm(vec3f(v*3.,uFrame.time*.13 + seed));
      let radius: f32 = length(v) + .24*(wave - .5) + .057*sin(angle*5. + seed + uFrame.time*.21)*top;
      let dist: f32 = abs(radius - .94);
      let twist: f32 = radius + .023*sin(flow*3. + radius*14.) + .04*(wave - .5);
      let fibers: f32 = noise(vec3f(twist*97.,flow + layer,seed));
      let strands: f32 = fbm(vec3f(twist*33.,flow,seed + layer*.3));
      let glow: f32 = exp(-dist*5.)*(.16 + strands);
      // Separate hot strands from the diffuse sheath only while an
      // arch spans enough pixels. The braid follows each moving sheet.
      let width = s*2.*uFrame.fov/(uFrame.size.y*min(shape.y,shape.z));
      let braid = abs(twist-.94-.046*sin(flow*2.+4.*wave));
      let core = exp(-braid*52.)*(1.-smoothstep(.013,.088,width));
      let fire = exp(-dist*10.)*smoothstep(.415,.74,strands+.46*(fibers-.5))+.52*core*(.39+fibers);
      var fade: f32 = smoothstep(.035,.24,abs(incidence))*smoothstep(0.,.12,top);
      fade *= 1. - smoothstep(1.28,1.8,rim);
      fade *= smoothstep(0.,.025*shape.y,min(s,limit - s));
      let pulse: f32 = .42 + .89*smoothstep(.22,.8,noise(vec3f(angle*1.56,seed,uFrame.time*.29)));
      let knots: f32 = smoothstep(.27,.74,fbm(vec3f(v*12.,flow + layer)));
      emission += fade*pulse*(.4 + 1.4*knots)*(vec3f(.55,.142,.026)*glow + vec3f(2.46,1.37,.49)*fire);
    }
  }
  return emission;
}

// The projected tangent is the base of the radial streamers. Their direction
// stays in solar coordinates while the camera banks or slides along the limb.
fn solarCorona(pos: vec3f, rd: vec3f, h: f32, path: f32) -> vec3f {
  // At low altitude, trace through the far side of the corona too. The
  // tangent point alone would collapse into the camera near the horizon.
  let offset: f32 = .218 - max(path,0.);
  let n: vec3f = normalize(pos + rd*.5*(offset + sqrt(offset*offset + .0016)));
  let wind: vec3f = n*(1. + h*.14);
  let plume: f32 = fbm(wind*21. + vec3f(uFrame.time*.044));
  let stream: f32 = fbm(wind*109. + vec3f(plume*2.) - vec3f(uFrame.time*.11));
  let scale: f32 = .01 + plume*plume*.24;
  let ray: f32 = .17 + .91*stream*stream;
  var c: vec3f = vec3f(1.,.39,.092)*ray*exp(-h/scale)*.91;
  c += vec3f(.94,.39,.087)*exp(-h*8.)*.177;
  if(h<.055){
    let jet: f32 = fbm(n*364. + vec3f(plume*6.) + vec3f(uFrame.time*.16));
    let reach: f32 = .001 + .006*stream + .014*pow(jet,3.);
    let glow: f32 = exp(-h/reach)*(1. - smoothstep(.031,.055,h));
    c += vec3f(1.,.49,.14)*glow*(.17 + 1.34*jet);
    c += vec3f(1.,.76,.31)*exp(-h*380.)*.42;
    if(h<.022){
      let jets: vec3f = normalize(n + rd*(.014*plume + .003*stream));
      let tuft: f32 = fbm(jets*189. + vec3f(stream*2.) + vec3f(uFrame.time*.093));
      let fuzz: f32 = fbm(jets*790. + vec3f(tuft*4.) - vec3f(uFrame.time*.28));
      let tips: f32 = smoothstep(.47,.79,tuft + .35*fuzz - 90.*h);
      c += vec3f(1.,.51,.126)*tips*(.11 + .73*fuzz);
    }
  }
  return c*smoothstep(-.15,.19,path)*(1. - smoothstep(.31,.44,h));
}

fn solarAtmosphere(in_c: vec3f, rd: vec3f, limit: f32, disk: bool) -> vec3f {
  var c = in_c;
  let origin: vec3f = -uFrame.center[0];
  let path: f32 = -dot(origin,rd);
  let projected: vec3f = origin + rd*max(0.,path);
  let h: f32 = max(0.,length(projected) - 1.);
  if(h>.44){
    return c;
  }
  if((!disk && path>-.42)){
    c *= 1. - .95*(1. - smoothstep(.0,.44,h))*smoothstep(-.42,.02,path);
    c += solarCorona(sunFrame(projected),sunFrame(rd),h,path);
  }
  if(h<.25){
    let arc: vec3f = solarArches(sunFrame(origin),sunFrame(rd),limit);
    c += arc*(select(1.,.51,disk))*(1. - smoothstep(.21,.25,h));
  }
  return c;
}

// A low arch over the sub-Earth approach. Its feet are fixed in the
// solar frame of the game. Several neighbouring sheets intersect the
// flight path at different heights. Rays behind the photosphere are clipped.
fn solarFilament(in_col: vec3f, rd: vec3f) -> vec3f {
  var col = in_col;
  let radial: vec3f = vec3f(.87155046,-.47511363,.12110671);
  let span: vec3f = vec3f(.26844439,.25569959,-.92873857);
  let basis: mat3x3f = mat3x3f(span,radial,cross(radial,span));
  let ray: vec3f = sunFrame(rd)*basis;
  let eye: vec3f = (sunFrame(-uFrame.center[0]) - radial)*solarRadius*basis;
  if(length(eye)>16700.){
    return col;
  }
  let exposure: f32 = (1. - smoothstep(9800.,16700.,length(eye)))*smoothstep(448.,1640.,uFrame.alt);
  var energy: vec3f = vec3f(0.);
  var opacity: f32 = 0.;
  for(var i=-2; i<=2; i++){
    let sheet: f32 = f32(i);
    let tilt: f32 = .39 + .043*sheet;
    let den: f32 = ray.z + tilt*ray.y;
    if(abs(den)<.001){
      continue;
    }
    let t: f32 = (sheet*116. - eye.z - tilt*(eye.y - 3140.))/den;
    if((t<=0. || t>15000.)){
      continue;
    }
    let hit: vec3f = eye + ray*t;
    if(hit.y<0.){
      continue;
    }
    let xy: vec2f = hit.xy/vec2f(4980.,3070. + 116.*sheet);
    let a: f32 = atan2(xy.y,xy.x);
    var v: f32 = noise(vec3f(a*7. - uFrame.time*.41,sheet,uFrame.time*.21));
    var d: f32 = length(xy) - .96 + .14*(v - .5);
    let twist: f32 = noise(vec3f(a*26. - uFrame.time*1.6,d*21.,sheet*8.));
    d += .055*(twist - .48);
    let taper: f32 = smoothstep(0.,221.,t)*(1. - smoothstep(9400.,15000.,t));
    let tube: vec3f = vec3f(a*68. - uFrame.time*2.8,d*53.,sheet + .12*uFrame.time);
    let eddy: f32 = noise(tube + vec3f(3.6*twist));
    let filament: f32 = noise(tube.yzx*2.85 + vec3f(4.*eddy));
    d += .034*(eddy - .5) + .014*(filament - .5);
    let core: f32 = exp(-abs(d)*23.)*taper;
    let lace: f32 = smoothstep(.28,.84,filament*.44 + eddy*.56);
    energy += core*(vec3f(.374,.094,.017) + vec3f(1.22,.847,.419)*lace*(.38 + twist));
    opacity += taper*exp(-abs(d)*10.)*(.26 + .84*eddy);
  }
  // Backlit cooler filaments stand out even against the bright solar disk.
  col *= exp(-vec3f(.49,1.43,2.34)*exposure*opacity);
  return col + energy*exposure;
}

// At contact there is no opaque floor. Integrate emission and extinction
// through rising columns, continuing in the same field under the reference
// sphere. Compress the travelled depth once the ship is in free fall.
fn solarPlunge(background: vec3f, rd: vec3f) -> vec3f {
  let up: vec3f = sunFrame(-normalize(uFrame.center[0]));
  let ray: vec3f = sunFrame(rd);
  let depth: f32 = max(0.,1. - length(uFrame.center[0]))*solarRadius;
  let heightKm: f32 = uFrame.alt - 1380.*log(1. + depth/1380.);
  let opaque: f32 = 1. - smoothstep(100.,1140.,uFrame.alt);
  let span: f32 = 2300. + uFrame.alt*.57;
  let count: i32 = select(26,14,uFrame.detail==0);
  let stepKm: f32 = span/f32(count);
  let jitter: f32 = .34 + .32*hash(fragCoord.xy);
  var trans: f32 = 1.;
  var emission: f32 = 0.;
  let velocity: f32 = uFrame.time*.26;
  let base: vec3f = up*(solarRadius/830. + heightKm/830. - velocity);
  for(var i=0; i<26; i++){
    if((i>=count || trans<.015)){
      break;
    }
    let t: f32 = (f32(i) + jitter)*stepKm;
    let z: f32 = heightKm + dot(ray,up)*t;
    var p: vec3f = base + ray*(t/830.);
    // The columns are taller than they are wide. Shear the fine structure
    // progressively as it rises through the cooler layer.
    p -= up*.57*dot(p,up);
    p *= 1.38;
    let plume: f32 = noise(p);
    let wave: f32 = noise(p*2.7 + vec3f(plume*1.9) + vec3f(uFrame.time*.076));
    let eddy: vec3f = p*4.8 + vec3f(wave,plume,wave - plume)*1.8;
    let curl: f32 = fbm(eddy);
    let lace: f32 = noise(eddy*4.3 + vec3f(curl*6.2));
    let field: f32 = .54*plume + .24*wave + .22*curl;
    let skin: f32 = exp(-abs(field - .48 + .085*(lace - .5))*36.);
    let density: f32 = .055 + 1.32*smoothstep(.42,.68,field) + .73*skin;
    let gas: f32 = exp(-max(0.,z)*.00264);
    let absorb: f32 = 1. - exp(-stepKm*density*(.00146*gas + .00023*opaque));
    var energy: f32 = .24 + 2.71*(field - .54) + 1.02*(curl - .5) + .23*(lace - .5) + .29*skin;
    energy += .085*gas + .19*uFrame.fall;
    emission += trans*absorb*energy;
    trans *= 1. - absorb;
  }
  // Turbulent backlight revealed through the gaps in the nearer columns.
  let tail: vec3f = base + ray*(span/830.);
  let curl: f32 = fbm(tail*2.1);
  let knot: vec3f = tail*8.4 + vec3f(6.3*curl);
  let knotLight: f32 = fbm(knot);
  let wisp: f32 = fbm(knot*4. + vec3f(knotLight*3.));
  let glow: f32 = .57 + 1.45*(curl - .5) + 1.32*(knotLight - .5) + .73*(wisp - .5);
  let behind: vec3f = mix(background,solarColor(glow + .17*uFrame.fall),opaque);
  let gasColor: vec3f = solarColor(emission/max(.001,1. - trans));
  return mix(background,mix(gasColor,behind,trans),1. - smoothstep(700.,3100.,uFrame.alt));
}
