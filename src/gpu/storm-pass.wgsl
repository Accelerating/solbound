fn main(){
  let bg = textureLoad(exterior,vec2i(fragCoord.xy),0);
  let rd = ray();
  let sun = normalize(uFrame.sun);
  if(uFrame.nearID==7 && uFrame.alt<211.){
    var polar = polarHaze(rd,sun);
    if(uFrame.alt>122.){
      polar = mix(polar,giantClouds(bg.rgb,rd,sun),smoothstep(122.,211.,uFrame.alt));
    }
    pixel = vec4f(polar,1.);
    return;
  }
  if(uFrame.nearID==6 && uFrame.alt<235.){
    var gold = saturnSkim(bg,rd,sun);
    if(uFrame.alt>120.){
      gold = mix(gold,giantClouds(bg.rgb,rd,sun),smoothstep(120.,235.,uFrame.alt));
    }
    pixel = vec4f(gold,1.);
    return;
  }
  let col = select(bg.rgb,vec3f(0.),uFrame.alt<=45.);
  if(uFrame.nearID==8 && uFrame.alt<420. && uFrame.depthKm<41.){
    let eye = -uFrame.center[8]*neptuneRadius*uFrame.neptuneAxes;
    let q = normalize(eye);
    let oval = vortexCoord(q);
    let region = smoothstep(.74,.87,q.z)*smoothstep(.42,.78,oval.y)
      *(1.-smoothstep(.14,.26,abs(length(oval)-1.)));
    let weight = region*(1.-smoothstep(178.,420.,uFrame.alt))
      *(1.-smoothstep(22.,41.,uFrame.depthKm));
    if(weight>0.){
      var jet = neptuneJet(eye,rd,sun);
      if(weight<1.){jet = mix(giantClouds(col,rd,sun),jet,weight);}
      pixel = vec4f(jet,1.);
      return;
    }
  }
  pixel = vec4f(giantClouds(col,rd,sun),1.);
}
