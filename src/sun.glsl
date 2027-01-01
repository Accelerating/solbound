// Active regions are shared by the surface bake and the ray/loop intersections.
// Each local frame has its X axis along the pair of magnetic footpoints.
const int regionCount=12;
const vec3 regionPole[regionCount]=vec3[](
  vec3(.9522,-.2736,.1356),vec3(.8896,-.3800,.2533),
  vec3(.8794,-.0608,.4721),vec3(.2883,-.1470,.9462),
  vec3(.3260,-.2196,-.9195),vec3(.7234,-.3375,-.6023),
  vec3(.2609,.9648,.0313),vec3(-.8290,.3335,-.4489),
  vec3(-.7805,-.0514,.6230),vec3(-.1940,.4901,-.8498),
  vec3(-.8423,.4934,.2171),vec3(.5759,-.7422,.3429));
// Tilt, half span, apex height in solar radii.
const vec3 regionShape[regionCount]=vec3[](
  vec3(-2.878,.057,.046),vec3(-2.696,.036,.021),
  vec3(-2.517,.084,.067),vec3(-1.911,.129,.137),
  vec3(1.679,.081,.074),vec3(2.934,.092,.06),
  vec3(.183,.063,.04),vec3(-1.76,.073,.051),
  vec3(1.741,.105,.12),vec3(-1.693,.072,.043),
  vec3(1.536,.124,.082),vec3(-.579,.075,.047));
mat3 solarFrame(vec3 pole,float angle){
  vec3 y=normalize(pole);
  vec3 east=normalize(cross(vec3(0,1,0),y));
  vec3 x=east*cos(angle)+cross(y,east)*sin(angle);
  return mat3(x,y,cross(x,y));
}
#ifdef SOLAR_BAKE
// A seamless tile of convective granules. Distort the lattice at three
// scales, vary the shape of the upwellings, and keep narrow sinking lanes.
float granulation(vec2 uv){
  vec2 p=uv*vec2(64.,32.);
  vec3 a=vec3(uv*256.,19.);
  vec2 flow=vec2(noise(a),noise(a+75.2))-.5;
  vec2 bend=vec2(noise(a*2.),noise(a*2.+13.7))-.5;
  p+=.31*flow+.11*bend;
  vec2 cell=floor(p),f=fract(p);
  float first=5.,second=5.,id=0.;
  for(int y=-1;y<=1;y++)for(int x=-1;x<=1;x++){
    vec2 o=vec2(x,y),key=mod(cell+o,vec2(64.,32.));
    vec2 d=f-o-.04-.92*vec2(hash(key),hash(key+11.6));
    float r=dot(d,d);
    if(r<first){
      second=first;first=r;
      id=hash(key+33.);
    }else second=min(second,r);
  }
  float gap=sqrt(second)-sqrt(first);
  float lane=1.-smoothstep(.0,.17,gap);
  float top=.61+.33*(id-.5)-.28*first+.3*flow.x+.14*bend.x;
  return sat(top+.12*exp(-abs(gap-.19)*10.)-.39*lane+.08*(noise(a*4.)-.5));
}

