// Venus. Flight altitude is always relative to solid ground. From space the
// visible sphere is the opaque cloud deck, about 66 km above that reference.
const float venusRadius=6052.;
const float venusShell=venusRadius+66.;
#ifndef VENUS_SURFACE
vec3 venusHalo(float limb,float light){
  float day=smoothstep(-.18,.43,light);
  vec3 tint=mix(vec3(1.,.43,.15),vec3(1.,.93,.79),day);
  return tint*(.014+.98*smoothstep(-.32,.14,light))*
    (1.32*exp(-limb*510.)+.35*exp(-limb*118.)+.047*exp(-limb*32.));
}

vec3 venusOrbit(vec3 n,vec3 rd,vec3 light){
  float mu=sat(dot(-rd,n)),sunUp=dot(n,light);
  float rangeKm=max(0.,dot(center[2],rd)*venusRadius-mu*venusShell);
  float footprint=2.*fov*rangeKm/size.y;
  // Differential zonal winds stretch the temperate clouds. Low latitudes
  // retain their irregular convective cells. Sample the veil on a higher shell.
  vec3 q=n*venusAxes;
  q.xy=rot(-.047)*q.xy;
  float lat=abs(q.y);
  float wind=time*.000017;
  float shear=1.35*sqrt(lat*lat+.007)+.09*sin(q.y*7.1+1.6);
  q.xz=rot(.61+wind+shear)*q.xz;
  float swirls=fbm(q*5.9+vec3(5.3,7.,wind*18.));
  vec3 stream=q;
  stream.xz=rot((swirls-.5)*.33)*stream.xz;
  stream.y+=(swirls-.5)*.089;
  vec2 uv=sphereUV(normalize(stream));
  float lod=max(0.,log2(max(.001,footprint)*float(textureSize(map2,0).x)/(38500.*sqrt(max(.09,mu)))));
  vec3 cloud=textureLod(map2,uv,lod).rgb;
  float height=(cloud.g-.74)*2.26;
  float stretch=1.+3.4*smoothstep(.08,.65,lat);
  // Advect the long streaks in the wind frame. Both hemispheres bend
  // towards the equator while the high veil drifts at a different speed.
  vec3 jet=stream;
  jet.y+=.061*sin(3.7*q.z+q.x*2.+q.y*4.)+.023*noise(q*14.);
  jet.xz=rot(1.6*shear)*jet.xz;
  float lane=fbm(jet*vec3(4.2,20.,4.2)+.41*swirls);
  vec3 p=jet*vec3(12.,22.*stretch,12.);
  float rolls=fbm(p+.57*noise(p*1.8)+lane*1.37);
  float t=sqrt(mu*mu+.0026)-mu;
  vec3 upper=normalize(n-t*rd)*venusAxes;
  upper.xz=rot(1.7*wind)*upper.xz;
  vec3 v=upper*vec3(69.,82.*stretch,69.)+vec3(swirls,rolls,swirls)*2.6;
  float silk=fbm(v);
  float tufts=0.;
  if(footprint<10.){
    vec3 a=upper*460.+vec3(silk,swirls,rolls)*4.;
    float cells=fbm(a);
    float crest=fbm(a+(light*venusAxes)*.41);
    tufts=((cells-.49)*.27+(cells-crest)*.42)*(1.-smoothstep(1.,10.,footprint));
    if(footprint<3.&&detail!=0)tufts+=(fbm(a*6.+cells)-.49)*.19*(1.-smoothstep(.6,3.,footprint));
  }
  float vapor=clamp(.53+height+.24*(swirls-.5)+.66*(lane-.5)+.415*(rolls-.5)+.24*(silk-.5)+tufts,.025,1.);
  float ramp=smoothstep(-.27,.15,sunUp);
  float power=pow(.5*(sunUp+.13+sqrt((sunUp+.13)*(sunUp+.13)+.016)),.49);
  vec3 cream=mix(vec3(.697,.516,.312),vec3(1.145,1.112,1.03),vapor);
  vec3 sunset=mix(vec3(1.,.64,.39),vec3(1.,.986,.938),smoothstep(-.09,.37,sunUp));
  vec3 day=cream*sunset*(.18+.83*power);
  vec3 night=vec3(.043,.036,.047)*(.14+vapor);
  vec3 c=mix(night,day,ramp);
  c+=vec3(1.,.77,.51)*ramp*pow(sat(dot(rd,light)),12.)*(.31+.48*vapor)*exp(-mu*3.);
  float limb=exp(-mu*6.);
  c=mix(c,sunset*(.029+1.13*ramp),limb*.81);
  c+=vec3(1.,.69,.44)*exp(-mu*25.)*(.035+.71*smoothstep(-.27,.03,sunUp));
  return c;
}

