// Viking brightness and MOLA topography, both centred on 0 degrees east.
const marsRadius: f32 = 3390.;
fn marsHeight(uv: vec2f, lod: f32) -> f32 {
  if(!hasElevation(map4)){
    return 0.;
  }
  let h: f32 = atlasSample(map4,uv,lod,1.);
  return 18.*h - 8.5 + 48.*max(0.,h - .75);
}

fn marsIce(uv: vec2f, a: f32) -> f32 {
  let latitude: f32 = abs(uv.y*2. - 1.);
  let edge: f32 = smoothstep(.815,.93,latitude);
  return max(smoothstep(.43,.73,a)*edge,smoothstep(.925,.998,latitude));
}

fn marsRock(uv: vec2f, lod: f32) -> vec3f {
  let a: f32 = select(textureSampleLevel(map4,globe,uv,lod).r*.51,atlasSample(map4,uv,lod,0.),hasElevation(map4));
  let s: f32 = sat((a - .011)*2.10);
  // The Viking mosaic encodes brightness, not true colour. Dark basalt
  // emerges through a brighter ochre dust mantle, with frost at the poles.
  var soil: vec3f = mix(vec3f(.224,.141,.116),vec3f(.709,.335,.174),s);
  soil += vec3f(.108,.129,.112)*smoothstep(.58,1.,s);
  return mix(soil,vec3f(.86,.884,.89)*(.86 + .21*a),marsIce(uv,a));
}

fn marsLight(col: vec3f, normal: vec3f, radial: vec3f, rd: vec3f, light: vec3f, visibility: f32, ao: f32) -> vec3f {
  let up: f32 = dot(radial,light);
  let skyLight: f32 = smoothstep(-.229,.16,up);
  let direct: f32 = pow(sat(dot(normal,light)),.68)*visibility*smoothstep(-.04,.056,up);
  let wall: f32 = 1. - sat(dot(normal,radial));
  let sky: vec3f = mix(vec3f(.029,.045,.082),vec3f(.214,.262,.336),skyLight);
  let bounce: vec3f = vec3f(.332,.145,.069)*skyLight*(wall + .33*sat(up - dot(normal,light)));
  let frost: f32 = smoothstep(.39,.71,col.b);
  let sheen: f32 = min(.65,mineralGlint(normal,rd,light,mix(.86,.36,frost)));
  let reflected: vec3f = vec3f(.24,.186,.156)*sheen + vec3f(.47,.57,.7)*sheen*frost;
  return (col*(sky*(1. - .52*wall) + bounce)*ao + (col*vec3f(.866,.848,.827) + reflected)*direct)*(.57 + .43*ao);
}

// Fine wind ripples and fragments. Coordinates arrive reduced to tile
// space on the CPU, so the sediment stays in place in low flight.
fn marsDust(col: ptr<function,vec3f>, slope: ptr<function,vec2f>, rock: vec3f, grit: vec3f, fines: vec3f, uv: vec2f, t: f32, footprint: f32, frost: f32) {
  let block: f32 = smoothstep(.153,.283,relief(vec4f(rock,1.)));
  let grains: f32 = (grit.b - .45)*.63 + (fines.b - .45)*.85;
  let wind: f32 = dot(uv,vec2f(17.,39.)) + 1.27*sin(dot(uv,vec2f(4.,3.))*2.*PI);
  let phase: f32 = 2.*PI*(wind + .25*sin(2.*PI*dot(uv,vec2f(7.,-1.))) + .19*grit.b);
  // Interrupt the regular bands over stony patches and deflate their
  // contrast before a ripple approaches the pixel spacing.
  let sand = (1.-block)*smoothstep(.24,.61,grit.b+.23*(rock.b-.45));
  let ripple: f32 = (1. - smoothstep(.00004,.00011,footprint))*sand;
  let wave: f32 = sin(phase) + .24*sin(2.*phase);
  var dust: vec3f = mix((*col)*vec3f(.962,1.046,1.15),vec3f(.83,.875,.92),frost);
  var basalt: vec3f = mix(vec3f(.184,.134,.121),vec3f(.61,.405,.292),sat(rock.b*1.24));
  basalt = mix(basalt,vec3f(.718,.737,.78),frost*.73);
  let close: f32 = 1. - smoothstep(.12,.48,t);
  (*col) = mix((*col),mix(dust,basalt,block)*clamp(.967 + grains + .048*wave*ripple,.53,1.44),close);
  (*slope) += close*(vec2f(fines.b - .45,grit.b - .45)*.48 + .085*vec2f(.4,.91)*cos(phase)*ripple);
}

