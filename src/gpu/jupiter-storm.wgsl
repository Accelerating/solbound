// A downwelling inside the Great Red Spot. Positions are kilometres in
// the rotating weather frame. Height shear twists successive decks and
// leaves gaps between the projecting shelves on opposite sides.
fn stormDensity(pos: vec3f, spacing: f32) -> f32 {
  let z = pos.z;
  if(z>92.){return 0.;}
  let drift = vec2f(9.*sin(z*.053),6.*sin(z*.072+.3));
  let r = (pos.xy-drift)*vec2f(.47,1.);
  let band = sin(.142*z + .012*pos.x + .034*pos.y);
  let width = 39. + 7.*band + 7.*smoothstep(4.,63.,z) - 10.*smoothstep(135.,271.,-z);
  let edge = length(r)-width;
  if(edge < -29.5){return 0.;}
  let p = pos.xy + vec2f(.86,-.38)*uFrame.time;
  let bank = noise(vec3f(p*.023,z*.019));
  let top = 31.+54.*bank + 7.*band;
  if(z>top+8.){return 0.;}
  // The dominant curls stretch along the jet. Erode their exposed
  // faces with progressively smaller, nearly isotropic billows.
  let eddy = noise(vec3f(p*.059,z*.053));
  let curl = vec3f(p*vec2f(.073,.112),z*.14)+vec3f(bank*3.,band*.68+eddy,1.7*eddy);
  let plume = noise(curl);
  let lip = edge+22.*(bank-.5)+19.*(plume-.5)+8.*(eddy-.5);
  if(lip < -9.5){return 0.;}
  var rolling = .5;
  if(spacing>=0.){rolling = noise(curl.zxy*2.37+vec3f(7.1));}
  let wall = smoothstep(-5.,4.,lip+9.*(rolling-.5));
  let crown = smoothstep(top-17.,top+8.,z);
  var mass = .52*plume+.34*rolling+.14*bank-.42-.48*crown-.13*band;
  if(spacing>0. && mass>-.11){
    let erosion = abs(noise(curl.yzx*5.1)-.52);
    mass += (.18-erosion)*.69/(1.+spacing*.085);
    if(spacing<4.){
      mass += (.17-abs(noise(curl*13.4)-.46))*.31*(1.-smoothstep(1.,4.,spacing));
    }
  }
  return max(0.,mass)*wall*1.85;
}