#else
uniform vec3 venusUp;
uniform sampler2D venusRock;
uniform vec4 venusTile[7];
// The same local offset projects onto three planet-fixed planes. Blend only
// near their boundaries. A stationary cell stays fixed during low passes.
vec3 vWeights;
float vFootprint;
vec4 basalt(vec3 offset,int layer,float distanceKm){
  vec4 tile=venusTile[layer];
  vec3 p=tile.xyz+offset*tile.w;
  float lod=log2(max(1.,vFootprint*distanceKm*tile.w));
  vec4 value=vec4(0);
  if(vWeights.x>0.)value+=vWeights.x*textureLod(venusRock,p.zy,lod);
  if(vWeights.y>0.)value+=vWeights.y*textureLod(venusRock,p.xz,lod);
  if(vWeights.z>0.)value+=vWeights.z*textureLod(venusRock,p.yx,lod);
  return value;
}
// Per layer: amplitude, distance to begin fading and cutoff (km).
const vec3 reliefScale[6]=vec3[6](
  vec3(1.21,92.,100.),vec3(.113,22.,36.),vec3(.0135,3.,7.),
  vec3(.00126,.3,.7),vec3(.000322,.05,.115),vec3(.000039,.009,.019));
float layerGain(int i,float t){
  vec3 s=reliefScale[i];
  return s.x*(1.-smoothstep(s.y,s.z,t));
}
float elevation(vec3 p,int i,float t){
  if(i>=3)return basalt(p,i,t).b-.3;
  // Return to mip filtering before the finer folds become subpixel.
  float fade=smoothstep(1.,2.,max(t/.12,2.*vFootprint*t*venusTile[i].w));
  if(fade<1.){
    vec4 tile=venusTile[i];
    vec3 uv=tile.xyz+p*tile.w;
    float h=preciseHeight(venusRock,uv,vWeights);
    if(fade==0.)return h-.4;
    return mix(h,dot(basalt(p,i,t).rg,vec2(4080.,15.))/4095.,fade)-.4;
  }
  return dot(basalt(p,i,t).rg,vec2(4080.,15.))/4095.-.4;
}
float basaltHeight(vec3 p,float t){
  float h=0.;
  for(int i=0;i<6;i++){
    if(t>=reliefScale[i].z)break;
    h+=layerGain(i,t)*elevation(p,i,t);
  }
  return h-.5*dot(p,p)/venusRadius;
}
float venusDatum(){
  return basaltHeight(vec3(0),0.);
}

// Each scale needs its own normal footprint. Differencing the entire height
// field at millimetre spacing would expose individual 30 m highland texels.
vec3 rockGradient(vec3 p,float t,vec3 east,vec3 north){
  float pixelKm=t*1.65*fov/size.y;
  float texel=1./float(textureSize(venusRock,0).x);
  vec3 total=vec3(0.);
  for(int i=0;i<6;i++){
    if(t>=reliefScale[i].z)break;
    float e=max(pixelKm,texel*(i<3?.91:.67)/venusTile[i].w);
    vec3 x=e*east,z=e*north;
    float h=elevation(p,i,t);
    float l=elevation(p-x,i,t),r=elevation(p+x,i,t);
    float u=elevation(p-z,i,t),v=elevation(p+z,i,t);
    float bowl=l+r+u+v-4.*h;
    if(detail!=0&&i>=3){
      float horizon=elevation(p+5.*(z+x),i,t)+elevation(p-5.*(z+x),i,t);
      bowl+=max(horizon-2.*h,0.)*.16;
    }
    total+=vec3(.5*(l-r),.5*(u-v),bowl)*layerGain(i,t)/e;
  }
  return total;
}

float venusTrace(vec3 dir,float y,float eye){
  if(eye>1.4&&y>=0.)return -1.;
  float t=eye>1.4?(eye-1.4)/max(.0001,-y):.0003;
  float previous=0.,above=alt+.003;
  for(int i=0;i<98;i++){
    if(t>90.||eye+y*t>1.45)break;
    float gap=eye+y*t-basaltHeight(dir*t,t);
    if(gap<=0.){
      for(int j=0;j<9;j++){
        if(detail==0&&j==6)break;
        float m=.5*(previous+t);
        float dh=eye+y*m-basaltHeight(dir*m,m);
        if(dh>0.){previous=m;above=dh;}
        else{t=m;gap=dh;}
      }
      return surfaceHit(previous,t,above,gap);
    }
    previous=t;above=gap;
    float growth=(detail==0?.052:.015)+.115*smoothstep(46.,93.,float(i));
    if(gap<.03&&abs(y)<.25)growth*=.56;
    float slope=t<.16?1.13:.64;
    t+=max(t*growth+.000085,gap/max(.34,slope-y));
  }
  return -1.;
}

