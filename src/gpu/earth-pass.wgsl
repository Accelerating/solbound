fn main() {
  let h = surfaceHitAtPixel();
  let rd = ray();
  let sun = normalize(uFrame.sun);
  let bg = textureLoad(exterior,vec2i(fragCoord.xy),0);
  var beam = vec3f(0.);
  // The white core is attenuated by both atmospheric and cloud transmission.
  let sky = uFrame.skySun;
  if(h.id<=0 && sky>0.){
    let px = uFrame.fov/uFrame.size.y;
    let radius = max(1./length(uFrame.center[0]),px);
    let disc = 1.-smoothstep(radius-px,radius+px,length(rd-sun));
    let d = length(rd-uFrame.crescent.xyz);
    let glow = 2.8*exp(-d/mix(.008,.018,sky))+.48*exp(-d/.073);
    beam = vec3f(1.,.968,.89)*(disc*(1.5+7.5*sky)+glow*uFrame.photometry.z)*sky;
  }
  var col = earthView(bg.rgb,rd,sun,h.id==3,h.km,h.normal,beam);
  if(uFrame.nearID==3){col = wake(col,rd,sun);}
  pixel = vec4f(col,select(bg.a,log2(1.+groundRange)/32.,groundRange<1.e9));
}
