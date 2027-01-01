fn main(){
  var col = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  if(uFrame.alt<=45.){col = vec3f(0.);}
  pixel = vec4f(giantClouds(col,ray(),normalize(uFrame.sun)),1.);
}
