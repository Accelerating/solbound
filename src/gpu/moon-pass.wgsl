fn main(){
  let h = surfaceHitAtPixel();
  let rd = ray();
  let sun = normalize(uFrame.sun);
  let col = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  let surface = satelliteView(col,rd,sun,localMoon(),select(-1.,h.km,h.id==uFrame.nearID));
  pixel = vec4f(wake(surface,rd,sun),select(1.,log2(1.+groundRange)/32.,groundRange<1.e9));
}
