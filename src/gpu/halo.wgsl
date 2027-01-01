// Optical depth from the tangent altitude of a viewing ray.
fn atmosphere(id: i32, limb: f32, n: vec3f, light: vec3f, rd: vec3f) -> vec3f {
  if(id==12){
    let lit: f32 = (select(1.,smoothstep(45.,93.,uFrame.alt),uFrame.nearID==12))*(.039 + .75*smoothstep(-.31,.55,dot(n,light)));
    let veil: f32 = exp(-limb*48.);
    let blue: f32 = exp(-limb*31.)*(.65 + .18*exp(-abs(limb - .027)*310.));
    return (vec3f(.53,.29,.078)*veil + vec3f(.22,.397,.591)*blue)*lit;
  }
  if((id==1 || id>=9)){
    return vec3f(0);
  }
  if(id==2){
    return venusHalo(limb,dot(n,light));
  }
  let L: f32 = dot(n,light);
  var day: f32 = smoothstep(-.25,.52,L);
  // Long tangent paths pick up forward-scattered light just outside the
  // occluding cloud deck. Airless worlds have no such scattering layer.
  let aligned: f32 = dot(rd,normalize(uFrame.sun));
  day += 1.8*exp((aligned - 1.)*88. - limb*62.)*smoothstep(-.24,.04,L);
  if(id==8){
    return (vec3f(.49,.899,1.)*.49*exp(-limb*660.) + vec3f(.108,.32,.741)*.34*exp(-limb*147.))*(.026 + .974*day);
  }
  if(id==6){
    return (vec3f(.49,.72,1.)*.36*exp(-limb*900.) + vec3f(1.,.71,.43)*.17*exp(-limb*207.))*(.026 + .974*day);
  }
  if(id==5){
    return (vec3f(.66,.81,1.)*.41*exp(-limb*1100.) + vec3f(1.,.66,.35)*.28*exp(-limb*165.))*(.025 + .975*day);
  }
  if(id==7){
    return (vec3f(.66,.99,1.)*.46*exp(-limb*710.) + vec3f(.14,.51,.63)*.26*exp(-limb*161.))*(.027 + .973*day);
  }
  return vec3f(0);
}
