fn main(){
  var col = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  if(uFrame.alt<=100.){col = vec3f(0.);}
  if(uFrame.alt<3100.){col = solarPlunge(col,ray());}
  if(uFrame.alt>448.){col = solarFilament(col,ray());}
  pixel = vec4f(col,1.);
}
