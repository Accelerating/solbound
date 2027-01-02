// One periodic 72 km relief tile per moon. RG stores a 12-bit height
// in [-1,3] km. B is a second, independent fracture/gravel field sampled
// at successively finer scales. A marks salt, hot rock or flooded basins.
fn grainAt(p: vec2i, k: i32) -> f32 {
  return textureLoad(randMap,(((p + vec2i(k))%k + vec2i(41,83)*k) & vec2i(255)),0).x;
}

fn layerNoise(uv: vec2f, k: i32) -> f32 {
  let p: vec2f = uv*f32(k);
  let i: vec2i = vec2i(floor(p));
  var f: vec2f = fract(p);
  f = f*f*(vec2f(3.) - 2.*f);
  return mix(mix(grainAt(i,k),grainAt(i + vec2i(1,0),k),f.x),mix(grainAt(i + vec2i(0,1),k),grainAt(i + vec2i(1),k),f.x),f.y);
}

fn seam(p: f32) -> f32 {
  return abs(fract(p + .5) - .5);
}

fn bell(x: f32) -> f32 {
  return exp(-x*x);
}

// A separate periodic material tile. It is sampled across different
// footprints from mountainsides to the stones under the landing gear.
// RG = slopes, B = exposed interior or grains, A = patina.
fn fragments(uv: vec2f, cells: i32) -> vec3f {
  let pos: vec2f = uv*f32(cells);
  let cell: vec2i = vec2i(floor(pos));
  let p: vec2f = fract(pos);
  var first: f32 = 4.;
  var second: f32 = 4.;
  var id: f32 = 0.;
  for(var i=0; i<9; i++){
    let offset: vec2i = vec2i(i%3,i/3) - vec2i(1);
    let k: vec2i = cell + offset;
    let randomPair: vec2f = vec2f(grainAt(k,cells),grainAt(k + vec2i(7,13),cells));
    let delta: vec2f = vec2f(offset) + vec2f(.1) + .8*randomPair - p;
    let d: f32 = dot(delta,delta);
    if(d<first){
      second = first;
      first = d;
      id = fract(17.86*randomPair.x + 13.35*randomPair.y);
    }else{
      second = min(second,d);
    }
  }
  return vec3f(sqrt(second) - sqrt(first),sqrt(first),id);
}

