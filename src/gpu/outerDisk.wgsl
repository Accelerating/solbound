fn main() {
  let h = surfaceHitAtPixel();
  if(h.id<10){discard;}
  pixel = vec4f(satelliteOrbit(h.id,h.normal,ray(),direct(h.id),h.km),1.);
}
