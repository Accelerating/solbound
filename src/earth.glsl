// All ranges in km. The same body frame is used in orbit and at touchdown.
// Keep the pilot fixed over the selected coordinates when the engine stops.
const float earthR=6371.;
uniform mat3 earthAxes;
uniform float cloudDetail;
vec3 earthFrame(vec3 n){return n*earthAxes;}
float earthWater(vec3 rgb){
  return smoothstep(.045,.213,rgb.b-rgb.r)*(1.-smoothstep(.54,.85,rgb.r));
}
float earthDay(float s){return smoothstep(-.17,.145,s);}
vec3 earthSun(float s){
  return mix(vec3(1.16,.502,.235),vec3(1.04,1.,.946),smoothstep(-.08,.209,s));
}
// Terrain and orbital rays share the same long-path colour. At sunrise
// this prevents a blue strip between the warm sky and distant water.
vec3 earthHaze(float s,float forward){
  float low=exp(-abs(s)*6.4);
  vec3 warm=mix(vec3(.804,.534,.354),vec3(1.21,.831,.498),pow(sat(forward),6.));
  vec3 tint=mix(vec3(.565,.733,.908),warm,low);
  return tint*(.041+.959*earthDay(s));
}
float earthLod(float pixelKm,int width){
  return log2(max(1.,pixelKm*float(width)/40030.));
}
float weather(vec3 n,float pixelKm){
  vec2 uv=sphereUV(earthFrame(n));
  uv.x+=.06+time*.0000012;
  return textureLod(map10,uv,earthLod(pixelKm,textureSize(map10,0).x)).r;
}
float cloudShade(vec3 n,vec3 light,float s,float pixelKm){
  vec3 caster=normalize(earthR*n+light*(5.8/max(.075,s)));
  return smoothstep(.09,.77,weather(caster,pixelKm))*smoothstep(-.075,.095,s);
}
// Intersect the same moving cumulus layer for water, terrain and air.
// Use a single representative height for these secondary rays.
float puff(vec3 p,float h,float cover,float sharp);
float cloudProbe(vec3 point,vec3 ray){
  float proj=dot(point,ray);
  float d=max(0.,(earthR+4.1)*(earthR+4.1)-dot(point,point));
  float t=d/max(.05,sqrt(proj*proj+d)+proj);
  vec3 hit=point+ray*min(t,185.);
  float cover=weather(normalize(hit),0.);
  vec3 p=hit+vec3(.018,0.,.012)*time;
  float local=puff(p,4.1,cover,0.);
  return mix(local,smoothstep(.09,.77,cover),smoothstep(20.,78.,t));
}
vec3 earthCity(vec2 uv,float pixelKm){
  vec3 c=textureLod(map8,uv,earthLod(pixelKm,textureSize(map8,0).x)).rgb;
  float v=smoothstep(.043,.28,c.r);
  return v*vec3(1.,.52,.175)*(.24+c.r*1.43);
}