void main(){
  vec2 uv=screen*.5+.5;
  vec2 angle=vec2((uv.x-.5)*2.,.5-uv.y)*PI;
  vec3 n=vec3(sin(angle.x)*cos(angle.y),sin(angle.y),cos(angle.x)*cos(angle.y));
  vec3 p=n*6.;
  vec3 twist=vec3(fbm(p),fbm(p+18.7),fbm(p+51.3))-.5;
  vec3 q=p+twist*1.47;
  float band=fbm(q*1.9);
  float field=fbm(q*3.1+band*3.);
  float network=fbm(q*11.3+field*4.);
  float thread=exp(-abs(field-.42)*32.);
  float base=.48+.65*(band-.5)+.47*(network-.5)-thread*.13;
  float activity=smoothstep(.56,.84,field);
  float spot=0.;
  for(int i=0;i<regionCount;i++){
    vec3 shape=regionShape[i];
    if(dot(n,regionPole[i])<1.-6.*shape.y*shape.y)continue;
    vec3 loc=n*solarFrame(regionPole[i],shape.x);
    vec2 v=loc.xz/shape.y;
    v+=.34*twist.xy+.23*vec2(field-.5,network-.5);
    float u=sign(v.x);
    vec2 foot=v-vec2(u,0.);
    float dist=length(foot*vec2(.95,1.15));
    float force=exp(-dist*1.65);
    float rotAngle=atan(foot.y,foot.x)+u*force*2.;
    vec3 fan=vec3(cos(rotAngle),sin(rotAngle),dist*.19);
    float fibril=fbm(fan*12.+7.*float(i));
    float activePatch=exp(-dot(v*vec2(.59,1.),v*vec2(.59,1.))*.64);
    activity+=force*(.7+fibril)+activePatch*(.32+2.1*(network-.5));
    base+=force*(fibril-.5)*1.38;
    // Group a large umbra with several smaller trailing pores.
    float d=min(dist,1.85*length(foot-vec2(-u*.33,.18)));
    d=min(d,2.45*length(foot+vec2(u*.45,.12)));
    d*=1.+.25*u+.59*(network-.5)+.45*(fibril-.5);
    float penumbra=(1.-smoothstep(.28,.48,d))*(.63-.52*fibril);
    spot=max(spot,mix(penumbra,1.,1.-smoothstep(.105,.235,d)));
  }
  pixel=vec4(sat(base),sat(activity),spot,granulation(uv));
}
#else
uniform sampler2D solarMap;
const float solarRadius=696340.;

// Compress the radiance range like a solar filter. Keep distinct warm
// midtones even where hot plasma is superimposed on the photosphere.
vec3 solarColor(float t){
  vec3 red=mix(vec3(.115,.014,.009),vec3(.87,.226,.023),smoothstep(-.28,.34,t));
  vec3 gold=mix(red,vec3(1.055,.727,.237),smoothstep(.18,.66,t));
  return mix(gold,vec3(1.13,1.065,.86),smoothstep(.58,1.07,t));
}
vec3 sunFrame(vec3 p){
  return p*solarAxes;
}
float solarCells(vec3 p,vec3 w,float pixelScale){
  vec3 uv=p/32.;
  float lod=log2(max(1.,pixelScale*float(textureSize(solarMap,0).y)/32.));
  float value=0.;
  if(w.x>0.)value+=w.x*textureLod(solarMap,uv.zy*vec2(.5,1.),lod).a;
  if(w.y>0.)value+=w.y*textureLod(solarMap,uv.xz*vec2(.5,1.),lod).a;
  if(w.z>0.)value+=w.z*textureLod(solarMap,uv.yx*vec2(.5,1.),lod).a;
  return value-.52;
}
vec3 photosphere(vec3 n,vec3 rd,float mu){
  float distanceR=max(0.,dot(center[0],rd)-mu);
  float footprint=2.*fov*distanceR/(size.y*sqrt(max(.045,mu)));
  vec3 q=sunFrame(n);
  vec3 w=max(abs(q)-.39,vec3(0));
  w*=w;w*=w;
  w/=dot(w,vec3(1.));
  float lod=log2(max(1.,footprint*float(textureSize(solarMap,0).x)/(2.*PI)));
  vec3 flow=vec3(noise(q*71.+time*.061),noise(q*74.-time*.04),noise(q*79.+21.3))-.5;
  vec2 uv=sphereUV(normalize(q+.0026*flow));
  // Longitude repeats. At the poles keep the global field off the opposite
  // edge of the tile (the alpha/granulation channel repeats on both axes).
  float inset=min(.5,exp2(ceil(lod))*.5/float(textureSize(solarMap,0).y));
  uv.y=clamp(uv.y,inset,1.-inset);
  vec3 map=textureLod(solarMap,uv,lod).rgb;
  float hot=map.g;
  float light=.493+.63*(map.r-.48)+.43*hot;
  vec3 p=q*114.+flow*.83;
  float eddy=fbm(p+time*.033)-.5;
  light+=(.41+.32*hot)*eddy*(1.-smoothstep(.003,.016,footprint));
  light+=.42*solarCells(p+eddy,w,footprint*114.);
  if(footprint<.003){
    vec3 a=q*685.+flow*2.3+eddy;
    float churn=fbm(a*1.4+time*.22)-.5;
    float cells=solarCells(a+churn*.64,w,footprint*685.);
    float fine=.3*churn+.92*cells;
    if(footprint<.00048){
      vec3 b=a*6.39+churn*2.3;
      float plume=fbm(b+time*.32)-.5;
      fine+=(.5*plume+.48*solarCells(b+plume,w,footprint*4377.))*(1.-smoothstep(.00009,.00048,footprint));
      if(detail!=0&&footprint<.00012)
        fine+=.31*(fbm(b*7.3+plume*4.+time*.61)-.5)*(1.-smoothstep(.00002,.00012,footprint));
    }
    light+=fine*(1.-smoothstep(.00048,.003,footprint));
  }
  float limb=sqrt(mu);
  light+=.19*limb-.094;
  light=mix(light,-.21+.24*eddy,map.b);
  // The cores of hot cells and active regions retain energy above white.
  float core=smoothstep(.43,1.09,light);
  vec3 surface=solarColor(light)*(.68+.32*limb)*(.96+.46*core*core+.17*hot);
  // Near the limb the ray grazes a much longer column of the chromosphere.
  float veil=exp(-mu*9.)*(.78+eddy*.54);
  return mix(surface,vec3(1.27,.69,.21),veil);
}