fn weathering(uv: vec2f) -> vec4f {
  let warp: vec2f = vec2f(layerNoise(uv,7),layerNoise(uv + vec2f(.45),8)) - vec2f(.5);
  let silt: f32 = layerNoise(uv,153) - .5;
  let dust: f32 = layerNoise(uv*2.,211) - .5;
  let rubble: f32 = layerNoise(uv,62) - .5;
  let p: vec2f = uv + warp*.021 + vec2f(.0031*rubble) + vec2f(.0009*silt);
  let belt: f32 = layerNoise(p,10);
  let patchiness: f32 = layerNoise(p,23);
  let chips: f32 = layerNoise(p,81);
  let chips2: f32 = layerNoise(p,203);
  let slab: vec3f = fragments(p,17);
  let pebble: vec3f = fragments(p + warp*.009,53);
  let exposure: f32 = smoothstep(.18,.79,belt + .41*rubble);
  let fissure: f32 = bell(slab.x*23.);
  let stones: f32 = smoothstep(.055,.2,pebble.x)*(1. - smoothstep(.085,.48,pebble.y));
  let pores: f32 = .66*silt + .34*dust;
  var h: f32;
  var seamMask: f32;
  var age: f32;
  if(uFrame.moonId==10){
    // Sheared brine plates. Dark fractures have a translucent raised lip.
    let fault: f32 = seam(13.*p.x - 21.*p.y + .63*warp.y + .41*patchiness + .026*silt);
    let split: f32 = bell(fault*34.)*smoothstep(.3,.67,patchiness);
    let ice: f32 = slab.z*smoothstep(.0,.12,slab.x);
    seamMask = sat(fissure*(.14 + .86*exposure) + .84*split + .28*bell(pebble.x*21.)*exposure);
    h = .55*ice - .41*seamMask + .23*bell((fault - .08)*23.) + .21*stones + .29*rubble + .13*pores;
    age = .13 + .47*belt + .34*ice + .26*pores - .21*seamMask;
  }else{
    if(uFrame.moonId==11){
      // Broken rafts of black clinker surrounded by powder and cooling seams.
      let raft: f32 = smoothstep(.018,.154,slab.x)*(.38 + .62*slab.z);
      let charred: f32 = exposure*(.61 + .39*slab.z);
      seamMask = sat(fissure*.92 + bell(pebble.x*19.)*.37 + .22*rubble);
      h = raft*.42 + stones*(.31 + .51*charred) + .35*chips + .16*chips2 - .22*seamMask + .091*dust;
      age = sat(.06 + .57*charred + .29*raft + .33*rubble + .28*pores + .15*stones);
    }else{
      if(uFrame.moonId==12){
        // Wind combs the sand between partly embedded rounded cobbles.
        let bed: f32 = sin(2.*PI*(p.x*26. + p.y*9. + .19*patchiness + warp.x));
        let cobbles: f32 = (1. - smoothstep(.03,.39,slab.y))*smoothstep(.04,.13,slab.x);
        seamMask = smoothstep(.18,.53,stones + cobbles)*exposure;
        h = .18*bed + .75*cobbles*exposure + .32*stones + .13*silt + .08*dust;
        age = .59 + .115*bed + .41*pores + .21*(patchiness - .5) - .39*seamMask;
      }else{
        // Soft drifts run across older, harder ribs of exposed blue ice.
        let rib: f32 = seam(p.x*23. + p.y*6. + .47*patchiness + 1.2*warp.x + warp.y);
        let rib2: f32 = seam(p.x*7. - p.y*2. + .77*warp.y + .28*patchiness + .054*chips);
        let wind: f32 = bell((rib - .12)*5.);
        seamMask = sat((.89*bell(rib2*25.) + .54*fissure)*exposure + .12*chips2);
        h = .14*wind*exposure + .26*patchiness + .24*stones*exposure - .32*seamMask + .11*pores;
        age = .37 + .13*wind*exposure + .39*belt + .23*pores - .32*seamMask;
      }
    }
  }
  // The relief tile stays untouched. Add paired fracture shoulders and
  // secondary hairlines to the independent material tile only.
  if(uFrame.moonId==10 || uFrame.moonId==13){
    let broken = smoothstep(.19,.78,patchiness+.33*rubble);
    let split = seam(dot(p,vec2f(8.,-11.))+.47*belt+.056*rubble);
    let vein = bell(split*24.)*broken;
    let shoulder = bell((split-.064)*35.)*broken;
    let frost = smoothstep(.27,.61,belt+.39*silt);
    let pack = select(.59,.96,uFrame.moonId==10);
    seamMask = sat(seamMask+.78*vein*pack+.12*stones);
    h += pack*(.22*shoulder-.34*vein)+.09*frost*chips2;
    age = sat(age+.29*shoulder-.21*vein+.21*(frost-.5));
  }
  let slope: vec2f = -vec2f(dpdx(h),dpdy(h))*.53;
  return vec4f(clamp(vec2f(.5) + slope,vec2f(0.),vec2f(1.)),seamMask,sat(age));
}