// Short single-scattering integral through the spherical air column.
// Evaluate sunlight and the path to the eye separately. The screen-facing
// half of a backlit limb can be dark while the far half still catches sun.
vec3 earthHorizon(vec3 bg,vec3 up,vec3 rd,vec3 light,float y,float height,float closest,inout vec3 beam){
  const float top=100.;
  if(closest>=top)return bg;
  float R=earthR+height;
  float centre=-y*R;
  float span=sqrt(max(0.,centre*centre+(top-height)*(2.*earthR+height+top)));
  float a=max(0.,centre-span),b=centre+span;
  if(b<=a)return bg;
  float angle=dot(rd,light),forward=sat(angle);
  float phaseR=.75*(1.+angle*angle);
  float phaseM=.39/pow(max(.074,1.6084-1.56*angle),1.5);
  const vec3 rayleigh=vec3(.0058,.0135,.031);
  const vec3 aerosols=vec3(.0051,.0046,.0041);
  vec3 trans=vec3(1.),scatter=vec3(0.);
  float count=detail==0?6.:10.;
  // Concentrate samples near the camera when it is inside dense air.
  float warpRay=1.-smoothstep(1.,38.,height);
  float prev=a;
  for(int i=0;i<10;i++){
    if(float(i)>=count)break;
    float u=(float(i)+1.)/count;
    float next=mix(a,b,mix(u,u*u,warpRay));
    float stride=next-prev;
    vec3 point=up*R+rd*(.5*(prev+next));
    float h=max(0.,length(point)-earthR);
    float mu=dot(normalize(point),light);
    float horizon=sqrt(2.*h/earthR);
    // The upper edge of the finite solar disc lights high air at dusk.
    float lit=smoothstep(-.185,.115,mu+horizon);
    float grazing=max(0.,mu+.038);
    float airMass=inversesqrt(.0021+grazing*grazing);
    vec3 r=rayleigh*exp(-h/8.25),m=aerosols*exp(-h/1.42);
    vec3 optical=(r*8.25+m*1.42)*airMass;
    optical+=vec3(.0018,.0046,.00051)*airMass*exp(-abs(h-23.)*.074);
    vec3 source=exp(-optical)*lit;
    source*=mix(vec3(1.12,.45,.21),vec3(1.),smoothstep(-.16,.10,mu+horizon*.49));
    // Shadowed sections of the air column cut shafts out of low sunlight.
    if(height<12.&&h<4.1&&mu>0.&&forward>.26){
      float shade=cloudProbe(point,light);
      source*=1.-.83*shade*smoothstep(.26,.94,forward)*smoothstep(.0,.093,mu)
                      *(1.-smoothstep(2.8,4.1,h))*(1.-smoothstep(6.,12.,height));
    }
    vec3 pass=exp(-(r+m)*stride);
    vec3 phase=(r*phaseR+m*phaseM)/max(r+m,vec3(1.e-10));
    scatter+=trans*(1.-pass)*phase*(source+vec3(.017,.039,.093)*lit);
    trans*=pass;
    prev=next;
  }
  float day=earthDay(dot(up,light));
  float high=smoothstep(0.,45.,height);
  float clearSky=mix(1.-.995*day,1.,max(high,smoothstep(.962,.979,forward)));
  vec3 radiance=1.-exp(-scatter*1.48);
  vec3 air=sqrt(max(vec3(0.),radiance))*vec3(.87,.983,1.11);
  float lowSun=exp(-abs(dot(up,light))*6.4)*(1.-high);
  float horizon=exp(-abs(y)*4.1);
  air*=mix(vec3(1.),vec3(1.29,.92,.69),lowSun*horizon);
  air+=vec3(.49,.207,.056)*lowSun*horizon*phaseM*day*.19;
  air+=vec3(.002,.006,.019)*(1.-high);
  beam*=trans;
  return bg*trans*clearSky+air;
}

vec3 earthOrbit(vec3 n,vec3 rd,vec3 light,float distanceKm){
  float mu=sat(-dot(n,rd)),s=dot(n,light),day=earthDay(s);
  vec3 q=earthFrame(n);
  float pixelKm=max(.001,distanceKm*2.*fov/size.y)/sqrt(max(.105,mu));
  vec2 uv=sphereUV(q);
  vec3 base=textureLod(map3,uv,earthLod(pixelKm,textureSize(map3,0).x)).rgb;
  float sea=earthWater(base);
  float eddy=fbm(q*95.);
  float detailN=fbm(q*385.+eddy*1.7);
  float shore=smoothstep(.225,.445,base.g);
  vec3 ocean=mix(vec3(.009,.084,.171),vec3(.038,.455,.54),shore);
  ocean*=.76+.32*eddy+.19*detailN;
  vec3 land=base*vec3(.925,.965,.928)*(.56+.53*base)*(.76+.49*detailN);
  float reflectivity=sat(dot(reflect(rd,n),light));
  float glint=pow(reflectivity,54.+73.*eddy);
  ocean+=earthSun(s)*glint*(.29+detailN*.52+.84*glint*glint);
  float shade=cloudShade(n,light,s,pixelKm);
  float direct=sqrt(max(0.,.5*(s+.043+sqrt((s+.043)*(s+.043)+.003))));
  vec3 c=mix(land,ocean,sea)*(.065*vec3(.6,.77,1.)+day*(.13+direct)*earthSun(s))*(1.-.64*shade);
  // Atmospheric scattering on the ground path, without the outer halo.
  float haze=(.228+1.16*exp(-mu*3.5))*day;
  c+=vec3(.054,.2,.403)*haze;
  c=mix(c,vec3(.662,.852,1.07)*(.02+day),exp(-mu*15.)*.84);
  c+=vec3(.005,.011,.023);
  vec3 lights=earthCity(uv,pixelKm);
  if(pixelKm<3.){
    float grid=smoothstep(.51,.714,fbm(q*3100.));
    lights*=mix(.08+1.82*grid,1.,smoothstep(.35,3.,pixelKm));
  }
  c+=lights*(1.-.76*shade)*(1.-smoothstep(-.169,.018,s))*(.62+.67*sqrt(mu));
  return c;
}

