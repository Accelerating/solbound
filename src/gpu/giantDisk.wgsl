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
  if(h.id<=6){
    let point = h.km*rd;
    let moon = select(12,10,h.id==5);
    let sun = normalize(uFrame.sun-point);
    let shadow = max(occlusion(point,sun,moon),occlusion(point,sun,moon+1));
    c *= 1.-.91*shadow*smoothstep(-.08,.16,dot(h.normal,sun));
  }
  pixel = vec4f(c,1.);
}
