fn main() {
  let h = surfaceHitAtPixel();
  if(h.id!=1 && h.id!=4 && h.id!=9){discard;}
  pixel = vec4f(craterOrbit(h.id,h.normal,ray(),direct(h.id),h.km),1.);
}