// Thin distant cloud approximation. The normal is sampled at the actual
// deck intersection, not the surface behind it. This gives parallax at dusk.
vec4 earthDeck(vec3 n,vec3 rd,vec3 light,float distanceKm){
  float s=dot(n,light),mu=abs(dot(n,rd));
  float pixelKm=distanceKm*2.*fov/size.y;
  vec3 p=n*earthR+vec3(.018,0.,.012)*time;
  float m=weather(n,pixelKm);
  float mass=fbm(p*.022+15.);
  float roll=fbm(p*.135+mass*1.65);
  float fine=fbm(p*.78+roll*1.2);
  float micro=1.-smoothstep(.31,3.2,pixelKm);
  float d=m*.99+.33*(mass-.47)+.34*(roll-.48)*(.11+.89*micro)+.25*(fine-.5)*micro;
  float a=smoothstep(.033,.87,d);
  a=1.-pow(max(1.-a,0.),1./max(.49,sqrt(mu)));
  float facing=(roll-fbm(p*.135+mass*1.65+light*.54))*micro;
  float top=clamp(.45+.61*d+.69*facing+.37*(fine-.5)*micro,.21,1.09);
  vec3 skyTint=vec3(.53,.688,.855);
  vec3 cloud=mix(vec3(.051,.081,.134),skyTint*.31+earthSun(s)*top*.84,earthDay(s+.017));
  cloud*=.67+.36*sqrt(sat(s+.19));
  cloud+=vec3(.025,.066,.134)*exp(-abs(s)*8.);
  cloud+=earthSun(s)*pow(sat(dot(rd,light)),15.)*earthDay(s+.09)*.36*(1.-a*.72);
  cloud+=vec3(.29,.353,.38)*pow(1.-mu,3.)*earthDay(s);
  return vec4(cloud,a);
}

