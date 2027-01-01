// One periodic 72 km relief tile per moon. RG stores a 12-bit height
// in [-1,3] km. B is a second, independent fracture/gravel field sampled
// at successively finer scales. A marks salt, hot rock or flooded basins.
precision highp int;
float grainAt(ivec2 p,int k){
  return texelFetch(randMap,((p+k)%k+ivec2(41,83)*k)&255,0).x;
}
float layerNoise(vec2 uv,int k){
  vec2 p=uv*float(k);
  ivec2 i=ivec2(floor(p));
  vec2 f=fract(p);
  f=f*f*(3.-2.*f);
  return mix(mix(grainAt(i,k),grainAt(i+ivec2(1,0),k),f.x),
             mix(grainAt(i+ivec2(0,1),k),grainAt(i+1,k),f.x),f.y);
}
float seam(float p){return abs(fract(p+.5)-.5);}
float bell(float x){return exp(-x*x);}
// A separate periodic material tile. It is sampled across different
// footprints from mountainsides to the stones under the landing gear.
// RG = slopes, B = exposed interior or grains, A = patina.
uniform int layer;
vec3 fragments(vec2 uv,int cells){
  vec2 pos=uv*float(cells);
  ivec2 cell=ivec2(floor(pos));
  vec2 p=fract(pos);
  float first=4.,second=4.,id=0.;
  for(int i=0;i<9;i++){
    ivec2 offset=ivec2(i%3,i/3)-1;
    ivec2 k=cell+offset;
    vec2 randomPair=vec2(grainAt(k,cells),grainAt(k+ivec2(7,13),cells));
    vec2 delta=vec2(offset)+.1+.8*randomPair-p;
    float d=dot(delta,delta);
    if(d<first){
      second=first;
      first=d;
      id=fract(17.86*randomPair.x+13.35*randomPair.y);
    }else second=min(second,d);
  }
  return vec3(sqrt(second)-sqrt(first),sqrt(first),id);
}
vec4 weathering(vec2 uv){
  vec2 warp=vec2(layerNoise(uv,7),layerNoise(uv+.45,8))-.5;
  float silt=layerNoise(uv,153)-.5;
  float dust=layerNoise(uv*2.,211)-.5;
  float rubble=layerNoise(uv,62)-.5;
  vec2 p=uv+warp*.021+.0031*rubble+.0009*silt;
  float belt=layerNoise(p,10);
  float patchiness=layerNoise(p,23);
  float chips=layerNoise(p,81);
  float chips2=layerNoise(p,203);
  vec3 slab=fragments(p,17),pebble=fragments(p+warp*.009,53);
  float exposure=smoothstep(.18,.79,belt+.41*rubble);
  float fissure=bell(slab.x*23.);
  float stones=smoothstep(.055,.2,pebble.x)*(1.-smoothstep(.085,.48,pebble.y));
  float pores=.66*silt+.34*dust;
  float h,seamMask,age;
#if MOON == 10
  // Sheared brine plates. Dark fractures have a translucent raised lip.
  float fault=seam(13.*p.x-21.*p.y+.63*warp.y+.41*patchiness+.026*silt);
  float split=bell(fault*34.)*smoothstep(.3,.67,patchiness);
  float ice=slab.z*smoothstep(.0,.12,slab.x);
  seamMask=sat(fissure*(.14+.86*exposure)+.84*split+.28*bell(pebble.x*21.)*exposure);
  h=.55*ice-.41*seamMask+.23*bell((fault-.08)*23.)+.21*stones+.29*rubble+.13*pores;
  age=.13+.47*belt+.34*ice+.26*pores-.21*seamMask;
#elif MOON == 11
  // Broken rafts of black clinker surrounded by powder and cooling seams.
  float raft=smoothstep(.018,.154,slab.x)*(.38+.62*slab.z);
  float charred=exposure*(.61+.39*slab.z);
  seamMask=sat(fissure*.92+bell(pebble.x*19.)*.37+.22*rubble);
  h=raft*.42+stones*(.31+.51*charred)+.35*chips+.16*chips2-.22*seamMask+.091*dust;
  age=sat(.06+.57*charred+.29*raft+.33*rubble+.28*pores+.15*stones);
#elif MOON == 12
  // Wind combs the sand between partly embedded rounded cobbles.
  float bed=sin(2.*PI*(p.x*26.+p.y*9.+.19*patchiness+warp.x));
  float cobbles=(1.-smoothstep(.03,.39,slab.y))*smoothstep(.04,.13,slab.x);
  seamMask=smoothstep(.18,.53,stones+cobbles)*exposure;
  h=.18*bed+.75*cobbles*exposure+.32*stones+.13*silt+.08*dust;
  age=.59+.115*bed+.41*pores+.21*(patchiness-.5)-.39*seamMask;
#else
  // Soft drifts run across older, harder ribs of exposed blue ice.
  float rib=seam(p.x*23.+p.y*6.+.47*patchiness+1.2*warp.x+warp.y);
  float rib2=seam(p.x*7.-p.y*2.+.77*warp.y+.28*patchiness+.054*chips);
  float wind=bell((rib-.12)*5.);
  seamMask=sat((.89*bell(rib2*25.)+.54*fissure)*exposure+.12*chips2);
  h=.14*wind*exposure+.26*patchiness+.24*stones*exposure-.32*seamMask+.11*pores;
  age=.37+.13*wind*exposure+.39*belt+.23*pores-.32*seamMask;
#endif
  vec2 slope=-vec2(dFdx(h),dFdy(h))*.53;
  return vec4(clamp(.5+slope,0.,1.),seamMask,sat(age));
}
void main(){
  vec2 uv=.5*screen+.5;
  if(layer==1){pixel=weathering(uv);return;}
#if MOON == 13
  uv+=vec2(.38,.175);
#elif MOON == 11
  uv+=vec2(.18,.195);
#endif
  vec2 p=screen*36.;
  vec2 warp=vec2(layerNoise(uv,6),layerNoise(uv+.42,9))-.5;
  vec2 q=uv+.044*warp;
  float rolling=layerNoise(q,5),rubble=layerNoise(q,33);
  float a=layerNoise(q,12),b=layerNoise(q,71),c=layerNoise(q,171);
  float rock=.56*a+.24*rubble+.13*b+.07*c;
  float high=layerNoise(q,223);
  float fine=layerNoise(q*3.,203);
  float grit=.5*rock+.16*b+.1*c+.12*high+.12*fine;
  float ridge=1.-abs(2.*rock-1.);
  float h=0.,deposit=0.;
  float plate=.5+.46*(rock-.5)+.17*(ridge-.8)+.075*(b-.5)+.034*(c-.5)+.016*(fine-.5);
  float region=1.-smoothstep(19.,34.,max(abs(p.x),abs(p.y)));
  float broken=.052*(rubble-.5)+.028*(b-.5)+.012*(c-.5);
  float erosion=.35*(rock-.5)+.33*(rubble-.5)+.21*(b-.5)+.11*(c-.5);
#if MOON == 10
  // Only the broken crust repeats. Long fractures, their raised lips and
  // the rust deposits follow the same spherical faults at every altitude.
  vec3 floe=fragments(uv+.017*warp+.003*erosion,47);
  float boundary=bell(floe.x*12.)*smoothstep(.27,.68,rubble+.15*erosion);
  float slivers=seam(q.x*12.-q.y*6.+.85*warp.y+.10*(rubble-.5));
  h=.18*(rolling-.5)+.11*(a-.5)+broken-.018*boundary
    +.22*max(0.,.92-ridge)*smoothstep(.26,.85,rolling);
  deposit=sat(.41*boundary+.39*erosion+.18*(b-.41));
  plate=.5+.71*(plate-.5)+.033*(smoothstep(.39,.61,rubble)-.5)+.023*(b-.5)
       -.061*bell(slivers*22.)+.018*bell((slivers-.064)*29.);
#elif MOON == 13
  float shear=warp.x*.51+.19*warp.y+.11*(a-.5)+.039*(rubble-.5);
  float scar=seam(uv.x-uv.y*3.+.34*warp.y+.113*a)*22.;
  float depth=.32;
  float width=.43;
  float trench=p.x+.11*p.y+.87+.12*sin(p.y*1.8)+broken;
  float lane=seam(uv.x*5.-uv.y*2.+.62*shear+.12*erosion)*13.;
  lane+=1.32*(1.-smoothstep(.2,3.4,length(p)))+.64*smoothstep(.52,.88,rolling);
  float d=min(lane,mix(8.,abs(trench),region));
  float cut=1.-smoothstep(.146,width,d);
  float shoulder=bell((d-width*.78)*2.55);
  float berm=bell((d-width)*4.1);
  float plates=smoothstep(.39,.61,rubble)-.5;
  h=.32*(rolling-.5)+.16*(a-.5)+broken+.109*berm
    -cut*(depth+.07*plates)+.048*bell((scar-.21)*7.)-.064*bell(scar*9.);
  h+=.42*max(0.,.92-ridge)*smoothstep(.26,.85,rolling);
  deposit=.64*bell(d*.84)+.36*bell(scar*2.6)+.36*cut+.16*(b-.41);
  float splinter=seam(q.x*12.-q.y*6.+.85*warp.y+.1*(rubble-.5));
  float drift=sin(2.*PI*(q.y*8.-q.x*6.+.22*warp.x));
  float flute=seam(uv.x*17.+uv.y*6.+1.22*warp.x+.83*warp.y+1.11*erosion);
  float rib=bell((flute-.22)*5.);
  h+=-.18*rolling+.092*erosion+.062*(rib-.46)*smoothstep(.03,.48,d)*smoothstep(.19,.73,a)
    +.098*shoulder*(.41+plates)+.32*shoulder*erosion+.16*shoulder*(rubble-.47);
  deposit=sat(.63*deposit+.31*bell(flute*9.)*smoothstep(.37,.69,rolling)+.16*erosion);
  plate=.496+.27*(rock-.5)+.015*(c-.5)+.009*drift-.036*bell(splinter*19.)+.013*(rib-.42);
#elif MOON == 11
  // Bake the plain and a mask for small channels. The shield itself is
  // added in body coordinates so the 72 km repeat cannot clone it.
  vec2 v=p-vec2(-3.,8.);
  float d=length(v)+.49*(rock-.48)+broken;
  float caldera=1.-smoothstep(.52,.83,d);
  float az=atan(v.y,v.x);
  float channel=az*10./(2.*PI)+.67*warp.y+.27*rubble+.21*sin(d*1.66)+.35*erosion;
  float flow=seam(channel);
  float branch=seam(channel*2.+.42*sin(d*1.1)+.5*erosion);
  float reach=smoothstep(.35,1.1,d)*(1.-smoothstep(4.1,8.6,d));
  float lava=max(bell(flow*19.),.78*bell(branch*25.)*smoothstep(.31,.62,a))*reach;
  float apron=bell(flow*5.)*reach;
  float pits=1.-smoothstep(.255,.38,rock);
  h=.72*(rolling-.52)+.26*(a-.51)+broken-.11*pits+.17*(1.-ridge);
  deposit=max(max(.85*lava+.22*apron,caldera),pits*.38+.48*max(0.,.64-ridge));
  plate=.5+(plate-.5)*.57+.032*(b-.48)-.04*pits+.021*bell((ridge-.64)*14.);
#else
  // Flood the depressions at zero height. The shore curves around the
  // approach point, with wind-shaped dunes further inland.
  float basin=.82*(rolling-.52)+.44*(rock-.48)+broken;
  float bank=.101*(abs(p.x+.75*sin(1.34*p.y)+.38)-1.54)+.031*p.y+.17*warp.y+.134*(rock-.53);
  h=mix(basin,bank,region*(1.-smoothstep(6.,14.,length(p))));
  float sand=seam(uv.x*36.+uv.y*14.+1.61*warp.x+.53*warp.y+.27*rubble);
  h+=.103*(bell(sand*5.)-.31)*smoothstep(.02,.27,h);
  h+=.09*erosion*bell(h*9.)+.046*(b-.5)*bell(h*13.);
  deposit=1.-smoothstep(-.03,.18,h);
  plate=.49+.25*(rock-.5)+.043*sin(6.28318*(uv.x*8.+uv.y*3.+warp.x));
#endif
  // Isolated blocks on top of the smaller displacement layers. Keep
  // their support continuous at cell boundaries and use the same B
  // channel for cockpit height, landing checks and visible silhouettes.
  vec3 block=fragments(uv+.004*warp+.0011*erosion,21);
  float field=smoothstep(.26,.73,rubble+.36*(rolling-.5));
  float extent=.257+.146*(block.z-.5);
  float chip=block.y+.082*(c-.5)+.037*(high-.5)+.116*(b-.5);
  float cap=1.-smoothstep(.36*extent,extent,chip);
  float stone=cap*smoothstep(.02,.2,block.x)*smoothstep(.42,.74,block.z);
  stone*=.45+.44*c+.21*ridge;
#if MOON == 13
  plate+=.176*stone*field;
#elif MOON == 11
  plate+=.183*stone*(.18+.82*field);
#elif MOON == 12
  plate+=.127*stone*field;
#else
  plate+=.194*stone*field;
#endif
  // A wind-scoured terrace along the landing path. Keep the rough
  // shoulders, with quieter relief down to the scale of individual feet.
  plate=mix(.5,plate,smoothstep(.61,3.2,length(p)));
  float code=floor(sat((h+1.)*.25)*4095.+.5);
  pixel=vec4(floor(code/16.)/255.,mod(code,16.)/15.,sat(plate+.012*(grit-.5)),sat(deposit));
}
