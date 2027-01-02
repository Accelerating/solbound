fn main() {
  let h = surfaceHitAtPixel();
  if(h.id<5 || h.id>8){discard;}
  let light = direct(h.id);
  let rd = ray();
  var c: vec3f;
  switch h.id {
    case 5: { c = jupiterOrbit(h.normal,rd,light); }
    case 6: { c = saturnOrbit(h.normal,rd,light); }
    case 7: { c = uranusOrbit(h.normal,rd,light); }
    default: { c = neptuneOrbit(h.normal,rd,light); }
  }
  // Saturn already handles limb darkening on its oblate cloud deck.
  if(h.id!=6){
    let facing = sat(-dot(h.normal,rd));
    let sunward = sat(dot(h.normal,light));
    let limb = .46+.54*sqrt(facing);
    let twilight = .57+.43*smoothstep(.0,.82,sunward);
    let air = select(vec3f(.47,.65,.92),vec3f(.18,.66,1.),h.id>=7);
    c *= limb*twilight;
    c += air*(.12+.39*sunward)*exp(-facing*16.)*smoothstep(-.1,.29,dot(h.normal,light));
  }
  if(h.id<=6){
    let point = h.km*rd;
    let moon = select(12,10,h.id==5);
    let sun = normalize(uFrame.sun-point);
    let shadow = max(occlusion(point,sun,moon),occlusion(point,sun,moon+1));
    let normal = select(h.normal,saturnNormal(h.normal),h.id==6);
    c *= 1.-.91*shadow*smoothstep(-.08,.16,dot(normal,sun));
  }
  pixel = vec4f(c,1.);
}