// Ray marched cumulus. The shape is attached to the globe. One sample
// towards the light estimates which edges emerge from the larger cloud.
float puff(vec3 p,float h,float cover,float sharp){
  float mass=.72*noise(p*.147+12.6)+.28*noise(p*.239);
  float core=.51*cover+.81*mass+.086;
  float body=smoothstep(1.45,2.65,h)*(1.-smoothstep(3.5,6.7+cover*5.,h));
  float billow=.72*noise(p*.385+mass*1.7)+.28*noise(p*.943+mass*2.);
  return body*smoothstep(.596,.928,core+(.12+.34*sharp)*(billow-.5));
}
vec4 earthCloudVolume(vec3 up,vec3 rd,vec3 light,float height,float a,float b){
  float span=min(36.,b-a);
  // Keep 15 common intervals at both qualities. Subdivide each one
  // continuously, conserving optical length as the budget changes.
  float stride=span/15.;
  float split=.5*cloudDetail;
  float sharp=1.-smoothstep(.4,1.6,stride*(1.-split));
  float jitter=(hash(gl_FragCoord.xy)-.5)*.21;
  vec3 point=up*(earthR+height);
  float trans=1.;
  vec3 sum=vec3(0);
  float front=pow(sat(dot(rd,light)),10.);
  // At most 36 km of arc. Away from the poles the weather coordinates
  // are nearly linear here. Cross the longitude seam by the shortest arc.
  vec3 first=earthFrame(normalize(point+rd*a));
  vec3 last=earthFrame(normalize(point+rd*(a+span)));
  vec2 startUV=sphereUV(first),deltaUV=sphereUV(last)-startUV;
  deltaUV.x-=round(deltaUV.x);
  startUV.x+=.06+time*.0000012;
  bool polar=max(abs(first.y),abs(last.y))>.98;
  int increment=cloudDetail>0.?1:2;
  for(int i=0;i<30;i+=increment){
    if(trans<.016)break;
    bool second=(i&1)!=0;
    float width=second?split:1.-split;
    float j=.22+.56*fract(float(i)*.618034)+jitter;
    float offset=float(i/2)+(second?1.-split:0.)+j*width;
    float t=a+offset*stride;
    vec3 pos=point+rd*t;
    float h=length(pos)-earthR;
    vec3 n=normalize(pos);
    float cover=polar?weather(n,0.):textureLod(map10,startUV+deltaUV*(offset/15.),0.).r;
    if(h>=6.7+5.*cover||h<=1.45)continue;
    vec3 p=pos+vec3(.018,0.,.012)*time;
    float d=puff(p,h,cover,sharp);
    if(d<.006)continue;
    float s=dot(n,light);
    float sh=puff(p+1.72*light,h+1.72*s,cover,sharp);
    float amb=smoothstep(1.4,8.,h);
    float edge=front*(1.-d)*exp(-sh*5.);
    float illum=exp(-2.85*sh)*(.28+.52*amb+front*.21)+edge*.79;
    vec3 rgb=vec3(.279,.373,.516)*(.71+amb*.54)+earthSun(s)*illum;
    rgb=mix(vec3(.044,.07,.116)*(.6+amb),rgb,earthDay(s+.028));
    float alpha=1.-exp(-1.3*d*stride*width);
    sum+=alpha*trans*rgb;
    trans*=1.-alpha;
  }
  float opacity=1.-trans;
  if(opacity<=.001)return vec4(0);
  vec3 color=sum/opacity;
  // Keep fine wisps on a continuous shell. Projecting onto the sampled
  // depth of each cloud stretches them across gaps between cloud banks.
  vec3 p=point+rd*(a+span*.34)+vec3(.018,0.,.012)*time;
  float turbulence=fbm(p*.69);
  float fleck=fbm(p*2.48+1.15*turbulence);
  float billow=.63*(turbulence-.5)+.37*(fleck-.5);
  float fringe=smoothstep(0.,.21,opacity)*(1.-smoothstep(.63,1.,opacity));
  color*=1.+billow*(.34+.41*fringe);
  return vec4(color,sat(opacity+fringe*billow*.65));
}

vec3 earthClouds(vec3 c,vec3 rd,vec3 up,vec3 light,float height,float limit,inout vec3 beam){
  float y=dot(rd,up),proj=-(earthR+height)*y;
  float outer=proj*proj+(12.-height)*(2.*earthR+height+12.);
  if(outer<=0.)return c;
  float inner=proj*proj+(1.45-height)*(2.*earthR+height+1.45);
  float a=max(0.,proj-sqrt(outer)),b=min(limit,proj+sqrt(outer));
  if(height<1.45)a=proj+sqrt(max(0.,inner));
  else if(inner>=0.&&proj>0.)b=min(b,proj-sqrt(inner));
  if(b<=a)return c;
  float volume=1.-smoothstep(31.,121.,a);
  vec4 cloud=vec4(0);
  if(volume<1.){
    float t=mix(a,b,.5);
    vec3 n=normalize(up*(earthR+height)+rd*t);
    cloud=earthDeck(n,rd,light,t);
    cloud.a*=smoothstep(0.,9.,b-a);
  }
  if(volume>0.){
    vec4 local=earthCloudVolume(up,rd,light,height,a,b);
    float opacity=mix(cloud.a,local.a,volume);
    cloud.rgb=mix(cloud.rgb*cloud.a,local.rgb*local.a,volume)/max(.0001,opacity);
    cloud.a=opacity;
  }
  float haze=(1.-exp(-a*.032))*exp(-height*.134);
  cloud.rgb+=vec3(.017,.028,.052)*(1.-earthDay(dot(up,light)))*volume;
  // The cloud itself fades into distant haze. Direct sunlight still
  // traverses its full optical depth, even at a grazing angle.
  float thin=1.-cloud.a;
  beam*=thin*thin;
  if(nearID==3&&height<100.){
    float angle=length(rd-light);
    float rim=thin*(.4+1.7*cloud.a)*exp(-angle*13.);
    cloud.rgb+=earthSun(dot(up,light))*rim*photometry.z*(1.-smoothstep(12.,100.,height));
  }
  return mix(c,cloud.rgb,cloud.a*(1.-.95*haze));
}

