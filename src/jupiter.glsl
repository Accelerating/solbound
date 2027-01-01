// The third axis is the centre of the Great Red Spot. Convert back to
// planetographic coordinates only when sampling the cylindrical base map.
uniform mat3 jupiterAxes;
uniform float depthKm;
uniform vec3 lightning;

// Each octave fades out as its wavelength falls below a few pixels.
// Folded strands in the vortex and the adjacent zonal jets share this filter.
float jetNoise(vec3 p,float width){
  float value=0.,gain=.54;
  for(int i=0;i<4;i++){
    if(width>=.55)break;
    value+=gain*(noise(p)-.5)*(1.-smoothstep(.12,.55,width));
    width*=2.06;
    p=p.yzx*2.06+17.2;
    gain*=.5;
  }
  return value;
}
float jetThreads(vec3 p,float width){
  float sweep=jetNoise(p,width);
  float fold=jetNoise(p.yzx*.86+32.,width);
  p+=vec3(fold,-sweep,sweep)*2.18;
  float stream=jetNoise(p*2.65,width*3.5);
  float lace=jetNoise(p*7.4+stream*3.4,width*15.);
  return sweep*.52+stream*.91+lace*.75;
}

vec3 jupiterJets(vec3 c,vec3 geo,vec3 q,float footprint){
  vec2 xy=spotPosition(q);
  float r=q.z>0.?length(xy):10.;
  float close=1.-smoothstep(25.,206.,footprint);
  float width=footprint/1480.;
  float jet=0.;
  if(close>0.){
    vec3 p=geo*vec3(30.,83.,30.);
    p.xz=rot(.043*sin(p.y*.77+.35)+.0005*time)*p.xz;
    jet=jetThreads(p,width);
  }
  if(r<2.2){
    // Preserve the colour and brightness variations in the underlying map.
    // The warm pigment diffuses into the surrounding cream and blue clouds.
    // Let nearby eddies break up the elliptical outline and pull streaks
    // of the neighbouring bands through the outer part of the storm.
    vec2 shear=vec2(jetNoise(vec3(xy*2.2,14.),width),jetNoise(vec3(xy*2.9,3.5),width));
    vec2 displaced=xy+.16*shear;
    float band=1.-smoothstep(.48,1.28,length(displaced));
    float light=dot(c,vec3(.33,.53,.14));
    vec3 rust=vec3(.76,.358,.235)*(.53+.65*light);
    c=mix(c,rust,band*.72);
    if(close>0.){
      vec2 v=rot(-3.56/(.81+dot(displaced,displaced))-.009*time)*displaced;
      vec3 p=vec3(v*vec2(4.1,5.1),5.7+shear.y);
      float swirl=jetThreads(p,width*(1.+.39*smoothstep(.35,1.,r)));
      jet=mix(jet,swirl,1.-smoothstep(.5,1.68,length(displaced)));
    }
  }
  c+=(c*.41+vec3(.145,.18,.202))*jet*close;
  return c;
}
// The orbital relief and the volume use the same columns. Coordinates are
// kilometres on the sphere in the rotating storm frame, not screen UVs.
vec2 jovianWeather(vec3 km){
  return km.xy+vec2(.13,.7)*(km.z-69911.)+vec2(.86,-.38)*time;
}
float cloudBanks(vec2 p){
  vec3 q=vec3(p*vec2(.011,.016),7.2);
  q.y+=.52*sin(q.x*1.6+q.y*.43);
  return .56*noise(q)+.29*noise(q.yzx*2.17+17.)+.15*noise(q.zxy*4.74-3.);
}
vec3 jupiterOrbit(vec3 n,vec3 rd,vec3 light){
  float mu=sat(-dot(n,rd)),L=dot(n,light);
  float dist=length(center[5]+n)*69911.;
  float px=2.*fov*dist/size.y;
  vec3 q=n*jupiterAxes;
  vec3 geo=q;
  geo.yz=rot(-spotCenter.y)*geo.yz;
  vec2 uv=sphereUV(geo)+vec2(spotCenter.x/(2.*PI),0.);
  float w=float(textureSize(map5,0).x);
  float lod=max(0.,log2(max(.001,px*w/(439264.*max(.18,mu)))));
  vec3 map=textureLod(map5,uv,lod).rgb;
  vec3 soft=textureLod(map5,uv,lod+2.65).rgb;
  // Retain the blue-grey shadows of the white zones while deepening the
  // rust-coloured belts. Match the contrast across the preview and HD mips.
  vec3 c=map+(map-soft)*.9;
  c=(c-.68)*1.32+.64;
  float rust=smoothstep(.028,.235,map.r-map.b);
  c*=mix(vec3(.94,.99,1.),vec3(1.03,.90,.77),rust);
  c=clamp(c,.105,1.);
  // Kilometres per sample, including foreshortening. Limit the bandwidth
  // even on a high-DPI display so fine strands don't outrun the base map.
  float footprint=max(px,dist*.00155)/sqrt(max(.09,mu));
  c=jupiterJets(c,geo,q,footprint);
  if(footprint<56.||dist<4600.){
    // A second deck 30 km higher. Project along the actual line of sight,
    // including on grazing passes where the parallax is strongest.
    float diff=sqrt(mu*mu+.00086)-mu;
    vec3 upper=normalize(n-rd*diff)*jupiterAxes;
    float anchor=1.-smoothstep(900.,4600.,dist);
    if(anchor>0.){
      float column=cloudBanks(jovianWeather(upper*69911.));
      c=mix(c,c*(.49+.98*column)+.2*smoothstep(.56,.83,column),anchor);
    }
    vec3 wind=vec3(.025,.003,-.008)*time;
    vec3 cell=upper*91.+wind*.11;
    vec2 flow=vec2(jetNoise(cell,footprint/760.),jetNoise(cell.yzx+31.8,footprint/760.));
    vec3 cloud=cell*5.2+vec3(flow*2.6,0.)+wind*.27;
    float eddy=.5+jetNoise(cloud,footprint/227.);
    vec3 ridge=cloud*3.6+eddy*3.1;
    float billow=.5+jetNoise(ridge,footprint/112.);
    float cover=(eddy-.5)*.39+(billow-.5)*.49;
    float relief=(billow-.5-jetNoise(ridge+vec3(-.41,.26,.2),footprint/112.))*.44;
    float close=1.-smoothstep(1.,12.,footprint);
    if(close>0.){
      vec3 crest=ridge*5.3+billow*4.+wind;
      float mist=fbm(crest);
      float fine=fbm(crest*5.1+mist*3.7);
      cover+=close*((mist-.5)*.59+(fine-.5)*.45);
      relief+=close*(mist-fbm(crest+vec3(-.51,.34,.17)))*.61;
      c=mix(c,vec3(.91,.73,.55),close*.19);
    }
    float blend=1.-smoothstep(3.,56.,footprint);
    c*=1.+blend*(cover+relief)*.69;
    c+=blend*vec3(.23,.245,.26)*smoothstep(.11,.37,cover);
  }
  float day=pow(max(.0,L),.52);
  float sunset=smoothstep(-.115,.14,L);
  vec3 dusk=mix(vec3(.022,.029,.053),vec3(.23,.139,.092),sunset);
  // High ammonia decks intercept grazing light above the dark belts.
  float crest=smoothstep(.44,.94,c.g);
  float grazing=exp(-abs(L)*5.5)*sunset;
  c*=dusk*(.67+.41*crest)+day*vec3(.89,.91,.96);
  c+=vec3(.48,.251,.118)*grazing*crest;
  float rim=exp(-mu*9.);
  c=mix(c,vec3(.85,.71,.56)*(.035+.9*smoothstep(-.18,.52,L)),rim*.76);
  c+=vec3(.53,.7,.86)*exp(-mu*23.)*(.026+.62*smoothstep(-.22,.59,L));
  float backlight=exp((dot(rd,normalize(sun))-1.)*88.-mu*12.);
  c+=vec3(.58,.33,.16)*backlight*smoothstep(-.24,.04,L+mu);
  return c;
}
