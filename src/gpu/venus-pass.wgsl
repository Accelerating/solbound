fn main(){
  let rd = ray();
  let sun = normalize(uFrame.sun);
  var col = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  if(uFrame.alt<=66.){col = vec3f(0.);}
  col = venusAir(col,rd,uFrame.venusUp,sun);
  pixel = vec4f(wake(col,rd,sun),select(1.,log2(1.+groundRange)/32.,groundRange<1.e9));
}
