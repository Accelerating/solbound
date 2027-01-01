// One repeatable relief field and a two-channel slope field for wind waves.
// All frequencies repeat on integer boundaries, including displaced samples.
fn landNoise(uv: vec2f, count: f32) -> f32 {
  let p: vec2f = uv*count;
  var f: vec2f = fract(p);
  f = f*f*(vec2f(3.) - 2.*f);
  let i: vec2f = wrap2(floor(p),vec2f(count));
  let j: vec2f = wrap2(i + vec2f(1.),vec2f(count));
  return mix(mix(hash(i),hash(vec2f(j.x,i.y)),f.x),mix(hash(vec2f(i.x,j.y)),hash(j),f.x),f.y);
}

fn main() {
  let uv: vec2f = screen*.5 + vec2f(.5);
  let bend: vec2f = vec2f(landNoise(uv,6.),landNoise(uv + vec2f(.17),7.)) - vec2f(.5);
  var v: vec2f = uv + .072*bend + .009*vec2f(landNoise(uv,32.),landNoise(uv + vec2f(.27),37.));
  var ridge: f32 = 0.;
  var amplitude: f32 = .44;
  var weight: f32 = 1.;
  for(var i=0; i<8; i++){
    var f: f32 = landNoise(v,5.*exp2(f32(i)));
    let crest: f32 = 1. - abs(f*2. - 1.);
    ridge += crest*crest*amplitude*weight;
    weight = .28 + .72*mix(weight,crest,.76);
    amplitude *= .544;
    v = vec2f(-v.y,v.x) + vec2f(.137);
  }
  let hills: f32 = landNoise(uv + .03*bend,4.);
  let h: f32 = .038 + .26*hills + ridge*(.27 + .79*hills);
  let code: f32 = floor(4095.*sat(h) + .5);
  // An irregular spectrum of choppy wave slopes, steeper at their crests.
  var slope: vec2f = vec2f(0);
  for(var i=0; i<23; i++){
    let j: f32 = f32(i);
    let theta: f32 = hash(vec2f(j,16.))*3.14;
    let d: vec2f = vec2f(cos(theta),sin(theta));
    let k: vec2f = floor(d*(6. + j*1.75) + vec2f(.5));
    let phase: f32 = (dot(k,uv) + hash(vec2f(j,3.3)))*2.*PI;
    slope += d*(sin(phase) + .39*sin(2.*phase) + .14*sin(3.*phase));
  }
  pixel = vec4f(floor(code/16.)/255.,wrap1(code,16.)/15.,vec2f(.5) + .077*slope);
}
