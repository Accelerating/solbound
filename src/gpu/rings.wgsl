fn main() {
  let h = surfaceHitAtPixel();
  let rd = ray();
  var col = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  col = saturnRings(col,rd,h.km);
  if(length(uFrame.center[7])<32.){col = uranusRings(col,rd,h.km);}
  if(length(uFrame.center[8])<28.){col = neptuneRings(col,rd,h.km);}
  if((h.id==4 || length(uFrame.center[4])<320.) && !(uFrame.nearID==4 && uFrame.alt<275.)){
    col = marsAir(col,rd,normalize(uFrame.sun),select(-1.,h.km,h.id==4),select(h.km,1.e12,h.id==4));
  }
  pixel = vec4f(col,select(1.,min(1.,log2(1.+ringRange)/32.),uFrame.nearID==6));
}
