// Camera in the ring frame in km. In particular, do the cancellation for
// the height above the plane in double precision, even at interplanetary range.
uniform vec3 ringEye;
float ringRange=1.e12;
const float saturnRadius=58232.;
uniform vec2 saturnSize;
vec3 polarStretch(vec3 v,float factor){
  vec3 axis=saturnAxes[1];
  return v+axis*(factor-1.)*dot(v,axis);
}
float cloudRadius(vec3 q){
  return saturnSize.x/length(q*vec3(1.,saturnSize.x/saturnSize.y,1.));
}
vec3 saturnNormal(vec3 n){
  float ratio=saturnSize.x/saturnSize.y;
  return normalize(polarStretch(n,ratio*ratio));
}

float strip(float r,float a,float b,float w){
  return smoothstep(a-w,a+w,r)*(1.-smoothstep(b-w,b+w,r));
}
// Radii (km) and normal optical depths, shared by the rings and their shadow.
const vec4 innerEdges=vec4(74658.,92000.,117580.,122170.); // C, B, Cassini Division
const vec4 outerEdges=vec4(122170.,136775.,140115.,140325.); // A, gap, F
const vec3 innerTau=vec3(.155,1.46,.042);
const vec2 outerTau=vec2(.62,.23);
// Integrate narrower ringlets into the background density once a pixel
// spans a few of them. The reflected and transmitted light use the same gaps.
float ringDepth(float r,float px){
  float w=max(.8,px*.63);
  float c=strip(r,innerEdges.x,innerEdges.y,w);
  float b=strip(r,innerEdges.y,innerEdges.z,w);
  float a=strip(r,outerEdges.x,outerEdges.y,w);
  float div=strip(r,innerEdges.z,innerEdges.w,w);
  float band=innerTau.x*c+innerTau.y*b+outerTau.x*a+innerTau.z*div;
  band+=outerTau.y*strip(r,outerEdges.z,outerEdges.w,w);
  band*=1.-.98*strip(r,133425.,133750.,w);
  band*=1.-.84*strip(r,136487.,136525.,w);
  band*=1.-.76*strip(r,77800.,78270.,w);
  band*=1.-.71*strip(r,87230.,87540.,w);
  float broad=noise(vec3(r*.00064,8.,11.))-.5;
  float narrow=noise(vec3(r*.0031,71.,9.))-.5;
  float lines=noise(vec3(r*.015,16.,1.))-.5;
  float fine=noise(vec3(r*.089,24.,13.))-.5;
  band*=1.+broad*.9*(1.-smoothstep(550.,2300.,px))+
    narrow*.76*(1.-smoothstep(72.,580.,px))+lines*.59*(1.-smoothstep(22.,125.,px))+
    fine*.57*(1.-smoothstep(2.,23.,px));
  return max(0.,band);
}
// Project each ring edge onto the Sun as seen from a cloud. The fraction
// of the disc between two edges is their difference, even at equinox.
// Work along the solar azimuth to avoid dividing by the Sun's elevation.
vec4 ringEdgeLight(vec4 radii,float along,float side2,float y,vec2 light,float sunAngle,float pixelKm){
  vec4 run=sqrt(radii*radii-side2)-along;
  vec4 offset=run*light.y+y*light.x;
  // Compressed orbits make the apparent Sun unusually large. Give the
  // bright core more weight so the Cassini Division can still transmit a
  // soft ribbon of light. Both profiles include the cloud pixel footprint.
  vec4 width2=(run*run+y*y)*(sunAngle*sunAngle);
  vec4 disc=offset*inversesqrt(width2+pixelKm*pixelKm);
  vec4 core=offset*inversesqrt(.13*width2+pixelKm*pixelKm);
  return mix(smoothstep(-1.,1.,disc),smoothstep(-1.,1.,core),.54);
}
float saturnTransmission(vec3 q,vec3 l,float footprint){
  vec3 p=q*cloudRadius(q);
  float horizontal=length(l.xz);
  float along=dot(p.xz,l.xz)/max(.0001,horizontal);
  float side2=max(0.,dot(p.xz,p.xz)-along*along);
  float sunAngle=696340./length(sun-center[6]*saturnRadius);
  vec2 light=vec2(horizontal,l.y);
  vec4 inner=ringEdgeLight(innerEdges,along,side2,p.y,light,sunAngle,.72*footprint);
  vec4 outer=ringEdgeLight(outerEdges,along,side2,p.y,light,sunAngle,.72*footprint);
  // Even an opaque ring leaves the uncovered part of the disc at full brightness.
  float incidence=sqrt(l.y*l.y+.25*sunAngle*sunAngle);
  // The sparse C and A rings have unresolved openings between ringlets.
  vec3 blocked=abs(inner.yzw-inner.xyz)*(1.-exp(-innerTau/incidence))*vec3(.76,1.,1.);
  vec2 thin=abs(outer.yw-outer.xz)*(1.-exp(-outerTau/incidence))*vec2(.91,1.);
  // As the Sun straddles the ring plane the two penumbrae overlap.
  // Fade their contrast across the bright core to avoid a subpixel seam.
  float contrast=smoothstep(0.,.5*sunAngle,abs(l.y));
  return sat(1.-contrast*(blocked.x+blocked.y+blocked.z+thin.x+thin.y));
}
vec3 saturnRings(vec3 base,vec3 rd,float closest){
  vec3 ray=rd*saturnAxes;
  float v=abs(ray.y);
  float height=abs(ringEye.y);
  if(height<4.&&v<.19){
    // Beyond the last resolved fragments a layer of fine grains still
    // intercepts shallow rays, even with the cockpit exactly in the plane.
    float tau=ringDepth(length(ringEye.xz),25.);
    float horizon=exp(-abs(ray.y+ringEye.y/40.)*51.);
    float side=smoothstep(-.81,.86,ringEye.y);
    vec3 tint=mix(vec3(.121,.113,.115),vec3(.62,.55,.432),side);
    base=mix(base,tint,horizon*(1.-smoothstep(1.3,4.,height))*(1.-exp(-tau*1.67)));
  }
  if(v<.0000001)return base;
  float k=-ringEye.y/ray.y;
  if(k<=0.||k>=closest)return base;
  vec2 point=ringEye.xz+ray.xz*k;
  float r=length(point);
  float px=2.*fov*k/size.y;
  if(r<73600.-px||r>141400.+px)return base;
  float width=px*length(vec2(1.,dot(point/max(1.,r),ray.xz)/ray.y));
  float depth=ringDepth(r,min(width,6400.));
  if(depth<=.0001)return base;
  vec3 p=vec3(point.x,0.,point.y)/saturnRadius;
  vec3 light=normalize((sun-center[6]*saturnRadius)*saturnAxes);
  vec3 stretched=normalize(light*vec3(1.,saturnSize.x/saturnSize.y,1.));
  float across=length(cross(p,stretched))*saturnRadius/saturnSize.x;
  float behind=max(0.,-dot(p,stretched))*saturnRadius/saturnSize.x;
  float blur=max(.0002,behind*696340./length(sun-center[6]*saturnRadius));
  float direct=behind>0.?smoothstep(1.-blur,1.+blur,across):1.;
  // A dense B ring is bright in reflection and dark in transmission.
  float phase=sat(.5+.5*dot(ray,light));
  float scatter=.93-.46*phase+.64*pow(phase,11.);
  // The sunlit side swaps at equinox. Average over the finite solar
  // disc instead of switching the whole ring system in one frame.
  float angular=696340./length(sun-center[6]*saturnRadius);
  float sameSide=smoothstep(-angular,angular,light.y*clamp(ringEye.y/1.3,-1.,1.));
  float illumination=mix(.17+.58*exp(-depth*1.8),1.,sameSide);
  illumination*=.35+.65*smoothstep(0.,.17,abs(light.y));
  float color=smoothstep(.06,1.4,depth);
  vec3 ice=mix(vec3(.625,.562,.53),vec3(1.,.943,.84),color);
  float grain=noise(vec3(point*.069,6.))-.5;
  float gravel=noise(vec3(point*.77,1.))-.5;
  float frost=noise(vec3(point*8.31,15.))-.5;
  float speck=grain*.45*(1.-smoothstep(2.,24.,px))+gravel*.62*(1.-smoothstep(.2,2.,px))
             +frost*.83*(1.-smoothstep(.02,.2,px));
  if(k<440.){
    float grains=textureLod(randMap,point*.184,0.).r-.5;
    speck=mix(speck*.54+.48*grains,speck,smoothstep(16.,440.,k));
  }
  float lightness=.77+.18*color+.19*(noise(vec3(r*.00047,8.,0.))-.5);
  vec3 shade=mix(vec3(.052,.058,.082),vec3(.082,.072,.06),color);
  // Light reflected from the sunlit hemisphere onto the inner rings.
  float planetshine=diffusePhase(-normalize(p),light)/dot(p,p);
  float forward=pow(phase,24.)*exp(-depth*1.6);
  shade+=vec3(.19,.134,.076)*planetshine;
  ice=ice*(shade+direct*(illumination*scatter*(lightness+speck)+forward*.74));
  float alpha=1.-exp(-depth/(.087+v));
  // Break up the unresolved sheet on the transition to individual bodies.
  // Use ray distance so the horizon stays visible during the crossing.
  alpha*=smoothstep(3.,28.,k)*smoothstep(.25,1.9,height)*min(1.,1.+speck*.82);
  ringRange=k*1000.;
  return mix(base,ice,alpha);
}

