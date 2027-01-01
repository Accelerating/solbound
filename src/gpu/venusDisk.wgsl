fn main() {
  let h = surfaceHitAtPixel();
  if(h.id!=2){discard;}
  pixel = vec4f(venusOrbit(h.normal,ray(),direct(2)),1.);
}
