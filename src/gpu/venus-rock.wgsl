// Seamless relief, evaluated once on the GPU. All lattice counts are integral.
fn field(p: vec2f, cells: vec2f) -> f32 {
  var f: vec2f = fract(p*cells);
  let i: vec2f = floor(p*cells);
  f = f*f*(vec2f(3.) - 2.*f);
  var a: vec2f = wrap2(i,cells);
  let b: vec2f = wrap2(i + vec2f(1.),cells);
  return mix(mix(hash(a),hash(vec2f(b.x,a.y)),f.x),mix(hash(vec2f(a.x,b.y)),hash(b),f.x),f.y);
}

fn grain(p: vec2f, cells: f32) -> f32 {
  return field(p,vec2f(cells));
}

// Fracture a cooled flow into plates. The two closest sites give the
// distance to a joint, the nearest site also sets ledge tilt and weathering.
fn plates(uv: vec2f, count: vec2f, seed: f32) -> vec3f {
  var p: vec2f = uv*count;
  let cell: vec2f = floor(p);
  var f: vec2f = fract(p);
  var delta: vec2f = vec2f(0.);
  var first: f32 = 8.;
  var second: f32 = 8.;
  var id: f32 = 0.;
  for(var j=-1; j<=1; j++){
    for(var i=-1; i<=1; i++){
      let o: vec2f = vec2f(f32(i),f32(j));
      let label: vec2f = wrap2(cell + o,count) + vec2f(seed);
      let site: vec2f = vec2f(.09) + .82*vec2f(hash(label),hash(label + vec2f(11.17)));
      let v: vec2f = f - o - site;
      let d: f32 = dot(v,v);
      if(d<first){
        second = first;
        first = d;
        delta = v;
        id = hash(label + vec2f(5.35));
      }else{
        second = min(second,d);
      }
    }
  }
  let gap: f32 = sqrt(second) - sqrt(first);
  let angle: f32 = id*173.;
  let tilt: f32 = dot(delta,vec2f(cos(angle),sin(angle)));
  let top: f32 = .28 + .5*id + .31*tilt;
  return vec3f(gap,top,id);
}

fn main() {
  let uv: vec2f = screen*.5 + vec2f(.5);
  // Deformed highlands alternate with smoother lava plains.
  let bend: vec2f = vec2f(grain(uv,5.),grain(uv + vec2f(.38),7.)) - vec2f(.5);
  var p: vec2f = uv + .058*bend + .006*vec2f(grain(uv,27.),grain(uv + vec2f(.75),34.));
  let base: f32 = grain(p,5.);
  var folds: f32 = 0.;
  var a: f32 = .33;
  for(var i=0; i<6; i++){
    let n: f32 = field(p,vec2f(11.,23.)*exp2(f32(i)));
    let ridge: f32 = 1. - abs(2.*n - 1.);
    folds += ridge*ridge*a;
    a *= .46;
    p = vec2f(p.y,-p.x) + vec2f(.24);
  }
  let lava: f32 = field(uv + .026*bend,vec2f(33.,10.));
  var h: f32 = .11 + .32*base + (.13 + .71*smoothstep(.23,.77,base))*folds + .075*lava;
  h += .0023*sin(h*167. + 2.*lava);
  let code: f32 = floor(sat(h)*4095. + .5);
  // Slightly curved fracture boundaries, partially buried in granular fines.
  let chips: f32 = grain(uv,153.);
  let fines: f32 = grain(uv,497.);
  let fracture: vec2f = uv + .013*bend + .0024*vec2f(grain(uv,46.),grain(uv + vec2f(.24),72.)) + .0011*vec2f(chips,fines);
  let slab: vec3f = plates(fracture,vec2f(10.,18.),7.);
  let rubble: vec3f = plates(fracture + vec2f(.27),vec2f(36.,48.),26.);
  let joint: f32 = smoothstep(.007,.065 + .087*chips,slab.x);
  let fill: f32 = smoothstep(.29,.68,.59*lava + .41*grain(uv + vec2f(.3),5.) + .24*(chips - .5));
  let crown: f32 = smoothstep(.053,.265,rubble.x)*smoothstep(.55,.98,rubble.z);
  let split: f32 = smoothstep(.005,.084,rubble.x);
  let crust: f32 = slab.y*joint*(.93 + .07*split);
  let stone: f32 = crown*(.09 + .58*fill);
  let relief: f32 = .065 + mix(.19,crust*.73,.98 - .92*fill) + stone*(1. - .36*joint) + .047*chips + .019*fines;
  var tint: f32 = .48 + .31*(joint - .82)*(1. - .85*fill) + .12*(slab.z - .5) + .19*(chips - .5) + .23*(fines - .5);
  tint += .14*stone - .076*(1. - split) + .035*sin(crust*86. + chips*1.7);
  // Deposit ochre fines on the sheltered side of basalt joints. Only
  // change patina, keeping every channel used for collision intact.
  let jointEdge = joint*(1.-joint)*4.;
  let oxidized = smoothstep(.25,.74,lava+.18*bend.y);
  tint += .19*jointEdge*(oxidized-.17)+.11*(oxidized-.5)-.16*(1.-joint)*(1.-fill);
  pixel = vec4f(floor(code/16.)/255.,wrap1(code,16.)/15.,sat(relief),sat(tint));
}