fn main() {
  var uv: vec2f = .5*screen + vec2f(.5);
  if(uFrame.layer==1){
    pixel = weathering(uv);
    return;
  }
  if(uFrame.moonId==13){
    uv += vec2f(.38,.175);
  }else{
    if(uFrame.moonId==11){
      uv += vec2f(.18,.195);
    }
  }
  let p: vec2f = screen*36.;
  let warp: vec2f = vec2f(layerNoise(uv,6),layerNoise(uv + vec2f(.42),9)) - vec2f(.5);
  let q: vec2f = uv + .044*warp;
  let rolling: f32 = layerNoise(q,5);
  let rubble: f32 = layerNoise(q,33);
  let a: f32 = layerNoise(q,12);
  let b: f32 = layerNoise(q,71);
  let c: f32 = layerNoise(q,171);
  let rock: f32 = .56*a + .24*rubble + .13*b + .07*c;
  let high: f32 = layerNoise(q,223);
  let fine: f32 = layerNoise(q*3.,203);
  let grit: f32 = .5*rock + .16*b + .1*c + .12*high + .12*fine;
  let ridge: f32 = 1. - abs(2.*rock - 1.);
  var h: f32 = 0.;
  var deposit: f32 = 0.;
  var plate: f32 = .5 + .46*(rock - .5) + .17*(ridge - .8) + .075*(b - .5) + .034*(c - .5) + .016*(fine - .5);
  let region: f32 = 1. - smoothstep(19.,34.,max(abs(p.x),abs(p.y)));
  let broken: f32 = .052*(rubble - .5) + .028*(b - .5) + .012*(c - .5);
  let erosion: f32 = .35*(rock - .5) + .33*(rubble - .5) + .21*(b - .5) + .11*(c - .5);
  if(uFrame.moonId==10){
    // Only the broken crust repeats. Long fractures, their raised lips and
    // the rust deposits follow the same spherical faults at every altitude.
    let floe: vec3f = fragments(uv + .017*warp + vec2f(.003*erosion),47);
    let boundary: f32 = bell(floe.x*12.)*smoothstep(.27,.68,rubble + .15*erosion);
    let slivers: f32 = seam(q.x*12. - q.y*6. + .85*warp.y + .10*(rubble - .5));
    h = .18*(rolling - .5) + .11*(a - .5) + broken - .018*boundary + .22*max(0.,.92 - ridge)*smoothstep(.26,.85,rolling);
    deposit = sat(.41*boundary + .39*erosion + .18*(b - .41));
    plate = .5 + .71*(plate - .5) + .033*(smoothstep(.39,.61,rubble) - .5) + .023*(b - .5) - .061*bell(slivers*22.) + .018*bell((slivers - .064)*29.);
  }else{
    if(uFrame.moonId==13){
      let shear: f32 = warp.x*.51 + .19*warp.y + .11*(a - .5) + .039*(rubble - .5);
      let scar: f32 = seam(uv.x - uv.y*3. + .34*warp.y + .113*a)*22.;
      let depth: f32 = .32;
      let width: f32 = .43;
      let trench: f32 = p.x + .11*p.y + .87 + .12*sin(p.y*1.8) + broken;
      var lane: f32 = seam(uv.x*5. - uv.y*2. + .62*shear + .12*erosion)*13.;
      lane += 1.32*(1. - smoothstep(.2,3.4,length(p))) + .64*smoothstep(.52,.88,rolling);
      let d: f32 = min(lane,mix(8.,abs(trench),region));
      let cut: f32 = 1. - smoothstep(.146,width,d);
      let shoulder: f32 = bell((d - width*.78)*2.55);
      let berm: f32 = bell((d - width)*4.1);
      let plates: f32 = smoothstep(.39,.61,rubble) - .5;
      h = .32*(rolling - .5) + .16*(a - .5) + broken + .109*berm - cut*(depth + .07*plates) + .048*bell((scar - .21)*7.) - .064*bell(scar*9.);
      h += .42*max(0.,.92 - ridge)*smoothstep(.26,.85,rolling);
      deposit = .64*bell(d*.84) + .36*bell(scar*2.6) + .36*cut + .16*(b - .41);
      let splinter: f32 = seam(q.x*12. - q.y*6. + .85*warp.y + .1*(rubble - .5));
      let drift: f32 = sin(2.*PI*(q.y*8. - q.x*6. + .22*warp.x));
      let flute: f32 = seam(uv.x*17. + uv.y*6. + 1.22*warp.x + .83*warp.y + 1.11*erosion);
      let rib: f32 = bell((flute - .22)*5.);
      h += -.18*rolling + .092*erosion + .062*(rib - .46)*smoothstep(.03,.48,d)*smoothstep(.19,.73,a) + .098*shoulder*(.41 + plates) + .32*shoulder*erosion + .16*shoulder*(rubble - .47);
      deposit = sat(.63*deposit + .31*bell(flute*9.)*smoothstep(.37,.69,rolling) + .16*erosion);
      plate = .496 + .27*(rock - .5) + .015*(c - .5) + .009*drift - .036*bell(splinter*19.) + .013*(rib - .42);
    }else{
      if(uFrame.moonId==11){
        // Bake the plain and a mask for small channels. The shield itself is
        // added in body coordinates so the 72 km repeat cannot clone it.
        let v: vec2f = p - vec2f(-3.,8.);
        let d: f32 = length(v) + .49*(rock - .48) + broken;
        let caldera: f32 = 1. - smoothstep(.52,.83,d);
        let az: f32 = atan2(v.y,v.x);
        let channel: f32 = az*10./(2.*PI) + .67*warp.y + .27*rubble + .21*sin(d*1.66) + .35*erosion;
        let flow: f32 = seam(channel);
        let branch: f32 = seam(channel*2. + .42*sin(d*1.1) + .5*erosion);
        let reach: f32 = smoothstep(.35,1.1,d)*(1. - smoothstep(4.1,8.6,d));
        let lava: f32 = max(bell(flow*19.),.78*bell(branch*25.)*smoothstep(.31,.62,a))*reach;
        let apron: f32 = bell(flow*5.)*reach;
        let pits: f32 = 1. - smoothstep(.255,.38,rock);
        h = .72*(rolling - .52) + .26*(a - .51) + broken - .11*pits + .17*(1. - ridge);
        deposit = max(max(.85*lava + .22*apron,caldera),pits*.38 + .48*max(0.,.64 - ridge));
        plate = .5 + (plate - .5)*.57 + .032*(b - .48) - .04*pits + .021*bell((ridge - .64)*14.);
      }else{
        // Flood the depressions at zero height. The shore curves around the
        // approach point, with wind-shaped dunes further inland.
        let basin: f32 = .82*(rolling - .52) + .44*(rock - .48) + broken;
        let bank: f32 = .101*(abs(p.x + .75*sin(1.34*p.y) + .38) - 1.54) + .031*p.y + .17*warp.y + .134*(rock - .53);
        h = mix(basin,bank,region*(1. - smoothstep(6.,14.,length(p))));
        let sand: f32 = seam(uv.x*36. + uv.y*14. + 1.61*warp.x + .53*warp.y + .27*rubble);
        h += .103*(bell(sand*5.) - .31)*smoothstep(.02,.27,h);
        h += .09*erosion*bell(h*9.) + .046*(b - .5)*bell(h*13.);
        deposit = 1. - smoothstep(-.03,.18,h);
        plate = .49 + .25*(rock - .5) + .043*sin(6.28318*(uv.x*8. + uv.y*3. + warp.x));
      }
    }
  }
  // Isolated blocks on top of the smaller displacement layers. Keep
  // their support continuous at cell boundaries and use the same B
  // channel for cockpit height, landing checks and visible silhouettes.
  let block: vec3f = fragments(uv + .004*warp + vec2f(.0011*erosion),21);
  let field: f32 = smoothstep(.26,.73,rubble + .36*(rolling - .5));
  let extent: f32 = .257 + .146*(block.z - .5);
  let chip: f32 = block.y + .082*(c - .5) + .037*(high - .5) + .116*(b - .5);
  let cap: f32 = 1. - smoothstep(.36*extent,extent,chip);
  var stone: f32 = cap*smoothstep(.02,.2,block.x)*smoothstep(.42,.74,block.z);
  stone *= .45 + .44*c + .21*ridge;
  if(uFrame.moonId==13){
    plate += .176*stone*field;
  }else{
    if(uFrame.moonId==11){
      plate += .183*stone*(.18 + .82*field);
    }else{
      if(uFrame.moonId==12){
        plate += .127*stone*field;
      }else{
        plate += .194*stone*field;
      }
    }
  }
  // A wind-scoured terrace along the landing path. Keep the rough
  // shoulders, with quieter relief down to the scale of individual feet.
  plate = mix(.5,plate,smoothstep(.61,3.2,length(p)));
  let code: f32 = floor(sat((h + 1.)*.25)*4095. + .5);
  pixel = vec4f(floor(code/16.)/255.,wrap1(code,16.)/15.,sat(plate + .012*(grit - .5)),sat(deposit));
}
