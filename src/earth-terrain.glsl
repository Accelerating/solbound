// The tile origins are reduced in double precision on the CPU. Blend the
// strongest of the three projections, so slopes stay fixed when banking.
uniform vec4 earthTile[7];
uniform bool openOcean;
vec3 tileWeights;
float earthPixel;
vec4 soilTile(vec3 p,int i,float t){
  vec4 tile=earthTile[i];
  vec3 uv=tile.xyz+p*tile.w;
  float lod=log2(max(1.,earthPixel*t*tile.w));
  vec4 v=vec4(0);
  if(tileWeights.x>0.)v+=tileWeights.x*textureLod(terrainMap,uv.zy,lod);
  if(tileWeights.y>0.)v+=tileWeights.y*textureLod(terrainMap,uv.xz,lod);
  if(tileWeights.z>0.)v+=tileWeights.z*textureLod(terrainMap,uv.yx,lod);
  return v;
}
float soilHeight(vec3 p,int i,float t){
  // Resolve metre-scale terraces on the three broadest layers without
  // forcing full-resolution sampling beyond the near slope.
  if(i<3&&t<.24){
    vec4 tile=earthTile[i];
    float fade=smoothstep(1.,2.,max(t/.12,2.*earthPixel*t*tile.w));
    if(fade<1.){
      float h=preciseHeight(terrainMap,tile.xyz+p*tile.w,tileWeights);
      if(fade==0.)return h-.315;
      return mix(h,relief(soilTile(p,i,t)),fade)-.315;
    }
  }
  return relief(soilTile(p,i,t))-.315;
}
const vec3 earthScale[6]=vec3[6](
  vec3(2.66,88.,140.),vec3(.416,22.,44.),vec3(.045,3.,8.),
  vec3(.0054,.53,1.1),vec3(.00086,.081,.17),vec3(.000092,.009,.021));
float soilGain(int i,float t){
  vec3 k=earthScale[i];
  return k.x*(1.-smoothstep(k.y,k.z,t));
}
// Skew the wave profile to give the dunes a long windward slope and a
// sharper slip face. Integral frequencies keep the crests fixed on wrap.
float dunes(vec3 p){
  vec3 uv=earthTile[1].xyz+p*earthTile[1].w;
  float bend=sin(dot(uv,vec3(7.,4.,5.))*2.*PI);
  float arc=cos(dot(uv,vec3(12.,9.,-4.))*2.*PI+.82*bend);
  float phase=fract(dot(uv,vec3(23.,-16.,21.))+.29*bend+.14*arc);
  float h=min(phase/.64,(1.-phase)/.36);
  return h*h*(2.7-1.7*h)*(.78+.18*arc);
}
float sandCover;
float upland(vec3 p,float t){
  float height=0.;
  for(int i=0;i<6;i++){
    if(t>=earthScale[i].z)break;
    height+=soilHeight(p,i,t)*soilGain(i,t);
  }
  if(sandCover>.01)height+=.085*sandCover*(dunes(p)-.34);
  return height;
}
float landDatum(float scaleH){
  return max(.015,.56+scaleH*upland(vec3(0),0.));
}
vec3 soilSlope(vec3 p,vec3 east,vec3 north,float t){
  vec3 sum=vec3(0.);
  for(int i=0;i<6;i++){
    if(t>=earthScale[i].z)break;
    float e=max(1./earthTile[i].w,t*earthPixel)/float(textureSize(terrainMap,0).x);
    vec3 u=east*e,v=north*e;
    float a=soilHeight(p-u,i,t),b=soilHeight(p+u,i,t);
    float c=soilHeight(p-v,i,t),d=soilHeight(p+v,i,t);
    float cavity=a+b+c+d-4.*soilHeight(p,i,t);
    sum+=vec3(.5*(a-b),.5*(c-d),cavity)*soilGain(i,t)/e;
  }
  if(sandCover>.01){
    float e=max(.001,t*fov/size.y);
    sum.xy+=.0425*sandCover*vec2(dunes(p-e*east)-dunes(p+e*east),
      dunes(p-e*north)-dunes(p+e*north))/e;
  }
  return sum;
}