// Thick overcast diffuses the light. Occlusion at different distances, dark
// fissures and rough broken edges carry most of the contrast at ground level.
vec3 venusSurface(vec3 rd,vec3 up,vec3 light,vec3 haze,float day,vec3 background){
  float y=dot(rd,up);
  if(y>.68||alt>=42.)return background;
  vec3 dir=rd-up*y;
  vec3 a=abs(up);
  float edge=max(max(a.x,a.y),a.z);
  vec3 w=smoothstep(vec3(edge-.205),vec3(edge),a);
  vWeights=w/(w.x+w.y+w.z);
  vFootprint=float(textureSize(venusRock,0).x)*2.*fov/size.y;
  float eye=alt+.003+venusDatum();
  float t=venusTrace(dir,y,eye);
  if(t<0.)return background;
  groundRange=t*1000.;
  vec3 p=t*dir;
  vec3 east=normalize(cross(up,abs(up.y)<.9?vec3(0,1,0):vec3(1,0,0)));
  vec3 north=cross(east,up);
  vec3 reliefSample=rockGradient(p,t,east,north);
  vec2 slope=reliefSample.xy;
  float ao=clamp(.98-.48*reliefSample.z,.31,1.);
  // Break up tile repetitions with kilometre-scale mineral deposits. These
  // frequencies all wrap over the same 512 km period as groundX.
  vec3 region=groundX+p;
  float dust=noise(region*.5)-.5;
  float streak=noise(region*vec3(2.,4.,1.)+.55*dust)-.5;
  float reflectance=.95+.31*dust+.36*streak+.29*(noise(region*19.)-.5);
  if(t<1.3){
    vec4 shelf=basalt(p,3,t);
    reflectance*=1.+(.26*(shelf.a-.5)+.44*(shelf.r-.38))*(1.-smoothstep(.24,1.3,t));
  }
  if(t<.23){
    vec4 plate=basalt(p,4,t);
    vec4 chips=basalt(p,5,t);
    vec4 grit=basalt(p,6,t*.38);
    float close=1.-smoothstep(.09,.23,t);
    float fleck=plate.a-.5+.92*(chips.a-.5)+1.12*(grit.a-.5);
    reflectance*=clamp(1.+fleck*1.18*close,.19,1.67);
    slope+=vec2(grit.a-.5,grit.b-.3)*(.82*close);
  }
  vec3 normal=normalize(up+slope.x*east+slope.y*north);
  vec3 lampDir=normalize(light+up*1.27);
  float soft=.24+.42*sat(dot(normal,up))+.51*sat(dot(normal,lampDir))*(.68+.32*shipShadow(rd,lampDir,t));
  float oxidation=sat(.54+.49*dust+.51*streak+.38*(eye+t*y));
  vec3 rock=mix(vec3(.263,.215,.176),vec3(.631,.473,.276),oxidation);
  vec3 color=rock*reflectance*ao;
  float wall=1.-sat(dot(normal,up));
  float rough=mix(.57,.91,sat(oxidation+.32*dust));
  float sheen=min(.44,mineralGlint(normal,rd,lampDir,rough));
  vec3 bounce=vec3(.32,.133,.045)*wall*day;
  vec3 lit=color*(vec3(.096,.072,.064)+day*soft*vec3(1.081,.988,.849)+bounce)*(.52+.48*ao);
  lit+=vec3(.371,.232,.113)*sheen*day*ao;
  lit+=localLamps(rd,normal,t,color);
  float opacity=1.-exp(-t*(.265+.034*dust)/(1.+alt*.146));
  return mix(mix(lit,haze,opacity),background,max(smoothstep(20.,42.,alt),smoothstep(40.,85.,t)));
}

#endif