// Intersect each folded sheet of plasma in the local frame of its two
// footpoints. Clip the back of the arch against the opaque photosphere.
vec3 solarArches(vec3 origin,vec3 ray,float limit){
  vec3 emission=vec3(0);
  for(int i=0;i<regionCount;i++){
    vec3 pole=regionPole[i],shape=regionShape[i];
    vec3 toPole=pole-origin;
    float t=clamp(dot(ray,toPole),0.,limit);
    vec3 delta=toPole-t*ray;
    if(dot(delta,delta)>4.*shape.y*shape.y)continue;
    mat3 basis=solarFrame(pole,shape.x);
    vec3 p=-toPole*basis;
    vec3 d=ray*basis;
    float seed=31.*float(i);
    for(int j=-1;j<=1;j++){
      float layer=float(j);
      float tilt=.35*layer+.21*sin(seed+time*.097);
      float incidence=d.z-d.y*tilt;
      if(abs(incidence)<.025)continue;
      float s=(p.y*tilt+shape.y*.042*layer-p.z)/incidence;
      if(s<=0.||s>limit)continue;
      vec3 pos=p+d*s;
      vec2 v=pos.xy/shape.yz;
      v.y+=shape.y*shape.y*.5/shape.z;
      float rim=length(v);
      if(v.y<0.||rim>1.8)continue;
      float top=v.y;
      v.x+=top*(.23*sin(seed+.15*time)+.12*layer+.09*v.x);
      v.y*=1.+.21*v.x+.19*layer;
      float angle=atan(v.y,v.x);
      float flow=angle*2.5+time*.32+seed;
      float wave=fbm(vec3(v*3.,time*.13+seed));
      float radius=length(v)+.24*(wave-.5)+.057*sin(angle*5.+seed+time*.21)*top;
      float dist=abs(radius-.94);
      float twist=radius+.023*sin(flow*3.+radius*14.)+.04*(wave-.5);
      float fibers=noise(vec3(twist*97.,flow+layer,seed));
      float strands=fbm(vec3(twist*33.,flow,seed+layer*.3));
      float glow=exp(-dist*5.)*(.16+strands);
      float fire=exp(-dist*10.)*smoothstep(.415,.74,strands+.46*(fibers-.5));
      float fade=smoothstep(.035,.24,abs(incidence))*smoothstep(0.,.12,top);
      fade*=1.-smoothstep(1.28,1.8,rim);
      fade*=smoothstep(0.,.025*shape.y,min(s,limit-s));
      float pulse=.42+.89*smoothstep(.22,.8,noise(vec3(angle*1.56,seed,time*.29)));
      float knots=smoothstep(.27,.74,fbm(vec3(v*12.,flow+layer)));
      emission+=fade*pulse*(.4+1.4*knots)*(vec3(.55,.142,.026)*glow+vec3(2.46,1.37,.49)*fire);
    }
  }
  return emission;
}