// The night atlas only tells us where a settlement is. Subdivide it into
// curved arterial roads, residential blocks and isolated pinpoints of light.
vec3 cityStreets(vec3 p,vec3 up,float t,vec3 city){
  vec3 uv=earthTile[1].xyz+p*earthTile[1].w;
  vec3 a=abs(up);
  vec2 v=a.x>max(a.y,a.z)?uv.zy:a.y>a.z?uv.xz:uv.xy;
  vec2 district=vec2(2.*v.x+v.y,2.*v.y-v.x);
  district+=.013*sin(2.*PI*district.yx*2.)+.004*cos(6.*PI*district);
  float pixelKm=t*2.*fov/size.y;
  vec2 blocks=fract(district*28.);
  float cell=hash(floor(fract(district)*28.));
  vec2 d=abs(blocks-.5);
  float b=5.*pixelKm;
  float streets=(1.-smoothstep(.002,.019+b,min(d.x,d.y)))*(.016/(.016+b));
  vec2 route=abs(fract(district*5.+.37)-.5);
  float road=(1.-smoothstep(.001,.008+pixelKm,min(route.x,route.y)))*(.009/(.009+pixelKm));
  vec2 lot=fract(district)*448.;
  float lamp=hash(floor(lot));
  float radius=length(fract(lot)-.5);
  float windows=smoothstep(.62,.97,lamp)*smoothstep(.23,.77,cell);
  windows*=exp(-radius*radius*19.);
  float lights=windows*(1.-smoothstep(.005,.022,pixelKm))+.61*streets+.93*road;
  vec3 tint=mix(vec3(1.,.415,.096),vec3(.64,.847,1.),smoothstep(.55,.92,cell));
  return (tint*sqrt(city.r)*lights+city*.034)*smoothstep(.018,.47,t);
}

// Long swell carries the short waves. Use the same displacement function
// for parallax and normals so the reflection follows the moving crests.
float swell(vec3 p){
  vec3 v=(earthTile[3].xyz+p*earthTile[3].w)*(2.*PI);
  float a=dot(v,vec3(5.,-3.,4.))+time*1.09;
  float b=dot(v,vec3(3.,7.,-6.))+time*1.53;
  float c=dot(v,vec3(18.,2.,-9.))-time*2.2;
  return .000245*sin(a+.47*sin(b))+.000113*sin(b)+.000051*sin(c+sin(a));
}
vec3 waterSurface(vec3 p,vec3 up,vec3 rd,vec3 light,float t,float s,float shelf,float shadow){
  // Swell and capillary waves travel at different velocities. Filter the
  // steep components out into a broader reflection as distance grows.
  vec3 normal=up;
  if(t<.63){
    float weight=1.-smoothstep(.12,.63,t);
    vec3 shift=(rd-up*dot(up,rd))/min(-.068,dot(up,rd));
    vec3 start=p;
    for(int j=0;j<3;j++)p=start+shift*weight*swell(p);
    vec3 e=vec3(.00037,0.,0.);
    normal+=weight*(swell(p)-vec3(swell(p+e),swell(p+e.yxy),swell(p+e.yyx)))/e.x;
  }
  float foam=0.;
  for(int i=1;i<7;i++){
    if(t>2.3/earthTile[i].w)break;
    vec4 tile=earthTile[i];
    vec3 wind=i%2==1?vec3(.84,.44,-.49):vec3(.56,-.28,.91);
    vec3 v=tile.xyz+p*tile.w+wind*(time*.0049*sqrt(tile.w));
    float lod=log2(max(1.,earthPixel*t*tile.w*.64));
    vec3 slope=vec3(0.);
    if(tileWeights.x>0.)slope.zy+=tileWeights.x*(textureLod(terrainMap,v.zy,lod).ba-.5);
    if(tileWeights.y>0.)slope.xz+=tileWeights.y*(textureLod(terrainMap,v.xz,lod).ba-.5);
    if(tileWeights.z>0.)slope.yx+=tileWeights.z*(textureLod(terrainMap,v.yx,lod).ba-.5);
    normal+=slope*vec3(.237,.197,.237)*(.51+.61*smoothstep(1.,3.,float(i)));
    foam+=length(slope)*.3;
  }
  normal=normalize(normal);
  vec3 reflected=reflect(rd,normal);
  float vertical=abs(dot(reflected,up));
  float fresnel=.031+.84*pow(1.-sat(-dot(normal,rd)),4.6);
  float day=earthDay(s);
  vec3 sunset=earthSun(s);
  vec3 haze=mix(vec3(.76,.864,.954),sunset,exp(-abs(s)*7.));
  vec3 sky=mix(haze,vec3(.107,.348,.617),1.-exp(-4.5*vertical));
  float alignment=sat(dot(reflected,light));
  vec3 reflectedRay=reflected+up*(vertical-dot(reflected,up));
  float reflectedCloud=cloudProbe(earthR*up,reflectedRay);
  vec3 deck=mix(vec3(.302,.389,.511),sunset,.33+.54*pow(alignment,12.));
  sky=mix(sky,deck,.83*reflectedCloud);
  vec3 water=mix(vec3(.006,.107,.161),vec3(.046,.416,.401),shelf);
  vec3 c=mix(water,sky,fresnel);
  c+=vec3(.56,.86,.95)*smoothstep(.485,.73,foam);
  c*=1.-shadow*.48;
  float roughness=smoothstep(.8,17.,t);
  float glint=pow(alignment,35.)*.21+pow(alignment,552.)*.78+pow(alignment,3210.)*(2.68-2.27*roughness);
  c+=sunset*glint*(1.-shadow*.84)*(1.-.65*reflectedCloud)*smoothstep(-.04,.045,s);
  c*=.62+.38*shipShadow(rd,light,t);
  vec3 spray=vec3(.058,.122,.154)+vec3(.36,.6,.72)*foam;
  return c*(.066+.934*day)+vec3(.002,.005,.012)+localLamps(rd,normal,t,spray);
}