bool earthGround(vec3 up,vec3 rd,vec3 light,float y,float height,float weight,inout float distanceKm,out vec3 n,out vec3 c);
vec3 earthView(vec3 bg,vec3 rd,vec3 light,bool disk,float distanceKm,vec3 normal,vec3 beam){
  vec3 up=-normalize(center[3]);
  float height=nearID==3?alt:(length(center[3])-1.)*earthR;
  float y=dot(up,rd);
  float tangent=(earthR+height)*sqrt(max(0.,1.-min(0.,y)*min(0.,y)))-earthR;
  if(!disk&&(tangent>160.||distanceKm<-(earthR+height)*y-1500.))return bg+beam;
  // Solve for one opaque hit before applying either material scale. Clouds
  // are clipped against that same hit, including along the shoreline.
  vec3 c=vec3(0);
  bool local=false;
  if(nearID==3&&height<98.&&y<.78){
    float weight=disk?1.-smoothstep(64.,98.,distanceKm):1.-smoothstep(2.,8.,height);
    if(weight>0.){
      vec3 point;
      local=earthGround(up,rd,light,y,height,weight,distanceKm,point,c);
      if(local){normal=point;disk=true;}
    }
  }
  float distant=local?smoothstep(25.,60.,distanceKm):1.;
  if(!disk)c=earthHorizon(bg,up,rd,light,y,height,tangent,beam);
  else if(distant>0.){
    vec3 orbital=earthOrbit(normal,rd,light,distanceKm);
    if(height<42.){
      float air=(1.-smoothstep(1.,42.,height))*(1.-exp(-distanceKm*.021));
      vec3 haze=earthHaze(dot(up,light),dot(rd,light));
      orbital=mix(orbital,haze,air);
    }
    c=local?mix(c,orbital,distant):orbital;
  }
  c=earthClouds(c,rd,up,light,height,distanceKm,beam);
  if(!disk)c+=beam;
  if(disk){
    vec3 point=rd*distanceKm;
    c*=1.-.91*occlusion(point,normalize(sun-point),9)*earthDay(dot(normal,light));
  }
  float mu=disk?sat(dot(-rd,normal)):0.;
  float s=dot(light,disk?normal:normalize(up-rd*min(0.,y)));
  float thin=smoothstep(.0,1.,height/earthR);
  float limb=disk?exp(-mu*5.48):exp(-max(0.,tangent)*mix(.029,.009,thin));
  limb*=smoothstep(8.,145.,height)*(1.-smoothstep(70.,160.,tangent));
  vec3 tint=mix(vec3(.1,.425,.901),vec3(1.1,.392,.13),.92*exp(-abs(s+.03)*13.));
  float back=pow(sat(dot(light,rd)),34.);
  float dusk=smoothstep(-.33,-.115,s)*(1.-smoothstep(-.08,.12,s));
  // A thin copper arc remains along the refracting edge of the umbra.
  c+=tint*limb*(.021+.49*earthDay(s+.056));
  c+=vec3(1.,.29,.063)*limb*dusk*(.083+.83*back)*(disk?exp(-mu*9.):1.);
  return c;
}
