// Bake one seamless material for rocky landings. RG stores a signed slope,
// B a mineral tint and A the shaded contact around the foot of a chip.
// Wrap the random seed, keeping distances local across the tile boundary.
fn chips(uv: vec2f, period: f32, seed: vec2f) -> vec4f {
  let p = uv*period;
  let cell = floor(p);
  let f = fract(p);
  var nearest = 8.;
  var second = 8.;
  var center = vec2f(0.);
  var other = vec2f(0.);
  var mineral = 0.;
  for(var y=-1; y<=1; y++){
    for(var x=-1; x<=1; x++){
      let offset = vec2f(f32(x),f32(y));
      let id = wrap2(cell+offset,vec2f(period))+seed;
      let jitter = vec2f(hash(id),hash(id+vec2f(9.1,11.3)));
      let delta = offset+vec2f(.14)+.72*jitter-f;
      let d = dot(delta,delta);
      if(d<nearest){
        second = nearest;
        other = center;
        nearest = d;
        center = delta;
        mineral = hash(id+vec2f(31.7,6.5));
      }else if(d<second){
        second = d;
        other = delta;
      }
    }
  }
  let edge = other-center;
  let inv = inverseSqrt(max(dot(edge,edge),.0001));
  let gap = .5*(second-nearest)*inv;
  let bevel = 1.-smoothstep(.02,.18,gap);
  let rock = smoothstep(.14,.62,mineral+gap-.22);
  let face = mix(-center,edge*inv,bevel);
  let rim = 1.-smoothstep(.0,.085,gap);
  let tilt = vec2f(mineral-.5,fract(mineral*19.)-.5);
  let slope = rock*(face*.68+tilt*.29);
  return vec4f(slope,rock*(fract(mineral*7.3)-.5),rim*rock);
}

fn main(){
  let uv = screen*.5+vec2f(.5);
  // Periodic warping breaks straight edges without separating the colour
  // boundary from its bevel. Keep both sizes below the atlas Nyquist limit.
  let warp = textureSampleLevel(randMap,tiled,uv,0.).rg-vec2f(.5);
  let a = chips(uv+.0028*warp,47.,vec2f(5.,31.));
  let b = chips(uv.yx,139.,vec2f(48.,7.)).yxzw;
  let grains = hash(floor(fragCoord.xy))-.5;
  let mixSlope = a.xy+.58*b.xy+.24*warp;
  pixel = vec4f(vec2f(.5)+.5*mixSlope,.5+.67*a.z+.48*b.z+.26*grains,a.w+.6*b.w);
}
