// Optical depth from the tangent altitude of a viewing ray.
vec3 atmosphere(int id,float limb,vec3 n,vec3 light,vec3 rd){
  if(id==12){
    float lit=(nearID==12?smoothstep(45.,93.,alt):1.)*(.039+.75*smoothstep(-.31,.55,dot(n,light)));
    float veil=exp(-limb*48.);
    float blue=exp(-limb*31.)*(.65+.18*exp(-abs(limb-.027)*310.));
    return (vec3(.53,.29,.078)*veil+vec3(.22,.397,.591)*blue)*lit;
  }
  if(id==1||id>=9)return vec3(0);
  if(id==2)return venusHalo(limb,dot(n,light));
  float L=dot(n,light),day=smoothstep(-.25,.52,L);
  // Long tangent paths pick up forward-scattered light just outside the
  // occluding cloud deck. Airless worlds have no such scattering layer.
  float aligned=dot(rd,normalize(sun));
  day+=1.8*exp((aligned-1.)*88.-limb*62.)*smoothstep(-.24,.04,L);
  if(id==8)return (vec3(.49,.899,1.)*.49*exp(-limb*660.)+vec3(.108,.32,.741)*.34*exp(-limb*147.))*(.026+.974*day);
  if(id==6)return (vec3(.49,.72,1.)*.36*exp(-limb*900.)+vec3(1.,.71,.43)*.17*exp(-limb*207.))*(.026+.974*day);
  if(id==5)return (vec3(.66,.81,1.)*.41*exp(-limb*1100.)+vec3(1.,.66,.35)*.28*exp(-limb*165.))*(.025+.975*day);
  if(id==7)return (vec3(.66,.99,1.)*.46*exp(-limb*710.)+vec3(.14,.51,.63)*.26*exp(-limb*161.))*(.027+.973*day);
  return vec3(0);
}
vec3 planet(int id,vec3 rd,vec3 n,vec3 light,float rangeKm){
  if(id>=10)return satelliteOrbit(id,n,rd,light,rangeKm);
  if(id==1||id==4||id==9)return craterOrbit(id,n,rd,light,rangeKm);
  if(id==2)return venusOrbit(n,rd,light);
  if(id==8)return neptuneOrbit(n,rd,light);
  if(id==6)return saturnOrbit(n,rd,light);
  if(id==5)return jupiterOrbit(n,rd,light);
  if(id==7)return uranusOrbit(n,rd,light);
  return vec3(0);
}