// The projected tangent is the base of the radial streamers. Their direction
// stays in solar coordinates while the camera banks or slides along the limb.
vec3 solarCorona(vec3 pos,vec3 rd,float h,float path){
  // At low altitude, trace through the far side of the corona too. The
  // tangent point alone would collapse into the camera near the horizon.
  float offset=.218-max(path,0.);
  vec3 n=normalize(pos+rd*.5*(offset+sqrt(offset*offset+.0016)));
  vec3 wind=n*(1.+h*.14);
  float plume=fbm(wind*21.+time*.044);
  float stream=fbm(wind*109.+plume*2.-time*.11);
  float scale=.01+plume*plume*.24;
  float ray=.17+.91*stream*stream;
  vec3 c=vec3(1.,.39,.092)*ray*exp(-h/scale)*.91;
  c+=vec3(.94,.39,.087)*exp(-h*8.)*.177;
  if(h<.055){
    float jet=fbm(n*364.+plume*6.+time*.16);
    float reach=.001+.006*stream+.014*pow(jet,3.);
    float glow=exp(-h/reach)*(1.-smoothstep(.031,.055,h));
    c+=vec3(1.,.49,.14)*glow*(.17+1.34*jet);
    c+=vec3(1.,.76,.31)*exp(-h*380.)*.42;
    if(h<.022){
      vec3 jets=normalize(n+rd*(.014*plume+.003*stream));
      float tuft=fbm(jets*189.+stream*2.+time*.093);
      float fuzz=fbm(jets*790.+tuft*4.-time*.28);
      float tips=smoothstep(.47,.79,tuft+.35*fuzz-90.*h);
      c+=vec3(1.,.51,.126)*tips*(.11+.73*fuzz);
    }
  }
  return c*smoothstep(-.15,.19,path)*(1.-smoothstep(.31,.44,h));
}

vec3 solarAtmosphere(vec3 c,vec3 rd,float limit,bool disk){
  vec3 origin=-center[0];
  float path=-dot(origin,rd);
  vec3 projected=origin+rd*max(0.,path);
  float h=max(0.,length(projected)-1.);
  if(h>.44)return c;
  if(!disk&&path>-.42){
    c*=1.-.95*(1.-smoothstep(.0,.44,h))*smoothstep(-.42,.02,path);
    c+=solarCorona(sunFrame(projected),sunFrame(rd),h,path);
  }
  if(h<.25){
    vec3 arc=solarArches(sunFrame(origin),sunFrame(rd),limit);
    c+=arc*(disk?.51:1.)*(1.-smoothstep(.21,.25,h));
  }
  return c;
}

// A low arch over the sub-Earth approach. Its feet are fixed in the
// solar frame of the game. Several neighbouring sheets intersect the
// flight path at different heights. Rays behind the photosphere are clipped.
vec3 solarFilament(vec3 col,vec3 rd){
  const vec3 radial=vec3(.87155046,-.47511363,.12110671);
  const vec3 span=vec3(.26844439,.25569959,-.92873857);
  mat3 basis=mat3(span,radial,cross(radial,span));
  vec3 ray=sunFrame(rd)*basis;
  vec3 eye=(sunFrame(-center[0])-radial)*solarRadius*basis;
  if(length(eye)>16700.)return col;
  float exposure=(1.-smoothstep(9800.,16700.,length(eye)))*smoothstep(448.,1640.,alt);
  vec3 energy=vec3(0.);
  float opacity=0.;
  for(int i=-2;i<=2;i++){
    float sheet=float(i);
    float tilt=.39+.043*sheet;
    float den=ray.z+tilt*ray.y;
    if(abs(den)<.001)continue;
    float t=(sheet*116.-eye.z-tilt*(eye.y-3140.))/den;
    if(t<=0.||t>15000.)continue;
    vec3 hit=eye+ray*t;
    if(hit.y<0.)continue;
    vec2 xy=hit.xy/vec2(4980.,3070.+116.*sheet);
    float a=atan(xy.y,xy.x);
    float v=noise(vec3(a*7.-time*.41,sheet,time*.21));
    float d=length(xy)-.96+.14*(v-.5);
    float twist=noise(vec3(a*26.-time*1.6,d*21.,sheet*8.));
    d+=.055*(twist-.48);
    float taper=smoothstep(0.,221.,t)*(1.-smoothstep(9400.,15000.,t));
    vec3 tube=vec3(a*68.-time*2.8,d*53.,sheet+.12*time);
    float eddy=noise(tube+3.6*twist);
    float filament=noise(tube.yzx*2.85+4.*eddy);
    d+=.034*(eddy-.5)+.014*(filament-.5);
    float core=exp(-abs(d)*23.)*taper;
    float lace=smoothstep(.28,.84,filament*.44+eddy*.56);
    energy+=core*(vec3(.374,.094,.017)+vec3(1.22,.847,.419)*lace*(.38+twist));
    opacity+=taper*exp(-abs(d)*10.)*(.26+.84*eddy);
  }
  // Backlit cooler filaments stand out even against the bright solar disk.
  col*=exp(-vec3(.49,1.43,2.34)*exposure*opacity);
  return col+energy*exposure;
}

