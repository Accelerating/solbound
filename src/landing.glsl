// Metres in the hull frame. The eye is three metres above the feet.
// Save the first opaque hit so no plume can pass through a ridge.
uniform mat3 landingFrame;
uniform vec4 engines; // lift, suspended material, cross-track and forward speed
uniform float searchlight;
float groundRange=1.e9;
float waterBelow=0.;

float shipShadow(vec3 rd,vec3 light,float km){
  if(km>.14||alt>.07)return 1.;
  vec3 sunward=light*landingFrame;
  if(sunward.y<=.025)return 1.;
  vec3 p=(rd*landingFrame)*(1000.*km);
  float reach=(-1.31-p.y)/sunward.y;
  if(reach<=0.)return 1.;
  vec2 q=p.xz+sunward.xz*reach;
  q.x=abs(q.x);
  // Nose, delta wing and twin engine nacelles. Widen the penumbra
  // with the separation between the hull and the receiving surface.
  float spine=max(abs(q.y+1.86)-4.64,q.x-1.26+.24*max(0.,q.y+.52));
  float wing=max(max(q.x-4.87,q.y*.69+.53*q.x-.34),-q.y-5.4+.16*q.x);
  float pod=length(vec2(q.x-2.47,q.y-clamp(q.y,-6.05,-2.25)))-.52;
  float blur=.046+.044*reach;
  float cover=1.-smoothstep(-blur,blur,min(spine,min(wing,pod)));
  return 1.-cover*smoothstep(.025,.12,sunward.y)*(1.-smoothstep(16.,64.,reach));
}

float lightCone(vec3 rd){
  float a=max(0.,1.-dot(rd,normalize(view[2]-.046*view[1])));
  float day=smoothstep(-.1,.27,dot(normalize(sun),landingFrame[1]))*photometry.z;
  return searchlight*mix(1.,.14,day)*(.88*exp(-a*34.)+.29*exp(-a*6.4)+.29*(1.-smoothstep(.034,.064,a)));
}

vec3 localLamps(vec3 rd,vec3 n,float km,vec3 albedo){
  if(km>.78)return vec3(0.);
  float dist=km*1000.;
  float facing=sat(dot(n,-rd));
  float reach=nearID==2?64.:158.;
  float cone=lightCone(rd)*(1.-smoothstep(430.,780.,dist))/(1.+pow(dist/reach,2.));
  vec3 lamp=vec3(.82,.928,1.)*cone*(.13+.93*sqrt(facing));
  if(engines.x>.004&&dist<65.){
    vec3 p=(rd*landingFrame)*dist;
    vec2 nozzle=p.xz-vec2(0.,-1.);
    float r=length(vec2(abs(nozzle.x)-2.42,nozzle.y));
    float foot=2.1+.67*max(0.,-p.y);
    float spread=exp(-r*r/(foot*foot))/(1.+dist*dist*.008);
    lamp+=vec3(.37,.72,1.13)*1.72*engines.x*spread*sat(dot(n,landingFrame[1]));
  }
  return albedo*lamp;
}

// Integrate only the short ray segment crossing the exhaust. Suspended
// particles follow a spreading, turbulent sheet. In vacuum the ejecta
// follow low arcs and fall back without producing a lingering fog.
vec3 wake(vec3 bg,vec3 rd,vec3 sunlight){
  if(engines.y<.007||alt>.056)return bg;
  vec3 ray=rd*landingFrame;
  float height=alt*1000.+3.;
  bool airless=nearID==1||nearID==9||(nearID>=10&&nearID!=12);
  float top=airless?3.9:8.;
  if(height>top&&ray.y>=0.)return bg;
  float start=height>top?(height-top)/max(.001,-ray.y):0.;
  float end=min(groundRange,ray.y<0.?(height+1.35)/-ray.y:64.);
  end=min(end,64.);
  if(end<=start)return bg;
  float count=detail==0?6.:10.;
  float stride=(end-start)/count;
  float optical=0.,scatter=0.;
  float age=mod(time,256.);
  float day=smoothstep(-.08,.15,dot(sunlight,landingFrame[1]));
  float back=pow(sat(dot(rd,sunlight)),8.);
  float beam=lightCone(rd);
  float jitter=hash(floor(gl_FragCoord.xy))*.25+.375;
  for(int i=0;i<10;i++){
    if(float(i)>=count)break;
    float t=start+stride*(float(i)+jitter);
    vec3 p=ray*t;
    p.y+=height;
    p.xz+=engines.zw*min(.67,t*.019);
    float radius=length(p.xz);
    float r=radius/(1.+alt*17.);
    float ring=smoothstep(1.,5.,r)*(1.-smoothstep(13.,34.,r));
    if(ring<.003)continue;
    vec2 dir=p.xz/max(radius,.01);
    vec3 flow=vec3(dir*2.15+p.xz*.24,r*.213-age*2.);
    float roll=noise(flow+vec3(0.,p.y*.38,0.));
    float clumps=noise(flow*3.+vec3(p.y*.52,age,roll*1.8));
    float grain=noise(flow*8.+p.y+clumps*3.);
    float channel=.56*roll+.31*clumps+.13*grain;
    float ridge=airless?.22*r*(1.-r/22.):.48+.083*r+2.4*(roll-.38);
    float width=airless?.24+.36*clumps:.65+.6*clumps+1.02*roll;
    float dy=(p.y-ridge)/width;
    float density=ring*exp(-dy*dy)*smoothstep(.22,.78,channel);
    if(airless)density*=.62*smoothstep(.14,.51,grain);
    float amount=density*stride;
    optical+=amount;
    scatter+=amount*(.31+.88*clumps+.82*engines.x*exp(-r*.15));
  }
  vec3 tint=nearID==4?vec3(.94,.523,.288):nearID==2?vec3(.91,.69,.41):
    nearID==11?vec3(.93,.69,.28):nearID==12?vec3(.77,.51,.235):
    nearID==3?mix(vec3(.755,.66,.515),vec3(.77,.92,1.),waterBelow):vec3(.744,.765,.806);
  float sun=day*(.73+back*.57);
  vec3 light=tint*(.072+sun)+vec3(.26,.55,.89)*engines.x*(.39-.28*day)+vec3(.62,.79,1.)*beam*.38;
  float opacity=1.-exp(-optical*engines.y*.24);
  vec3 col=mix(bg,light*scatter/max(.001,optical),opacity);
  // Resolve larger grains and droplets travelling out along the sheet.
  // Constrain the glints to the clear part of each ray before the terrain.
  if((waterBelow>.01||airless)&&ray.y<-.03){
    float t=(height-(airless?.82:1.37))/-ray.y;
    vec2 p=ray.xz*t+engines.zw*min(.67,t*.019);
    float r=length(p);
    float ring=smoothstep(2.,6.,r)*(1.-smoothstep(12.,24.,r));
    if(ring>0.&&t<end){
      vec2 dir=p/r;
      float glint=noise(vec3(135.*dir,r*3.2-age*23.));
      float fine=smoothstep(.78,.94,glint)*ring*smoothstep(0.,.85,end-t);
      col+=vec3(.82,.93,1.)*fine*(airless?.36:waterBelow)*engines.y*(.18+sun+beam*.5);
    }
  }
  return col;
}