float dryness(vec3 base){
  return smoothstep(.045,.154,base.r-base.b)*smoothstep(.38,.64,base.r);
}
// Coastlines and dune strength belong to the point on the ground. Using
// the colour under the ship here makes a moving ring at the sampling cutoff.
float earthElevation(vec3 up,vec3 p,float t,out float sea){
  vec3 base=textureLod(map3,sphereUV(earthFrame(normalize(up+p/earthR))),0.).rgb;
  sea=earthWater(base);
  if(sea>=1.)return 0.;
  sandCover=dryness(base);
  return (1.-sea)*max(.015,.56+(1.-.24*sandCover)*upland(p,t));
}

bool earthGround(vec3 up,vec3 rd,vec3 light,float y,float height,float weight,inout float distanceKm,out vec3 n,out vec3 c){
  vec3 w=abs(up);
  float peak=max(max(w.x,w.y),w.z);
  w=smoothstep(vec3(peak-.24),vec3(peak),w);
  tileWeights=w/(w.x+w.y+w.z);
  earthPixel=2.*fov*float(textureSize(terrainMap,0).x)/size.y;
  vec3 stride=rd-y*up;
  vec3 centre=textureLod(map3,sphereUV(earthFrame(up)),0.).rgb;
  float ocean=earthWater(centre);
  waterBelow=ocean;
  float dry=dryness(centre);
  sandCover=dry;
  float scaleH=1.-.24*dry;
  float eye=weight*.003+height;
  if(ocean<1.)eye+=weight*(1.-ocean)*landDatum(scaleH);
  if(ocean==1.&&y>.16&&height<1.)return false;
  float t=eye>2.6?(eye-2.6)/max(.00001,-y):.0003;
  float previous=0.,above=height+.003;
  bool hit=false;
  float plain=0.;
  // Only bypass the coast/relief search when the entire local cap is
  // sea. Rationalise the near root so metre-scale heights retain precision.
  if(openOcean){
    float toward=-(earthR+eye)*y;
    float c=eye*(2.*earthR+eye);
    float disc=toward*toward-c;
    if(toward<=0.||disc<0.)return false;
    t=c/(toward+sqrt(disc));
    hit=t<=100.;
  }else for(int i=0;i<83;i++){
    if(t>100.||eye+y*t>2.62)break;
    vec3 p=stride*t;
    float sea;
    float z=earthElevation(up,p,t,sea);
    float diff=eye+y*t+sphereDrop(dot(p,p),earthR)-weight*z;
    if(diff<=0.){
      // Keep the same coastal blend while refining this first intersection.
      for(int j=0;j<7;j++){
        float m=.5*(t+previous);
        vec3 point=stride*m;
        plain=earthElevation(up,point,m,sea);
        float dh=eye+y*m+sphereDrop(dot(point,point),earthR)-weight*plain;
        if(dh>0.){previous=m;above=dh;}
        else{t=m;diff=dh;}
      }
      t=surfaceHit(previous,t,above,diff);
      hit=true;
      break;
    }
    previous=t;above=diff;
    float slope=sea>=1.?.06:t<.15?1.14:.68;
    float stepSize=diff/max(.24,slope-y);
    float growth=detail==0?.052:.021;
    if(diff<.03&&abs(y)<.25)growth*=.56;
    t+=max(t*growth+.00008,stepSize);
  }
  if(!hit)return false;
  vec3 p=stride*t;
  n=normalize(up*(earthR+eye)+rd*t);
  groundRange=t*1000.;
  distanceKm=t;
  c=vec3(0);
  if(t>=60.)return true;
  vec2 uv=sphereUV(earthFrame(n));
  vec3 base=textureLod(map3,uv,0.).rgb;
  float sea=earthWater(base);
  float s=dot(n,light),day=earthDay(s);
  float shade=cloudShade(n,light,s,0.);
  if(s>0.)shade=mix(shade,cloudProbe(earthR*n,light),.84*smoothstep(0.,.17,s));
  if(sea<1.){
    dry=dryness(base);
    sandCover=dry;
    scaleH=1.-.24*dry;
    vec3 east=normalize(cross(up,abs(up.y)<.92?vec3(0,1,0):vec3(1,0,0)));
    vec3 north=cross(east,up);
    vec3 slope=soilSlope(p,east,north,t)*scaleH;
    vec3 normal=normalize(n+east*slope.x+north*slope.y);
    float ao=clamp(1.-slope.z*.85,.4,1.);
    float cliff=smoothstep(.12,.64,length(slope.xy))*(1.-.94*dry);
    float grain=soilHeight(p,6,t);
    float soil=soilHeight(p,2,t);
    float scrub=soilHeight(p,3,t);
    float grit=soilHeight(p,4,t)+soilHeight(p,5,t)+grain;
    float snow=smoothstep(.57,.88,base.b+.13*soil+.19*max(0.,plain-.98));
    float sand=smoothstep(.02,.105,base.r-base.b)*smoothstep(.35,.61,base.r);
    vec3 grass=mix(vec3(.094,.183,.067),vec3(.382,.419,.19),sat(.53+soil+scrub));
    grass*=mix(.51,1.12,smoothstep(.21,.55,base.g));
    vec3 albedo=mix(grass,base*vec3(.933,.761,.566)*(.89+.19*dunes(p)),sand);
    albedo=mix(albedo,vec3(.359,.33,.292)*(.89+.7*soil),cliff);
    albedo=mix(albedo,vec3(.885,.919,.953),snow*(1.-cliff*.7));
    albedo*=clamp(.96+(.43*soil+.53*scrub+.52*grit)*(1.-.52*sand),.49,1.39);
    float shadow=1.;
    if(detail!=0&&s>0.&&s<.83){
      vec3 sunward=light-up*s;
      float stepKm=max(.009,t*.006);
      for(int i=0;i<5;i++){
        float horizon=.56+scaleH*upland(p+sunward*stepKm,t+stepKm);
        shadow=min(shadow,smoothstep(-.04,.12,s+(plain-horizon)/stepKm));
        stepKm*=3.6;
      }
    }
    float diffuse=sat(dot(normal,light));
    float sunlit=diffuse*shadow*(1.-.61*shade)*shipShadow(rd,light,t);
    vec3 ambient=mix(vec3(.58,.754,1.),vec3(.987,.878,.862),sand);
    float skyView=.5+.5*sat(dot(n,normal));
    vec3 indirect=ambient*(.082+.338*day)*skyView+vec3(.31,.232,.156)*(1.-skyView)*day;
    float sheen=min(.54,mineralGlint(normal,rd,light,.84-.23*cliff-.31*snow));
    c=albedo*indirect*ao*ao+(albedo*.87+sheen*.28)*earthSun(s)*sunlit*day*mix(ao,1.,.45*sand);
    c+=localLamps(rd,normal,t,albedo*ao);
    if(day<1.){
      vec3 city=earthCity(uv,0.);
      if(city.r>.001)c+=cityStreets(p,up,t,city)*(1.-day);
    }
  }
  if(sea>0.){
    float shallow=smoothstep(.223,.421,base.g);
    c=mix(c,waterSurface(p,n,rd,light,t,s,shallow,shade),sea);
  }
  float haze=1.-exp(-t*mix(.091,.045,sea)/(1.+height*.27));
  c=mix(c,earthHaze(s,dot(rd,light)),haze);
  return true;
}