// The same advected columns feed the orbital relief and the close-up volume.
vec2 saturnWeather(vec3 km){
  vec2 local=vec2(dot(km.xz,vec2(.523,-.852)),km.y);
  return local*vec2(.84,1.22)+vec2(1.54,-.19)*time;
}
vec3 polarVortex(vec3 c,vec3 q,float footprint){
  vec2 p=q.xz;
  float theta=atan(p.y,p.x)+.0011*time;
  float r=length(p);
  float edge=cos(mod(theta+PI/6.,PI/3.)-PI/6.)*r;
  float width=footprint/820.;
  vec2 spiral=rot(.52/(r+.063)-time*.003)*p;
  float eddy=jetNoise(vec3(spiral*52.,1.2),width);
  edge+=eddy*.031;
  float core=r+.006*eddy;
  float outline=1.-smoothstep(.213,.238,edge);
  vec3 region=mix(c,vec3(.39,.497,.475)+eddy*.28,outline*.9);
  region+=vec3(.34,.27,.16)*strip(edge,.221,.235,.009);
  region+=vec3(.045,.065,.064)*cos(edge*260.+eddy*5.)*outline;
  region=mix(region,vec3(.594,.501,.36)+eddy*.34,1.-smoothstep(.05,.087,core));
  region=mix(region,vec3(.064,.106,.133),1.-smoothstep(.019,.035,core));
  return mix(c,region,1.-smoothstep(.265,.34,r));
}
vec3 saturnOrbit(vec3 n,vec3 rd,vec3 light){
  vec3 q=n*saturnAxes,l=light*saturnAxes;
  vec3 normal=saturnNormal(n);
  float mu=sat(dot(normal,-rd)),L=dot(normal,light);
  float distanceKm=length(center[6]*saturnRadius+n*cloudRadius(q));
  float footprint=distanceKm*max(.00115,2.*fov/size.y)/sqrt(max(.08,mu));
  vec3 geo=q;
  geo.xz=rot(.62-.00017*time)*geo.xz;
  vec2 uv=sphereUV(geo);
  float lod=max(0.,log2(max(.001,footprint*float(textureSize(map6,0).x)/365880.)));
  vec3 base=textureLod(map6,uv,lod).rgb;
  vec3 smoothBase=textureLod(map6,uv,lod+2.87).rgb;
  vec3 c=(base-.7)*1.16+.67+(base-smoothBase)*.64;
  float lat=q.y;
  float wind=jetNoise(geo*vec3(12.,36.,12.),footprint/1710.);
  float y=lat+wind*.015;
  float belts=jetNoise(vec3(y*54.,10.,1.),footprint/1030.);
  float shear=jetNoise(vec3(y*220.,.5,4.),footprint/266.);
  c*=vec3(1.,.951,.877)+belts*vec3(.29,.38,.49)+.164*shear;
  c=mix(c,vec3(.44,.534,.58)+belts*.17,smoothstep(.78,1.,abs(y))*.62);
  if(lat>.93)c=polarVortex(c,q,footprint);
  if(footprint<195.){
    vec3 jet=geo*vec3(19.,93.,19.);
    jet.xz=rot(.048*sin(lat*64.)+.00055*time)*jet.xz;
    float thread=jetThreads(jet,footprint/1320.);
    c+=(vec3(.12,.175,.216)+c*.24)*thread*(1.-smoothstep(45.,195.,footprint));
  }
  if(footprint<64.){
    float shift=sqrt(mu*mu+.00103)-mu;
    vec3 upper=normalize(n-rd*shift)*saturnAxes;
    float anchor=1.-smoothstep(1100.,4400.,distanceKm);
    float bank=cloudBanks(saturnWeather(upper*saturnRadius));
    vec3 cell=upper*vec3(144.,323.,144.)+time*vec3(.004,0.,.002);
    float billow=jetNoise(cell,footprint/307.);
    vec3 current=cell*3.8+vec3(billow,0.,-billow)*2.9;
    float ridge=jetNoise(current,footprint/79.);
    float relief=ridge-jetNoise(current+l*.39,footprint/79.);
    float curl=jetNoise(current*4.3+ridge*3.1,footprint/19.);
    float mass=.58*billow+.61*ridge+.67*curl;
    float detailWeight=1.-smoothstep(9.,64.,footprint);
    c=mix(c,vec3(.867,.692,.414),anchor*.45);
    c*=1.+detailWeight*(mass*.6+.43*relief)+anchor*(bank-.5)*.93;
    c+=vec3(.13,.161,.21)*smoothstep(.11,.38,mass)*detailWeight;
  }
  float trans=saturnTransmission(q,l,footprint);
  // Rings attenuate the direct beam. Cooler scattered light still reaches
  // the cloud tops and the upper haze, particularly along the limb.
  float day=pow(sat(L),.55);
  float dusk=smoothstep(-.17,.19,L);
  vec3 fill=mix(vec3(.021,.028,.047),vec3(.172,.131,.089),dusk);
  vec3 scatter=mix(vec3(.216,.297,.435),vec3(1.),trans);
  // Broad ring light reaches the winter hemisphere at low latitudes.
  float ringLight=exp(-abs(q.y)*4.6)*smoothstep(.0,.28,abs(l.y));
  fill+=vec3(.071,.059,.046)*ringLight*smoothstep(-.86,.37,L);
  c*=fill+vec3(.959,.976,1.)*day*scatter;
  float glow=smoothstep(-.2,.39,L)*mix(.72,1.,trans);
  c=mix(c,vec3(.94,.751,.507)*(.02+glow*.88),exp(-mu*7.7)*.77);
  c+=vec3(.58,.766,1.)*exp(-mu*19.)*(.028+.51*glow);
  return c;
}
