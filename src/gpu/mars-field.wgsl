// Periodic fields for eroded mesas (RG), wind-shaped dunes (B) and
// exposed strata (A). Bake once on arrival. No per-step noise synthesis.
fn lattice(cell: vec2i) -> f32 {
  // Integer hash avoids floating-point contraction changing the last
  // bit across a fract() boundary in neighbouring shader expressions.
  let p: vec2u = vec2u(cell);
  var h: u32 = p.x*1597334677u + p.y*3812015801u + 2798796415u;
  h = ((h ^ ((h >> 16u))))*2246822519u;
  h = ((h ^ ((h >> 13u))))*3266489917u;
  return f32((h >> 8u))/16777216.;
}

fn sediment(uv: vec2f, k: f32) -> f32 {
  let p: vec2f = uv*k;
  var f: vec2f = fract(p);
  // Both cells sharing a corner must hash the exact same coordinates.
  let period: i32 = i32(k);
  let a: vec2i = (vec2i(floor(p)) + vec2i(period))%period;
  let b: vec2i = (a + vec2i(1))%period;
  f = f*f*(vec2f(3.) - 2.*f);
  return mix(mix(lattice(a),lattice(vec2i(b.x,a.y)),f.x),mix(lattice(vec2i(a.x,b.y)),lattice(b),f.x),f.y);
}

fn main() {
  let p: vec2f = vec2f(.5) + .5*screen;
  let warp: vec2f = vec2f(sediment(p,7.),sediment(p + vec2f(.47),9.)) - vec2f(.5);
  let grit: vec2f = vec2f(sediment(p,68.),sediment(p + vec2f(.3),53.)) - vec2f(.5);
  let q: vec2f = p + warp*.061 + grit*.006;
  var rock: f32 = 0.;
  var ridge: f32 = 0.;
  var w: f32 = .48;
  for(var i=0; i<8; i++){
    let n: f32 = sediment(q,6.*exp2(f32(i)));
    rock += w*n;
    ridge += w*(1. - abs(n*2. - 1.));
    w *= .53;
  }
  let bench: f32 = rock + .11*(ridge - .5);
  let bluff: f32 = smoothstep(.48,.586,bench) + .36*smoothstep(.602,.67,bench);
  let band: f32 = sin(bench*104. + grit.x*.6);
  var h: f32 = 7.4*(rock - .5) + 4.8*(ridge - .5) + 11.9*(bluff - .53) + .135*band;
  let code: f32 = floor(sat((26. + h)/44.)*4095. + .5);
  // Windward slopes rise gradually. Leeward slip faces break at the crest.
  let flow: f32 = sediment(p + warp*.03,6.) + .24*sediment(q,17.);
  let wave: f32 = 4.*p.x + 10.*p.y + 1.96*flow + .05*grit.x;
  let phase: f32 = fract(wave);
  var dune: f32 = min(phase/.74,(1. - phase)/.26);
  dune *= 1. - smoothstep(.365,.546,bench);
  let colour: f32 = .345 + .15*bluff + .056*band + .22*(ridge - .5) + .14*grit.y;
  pixel = vec4f(floor(code/16.)/255.,wrap1(code,16.)/15.,dune,colour);
}
