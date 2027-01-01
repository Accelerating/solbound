fn main() {
  let h = surfaceHitAtPixel();
  let rd = ray();
  let id = uFrame.nearID;
  let alt = uFrame.alt;
  let axis = -normalize(uFrame.center[id]);
  let distanceKm = select(sqrt(max(0.,alt*(2.*radii[id]+alt))),h.km,h.id==id);
  var weight = 1.-smoothstep(118.,275.,distanceKm);
  if(id==4){weight = max(weight,1.-smoothstep(9.,25.,alt));}
  var col = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  var marsDistance = select(-1.,h.km,h.id==4);
  if(weight>0.){
    let light = direct(id);
    if(h.id==id){col = textureLoad(map0,vec2i(fragCoord.xy),0).rgb*(uFrame.photometry.y/.58);}
    if(h.id!=0 && (id==1 || h.id<0 || h.id==id)){
      col *= mix(1.,.18,smoothstep(-.13,.16,dot(axis,light))*weight);
    }
    var km: f32;
    col = impactSurface(rd,axis,light,col,weight,&km);
    marsDistance = km;
  }
  let sun = normalize(uFrame.sun);
  if(id==4){col = marsAir(col,rd,sun,marsDistance,select(h.km,1.e12,h.id==4));}
  pixel = vec4f(wake(col,rd,sun),select(1.,log2(1.+groundRange)/32.,groundRange<1.e9));
}