// Spherical cloud volume from 45 to 72 km. The chord is bounded smoothly
// near the horizon. A second density sample towards the light shades the tops.
vec3 venusClouds(vec3 color,vec3 rd,vec3 up,vec3 light){
  float y=dot(rd,up);
  float eye=venusRadius+alt;
  float proj=-eye*y;
  float outer=proj*proj+(72.-alt)*(2.*venusRadius+72.+alt);
  if(outer<=0.)return color;
  float start=max(0.,proj-sqrt(outer));
  float end=proj+sqrt(outer);
  float inner=proj*proj+(45.-alt)*(2.*venusRadius+45.+alt);
  if(alt<45.){
    if(y<=0.)return color;
    start=proj+sqrt(max(0.,inner));
  }
  if(start>=end)return color;
  float weight=(1.-smoothstep(70.,198.,start))*smoothstep(19.,46.,alt);
  weight*=mix(smoothstep(.0,.48,y),1.,smoothstep(44.,52.,alt));
  if(weight<=0.)return color;
  float span=27.*(1.-exp(-(end-start)/27.));
  float stepLen=span/(detail==0?8.:14.);
  float t=start+stepLen*(.445+.11*hash(gl_FragCoord.xy));
  vec3 pos=up*eye;
  vec3 drift=cross(vec3(0,1,0),up)*time;
  vec3 mid=normalize(pos+rd*(start+.5*span));
  float sunUp=dot(light,mid);
  float day=smoothstep(-.24,.14,sunUp);
  float forward=pow(sat(dot(rd,light)),6.);
  vec3 scatter=vec3(0.);
  float trans=1.;
  for(int i=0;i<14;i++){
    if((detail==0&&i>=8)||trans<.016)break;
    vec3 point=pos+rd*t;
    float height=length(point)-venusRadius;
    if(height<44.)break;
    float h=(height-45.)/27.;
    vec3 q=(point+drift*(.059+.032*h))*.102+up*(height*.115);
    float base=noise(q);
    vec3 curls=q.yzx*4.1+base;
    float fine=noise(curls);
    float high=noise(q*12.6+fine);
    float vapor=.44*base+.31*fine+.25*high;
    float envelope=smoothstep(.0,.2,h)*smoothstep(-.06,.27,h+.25*(vapor-.52))*
      (1.-smoothstep(.74,1.,h+.56*(.5-vapor)))*(1.-smoothstep(.94,1.,h));
    float density=envelope*(.082+.86*smoothstep(.3,.73,vapor));
    float alpha=1.-exp(-density*stepLen*.69);
    float shade=sat(.56+1.19*(base-noise(q+light*.38))+.44*(fine-.5)+.38*(high-.5));
    if(detail!=0)shade+=.48*(fine-noise(curls+light.yzx*.45))+.24*(noise(q*33.)-.5);
    float direct=smoothstep(.3,1.,h)*(.35+.8*shade);
    float bright=.57+.125*h+.28*direct+.12*(shade-.5)+.105*forward;
    bright+=forward*(.11+.35*direct)*exp(-density*2.6);
    bright*=.82+.21*shade+.13*h;
    vec3 tint=mix(vec3(1.,.64,.29),vec3(.99,.958,.876),smoothstep(.03,1.,h));
    tint*=mix(vec3(1.,.6,.29),vec3(1.),smoothstep(-.14,.35,sunUp));
    vec3 lit=mix(vec3(.034,.025,.035),tint,day)*bright;
    scatter+=lit*alpha*trans;
    trans*=1.-alpha;
    t+=stepLen;
  }
  return mix(color,color*trans+scatter,weight);
}

vec3 venusAir(vec3 space,vec3 rd,vec3 up,vec3 light){
  float sunUp=dot(up,light),y=dot(up,rd);
  float day=smoothstep(-.26,.23,sunUp);
  float raySun=sat(dot(rd,light));
  vec3 skyColor=space;
  if(alt<140.){
    // Haze above the cloud tops gradually extinguishes the stars and sun.
    float cover=(1.-smoothstep(70.,137.,alt))*exp(-max(0.,alt-71.)*max(.009,y*.09));
    float horizon=pow(1.-abs(y),4.);
    vec3 air=mix(vec3(.027,.022,.036),vec3(.43,.48,.59)+vec3(.49,.36,.125)*horizon,day);
    air+=vec3(.69,.51,.32)*day*pow(raySun,15.);
    skyColor=mix(space,air,cover*(1.-smoothstep(66.,82.,alt)*smoothstep(.04,.28,-y)));
  }
#ifdef VENUS_SURFACE
  if(alt<66.){
    float low=1.-smoothstep(37.,65.,alt);
    float hazeHeight=smoothstep(.0,47.,alt);
    float glow=pow(raySun,3.);
    float veil=fbm(up*103.+(rd-up*y)*3.7/(.49+abs(y))+time*.001);
    vec3 amber=mix(vec3(1.,.704,.302),vec3(1.,.765,.52),hazeHeight);
    vec3 haze=mix(vec3(.066,.034,.024),amber*(.82+.18*sunUp+.12*glow),day);
    vec3 ceiling=mix(vec3(.019,.013,.015),vec3(.58,.316,.091),day);
    vec3 sky=mix(haze,ceiling,smoothstep(-.16,1.,y)*(.8-.65*hazeHeight));
    sky+=day*amber*(.15*glow+.18*(veil-.5));
    vec3 below=venusSurface(rd,up,light,haze,day,sky);
    skyColor=mix(skyColor,below,low);
  }
#endif
  if(alt>19.)skyColor=venusClouds(skyColor,rd,up,light);
  float arc=pow(raySun,14.)*exp(-abs(sunUp)*5.2)*smoothstep(42.,68.,alt);
  skyColor+=vec3(1.,.64,.29)*arc*.28*exp(-abs(y)*3.1)*photometry.z;
  return skyColor;
}