// Dust column between the eye and the first solid surface. Limit the
// integral to the shell so that orbit, limb and ground share one sky.
fn marsAir(bg: vec3f, rd: vec3f, light: vec3f, groundKm: f32, closest: f32) -> vec3f {
  // The first few dozen metres of air are effectively transparent.
  if((groundKm>=0. && groundKm<.065)){
    return bg;
  }
  let up: vec3f = -normalize(uFrame.center[4]);
  let height: f32 = select((length(uFrame.center[4]) - 1.)*marsRadius,uFrame.alt,uFrame.nearID==4);
  let radius: f32 = marsRadius + height;
  let y: f32 = dot(rd,up);
  let mid: f32 = -radius*y;
  if((height>85. && ((mid<=0. || mid>closest + 3500.)))){
    return bg;
  }
  let tangent: f32 = length(cross(up,rd))*radius;
  if(tangent>marsRadius + 85.){
    return bg;
  }
  let halfChord: f32 = sqrt(max(0.,(marsRadius + 85. - tangent)*(marsRadius + 85. + tangent)));
  let a: f32 = max(0.,mid - halfChord);
  let ground: bool = groundKm>=0.;
  let b: f32 = select(min(closest,mid + halfChord),groundKm,ground);
  if(a>=b){
    return bg;
  }
  let span: f32 = b - a;
  var column: f32 = 0.;
  let count: f32 = select(select(7.,4.,uFrame.detail==0),1.,span<2.);
  for(var i=0; i<7; i++){
    if(f32(i)>=count){
      break;
    }
    let d: f32 = a + (f32(i) + .5)*span/count;
    let h: f32 = length(up*radius + rd*d) - marsRadius;
    column += exp(-max(0.,h)*.096);
  }
  column *= span/count;
  let shell: vec3f = normalize(up*radius + rd*mix(a,b,select(.5,.87,ground)));
  let inside: f32 = 1. - smoothstep(0.,42.,height);
  let solar: f32 = mix(dot(shell,light),dot(up,light),inside);
  let daylight: f32 = smoothstep(-.198,.16,solar);
  let alignment: f32 = dot(rd,light);
  let sunset: f32 = exp(-abs(solar)*6.15);
  let twilight: f32 = smoothstep(-.264,.06,solar);
  var dust: vec3f = mix(vec3f(.021,.024,.042),vec3f(.847,.564,.359),twilight);
  dust += vec3f(.128,.186,.215)*daylight;
  dust *= .94 + .12*sat(alignment);
  // Broad wind fronts seen from orbit. Thin ice clouds at high altitude
  // have a cooler colour and drift at a different rate.
  let q: vec3f = shell*uFrame.marsAxes;
  let wind: vec3f = vec3f(.67,.18,-.39)*uFrame.time;
  let front: f32 = fbm(q*13. + wind*.006);
  let storm: f32 = smoothstep(.50,.766,front + .05*(1. - abs(q.y)));
  var optical: f32 = column*(.0085 + .024*storm);
  if((inside>0. && uFrame.nearID==4)){
    // A moving near-ground dust layer. World-space noise cross-fades
    // into the planetary column without dragging across the windscreen.
    let reach: f32 = min(17.,b);
    let eye: vec3f = uFrame.groundX*.5 - wind*.019;
    var local: f32 = 0.;
    // Denser sheets of blowing sand near the ground. Fade them out above
    // the dust layer and use fewer samples in performance mode.
    let taps: f32 = select(4.,2.,uFrame.detail==0);
    for(var i=0; i<4; i++){
      if(f32(i)>=taps){
        break;
      }
      let d: f32 = reach*(f32(i) + .5)/taps;
      let p: vec3f = eye + rd*d*.5;
      let grains: f32 = noise(p) + .42*noise(p*4. - wind*.016);
      let z: f32 = max(0.,height + y*d);
      local += smoothstep(.42,1.11,grains)*exp(-z*.68);
    }
    optical += reach*(.017 + .185*storm)*inside*local/taps;
    if(((uFrame.detail!=0 && height<1.2) && storm>.10)){
      // Short, wind-stretched sheets of suspended fines. Use a shorter
      // integration path than the high dust, with a different drift speed.
      let path: f32 = min(1.45,b);
      let advected: vec3f = uFrame.groundX*4. - wind*.16;
      var sand: f32 = 0.;
      for(var j=0; j<3; j++){
        let d: f32 = path*(f32(j) + .4)/3.;
        let p: vec3f = advected + rd*(d*4.) + up*(y*d*26.);
        let density: f32 = noise(p) + .32*noise(p*4. + wind*.17);
        sand += smoothstep(.56,1.15,density)*exp(-abs(height + y*d)*5.);
      }
      optical += .26*sand*path*smoothstep(.1,.72,storm)*(1. - smoothstep(.46,1.2,height));
    }
  }
  optical *= smoothstep(.065,.235,span);
  var haze: vec3f = mix(dust,vec3f(.905,.53,.27)*(.06 + .94*daylight),storm*.32);
  let trans: f32 = exp(-min(11.,optical));
  let viewSky: f32 = select(inside,0.,ground);
  // Fine airborne dust scatters blue light close to the setting sun.
  let angle: f32 = length(rd - light);
  // Coarser dust scatters blue light into a narrow forward cone. The
  // diffuse ochre component persists much further from the setting sun.
  let pathLight: f32 = smoothstep(-.192,.012,solar + sqrt(max(0.,2.*height/marsRadius)));
  var blue: f32 = exp(-abs(solar)*3.9 - angle*3.68)*twilight;
  blue *= .36 + .64*pathLight;
  haze = mix(haze,vec3f(.54,.707,.879),sat(blue*1.49));
  // Dust brightens sunward, leaving cool, less saturated distant ridges.
  haze *= mix(vec3f(.81,.91,1.03),vec3f(1.16,1.04,.91),pow(sat(alignment),4.)*pathLight);
  var col: vec3f = mix(haze,bg,trans);
  if(viewSky>0.){
    let zenith: vec3f = mix(vec3f(.253,.191,.16),vec3f(.606,.40,.301),daylight);
    var skyDust: vec3f = mix(zenith,haze,exp(-max(y,0.)*3.25));
    skyDust = mix(skyDust,vec3f(.35,.557,.813),sat(blue*1.71));
    if((uFrame.detail!=0 && y>.015)){
      let wisps: vec3f = rd*(3.7/(y + .18)) + wind*.007;
      let highCloud: f32 = fbm(wisps + up*(12.*dot(wisps,up)) + vec3f(noise(wisps*.47)));
      skyDust += vec3f(.08,.082,.1)*smoothstep(.5,.787,highCloud)*smoothstep(.015,.22,y);
    }
    var clearSky: vec3f = mix(bg*.63,skyDust,twilight);
    let disc: f32 = 1. - smoothstep(.014,.017,angle);
    let glow: vec3f = mix(vec3f(1.,.742,.45),vec3f(.644,.82,1.),sunset);
    clearSky += glow*twilight*pathLight*(.754*exp(-angle*8.2) + .92*exp(-angle*46.) + disc*2.75);
    clearSky += vec3f(.115,.247,.49)*blue*exp(-angle*1.9)*sunset;
    col = mix(col,mix(haze,clearSky,trans),viewSky);
  }
  if((height>7. && daylight>.01)){
    let streak: f32 = fbm(q*vec3f(29.,110.,29.) + wind*.019 + vec3f(front*3.));
    let cirrus: f32 = smoothstep(.594,.80,streak)*smoothstep(7.,38.,height);
    col += vec3f(.125,.128,.14)*cirrus*daylight*sat(column*.094)*trans;
  }
  return col;
}