// At contact there is no opaque floor. Integrate emission and extinction
// through rising columns, continuing in the same field under the reference
// sphere. Compress the travelled depth once the ship is in free fall.
vec3 solarPlunge(vec3 background,vec3 rd){
  vec3 up=sunFrame(-normalize(center[0]));
  vec3 ray=sunFrame(rd);
  float depth=max(0.,1.-length(center[0]))*solarRadius;
  float heightKm=alt-1380.*log(1.+depth/1380.);
  float opaque=1.-smoothstep(100.,1140.,alt);
  float span=2300.+alt*.57;
  int count=detail==0?14:26;
  float stepKm=span/float(count);
  float jitter=.34+.32*hash(gl_FragCoord.xy);
  float trans=1.;
  float emission=0.;
  float velocity=time*.26;
  vec3 base=up*(solarRadius/830.+heightKm/830.-velocity);
  for(int i=0;i<26;i++){
    if(i>=count||trans<.015)break;
    float t=(float(i)+jitter)*stepKm;
    float z=heightKm+dot(ray,up)*t;
    vec3 p=base+ray*(t/830.);
    // The columns are taller than they are wide. Shear the fine structure
    // progressively as it rises through the cooler layer.
    p-=up*.57*dot(p,up);
    p*=1.38;
    float plume=noise(p);
    float wave=noise(p*2.7+plume*1.9+time*.076);
    vec3 eddy=p*4.8+vec3(wave,plume,wave-plume)*1.8;
    float curl=fbm(eddy);
    float lace=noise(eddy*4.3+curl*6.2);
    float field=.54*plume+.24*wave+.22*curl;
    float skin=exp(-abs(field-.48+.085*(lace-.5))*36.);
    float density=.055+1.32*smoothstep(.42,.68,field)+.73*skin;
    float gas=exp(-max(0.,z)*.00264);
    float absorb=1.-exp(-stepKm*density*(.00146*gas+.00023*opaque));
    float energy=.24+2.71*(field-.54)+1.02*(curl-.5)+.23*(lace-.5)+.29*skin;
    energy+=.085*gas+.19*fall;
    emission+=trans*absorb*energy;
    trans*=1.-absorb;
  }
  // Turbulent backlight revealed through the gaps in the nearer columns.
  vec3 tail=base+ray*(span/830.);
  float curl=fbm(tail*2.1);
  vec3 knot=tail*8.4+6.3*curl;
  float knotLight=fbm(knot);
  float wisp=fbm(knot*4.+knotLight*3.);
  float glow=.57+1.45*(curl-.5)+1.32*(knotLight-.5)+.73*(wisp-.5);
  vec3 behind=mix(background,solarColor(glow+.17*fall),opaque);
  vec3 gasColor=solarColor(emission/max(.001,1.-trans));
  return mix(background,mix(gasColor,behind,trans),1.-smoothstep(700.,3100.,alt));
}
#endif
