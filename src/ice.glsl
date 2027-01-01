// Each instance covers the angular extent of one piece of ring ice.
// Its surface is intersected in three dimensions, including at the edge of
// the cockpit. Only the nearest few cells require the full relief shader.
precision highp float;
precision highp int;
uniform mat3 frame;
uniform vec2 lens;
uniform vec3 region; // cell size in km, grid half-width, ring density
uniform float altitude,clock;
#ifdef VERTEX
uniform vec3 gridEye;
uniform int firstRow;
flat out vec3 offset,seed;
flat out float radius;

vec3 random3(ivec3 id){
  uvec3 p=uvec3(id)&uvec3(1023u);
  p=p*1664525u+1013904223u;
  p+=p.yzx*p.zxy;
  p^=p>>16u;
  p+=p.zxy*p.yzx;
  return vec3(p>>8u)/16777216.;
}
void main(){
  int span=int(region.y),width=span*2+1;
  int i=gl_InstanceID;
  bool sheet=region.x>1.;
  ivec3 cell=ivec3(i%width-span,firstRow+i/(width*width),i/width%width-span);
  ivec3 id=ivec3(floor(gridEye))+cell;
  if(sheet)id.y=91;
  else if(region.x>.5)id+=ivec3(30); // Independent seed for large aggregates
  vec3 jitter=random3(id);
  seed=random3(id+ivec3(37,87,227));
  offset=(vec3(cell)+.024+.952*jitter-fract(gridEye))*region.x;
  if(sheet)offset.y=(jitter.y-.5)*1.34-altitude;
  float distanceKm=length(offset);
  float z=offset.y+altitude;
  float visibility=1.-smoothstep(.64,1.,distanceKm/(region.x*region.y));
  visibility*=1.-smoothstep(.24,1.35,abs(z));
  if(sheet)visibility*=smoothstep(4.,15.,distanceKm);
  // A few large porous aggregates, many more chips. Keep cells fixed in
  // the ring frame as the camera moves, even when a grid wraps.
  float r=.022+(.192+.088*smoothstep(.1,.7,region.x))*pow(seed.x,4.);
  if(sheet)r=.025+.118*seed.x*seed.x;
  radius=region.x*r*visibility*region.z;
  // At crossing speed a small chip metres from the eye can sweep across
  // the entire window in one frame. Dissolve the near field before that.
  radius*=smoothstep(.045,.127,distanceKm);
  radius*=smoothstep(1.,2.35,distanceKm/max(radius,.000001));
  vec3 pos=offset*frame;
  if(radius<.00042*distanceKm||pos.z<.22*radius||any(greaterThan(abs(pos.xy),pos.z*lens+radius*1.66))){
    gl_Position=vec4(2.,2.,2.,1.);
    return;
  }
  vec2 corner=vec2(gl_VertexID%2,gl_VertexID/2)*2.-1.;
  vec2 extent=radius*(1.+abs(pos.xy)/pos.z)/max(.02,1.-radius/pos.z);
  vec2 point=(pos.xy+corner*extent)/lens;
  gl_Position=vec4(point,pos.z-.003,pos.z);
}
#else
uniform vec3 light,planet;
uniform float exposure;
uniform vec2 resolution;
uniform highp sampler2D randomMap;
flat in vec3 offset,seed;
flat in float radius;
out vec4 pixel;

float iceNoise(vec3 p){
  vec3 u=fract(p),i=floor(p);
  u=u*u*(3.-2.*u);
  vec2 rg=textureLod(randomMap,(i.xy+vec2(37.,17.)*i.z+u.xy+.5)/256.,0.).rg;
  return mix(rg.x,rg.y,u.z);
}
float shape(vec3 p){
  vec3 a=abs(p);
  float crystal=max(max(a.x,a.z),a.y);
  float angled=max(dot(a,vec3(.58)),max(a.x+a.y,a.y+a.z)*.73);
  float edge=mix(length(p),max(crystal,angled),.67);
  vec3 t=p*2.2+seed*73.;
  return edge-.716+(iceNoise(t)-.5)*.27+(iceNoise(t.yzx*2.4)-.5)*.115;
}
float rock(vec3 p){
  vec3 t=p*12.+seed*37.;
  return shape(p)+.024*iceNoise(t)+.006*iceNoise(t.yzx*3.4)+.029;
}
void main(){
  vec2 screen=gl_FragCoord.xy*2./resolution-1.;
  vec3 ray=normalize(frame*vec3(screen*lens,1.));
  float along=dot(offset,ray);
  vec3 tangent=(ray*along-offset)/radius;
  float d2=dot(tangent,tangent);
  if(d2>1.||along<0.)discard;
  float pixels=radius/along*resolution.y*.5/lens.y;
  vec3 normal;
  float tone=.83;
  float entry=sqrt(max(0.,1.-d2));
  if(pixels>4.){
    vec3 axis=normalize(seed-.5+vec3(.003));
    vec3 x=normalize(cross(axis,vec3(.6,-.8,.15)));
    vec3 y=cross(axis,x);
    float a=clock*(.024+.079*seed.y);
    mat3 spin=mat3(x*cos(a)+y*sin(a),y*cos(a)-x*sin(a),axis);
    vec3 stretch=vec3(.85+.49*seed.y,1.03+.39*seed.z,.97);
    vec3 origin=(tangent*spin)*stretch;
    vec3 dir=(ray*spin)*stretch;
    float t=-entry;
    vec3 p;
    bool detailed=pixels>22.;
    float eps=max(.004,.42/pixels);
    for(int j=0;j<11;j++){
      p=origin+dir*t;
      float d=shape(p)+.044;
      if(d<eps)break;
      t+=d*.66;
      if(t>entry)discard;
    }
    if(shape(p)>.027+eps)discard;
    vec2 e=vec2(max(.012,.75/pixels),0.);
    vec3 grad;
    if(detailed){
      grad=vec3(rock(p+e.xyy)-rock(p-e.xyy),rock(p+e.yxy)-rock(p-e.yxy),rock(p+e.yyx)-rock(p-e.yyx));
      float veins=iceNoise(p*18.+seed*49.)*.64+iceNoise(p*68.)*.36;
      tone=.28+.68*veins+.24*iceNoise(p.yzx*126.);
    }else{
      grad=vec3(shape(p+e.xyy)-shape(p-e.xyy),shape(p+e.yxy)-shape(p-e.yxy),shape(p+e.yyx)-shape(p-e.yyx));
    }
    normal=spin*normalize(stretch*grad);
    entry=-t;
  }else{
    if(d2>.49)discard;
    normal=normalize(tangent-ray*sqrt(.49-d2));
  }
  float sunward=dot(normal,light);
  float edge=1.-max(0.,-dot(normal,ray));
  float fill=max(0.,dot(normal,planet));
  vec3 ambient=vec3(.064,.079,.104)+vec3(.23,.147,.063)*fill;
  float clear=smoothstep(-.87,.91,altitude+offset.y);
  float diffuse=pow(max(0.,sunward),.68)*(.38+.54*clear);
  float shine=pow(max(0.,dot(normal,normalize(light-ray))),32.);
  vec3 ice=mix(vec3(.61,.655,.735),vec3(1.,.923,.794),seed.z);
  vec3 c=ice*tone*(ambient+exposure*diffuse);
  c+=exposure*(vec3(.91,.93,1.)*shine*.44+vec3(.42,.468,.55)*edge*edge*max(.0,sunward+.24));
  float haze=smoothstep(4.,36.,along)*.69;
  c=mix(c,vec3(.592,.54,.453)*(.16+.81*exposure*clear),haze);
  c*=1.-.17*dot(screen,screen);
  gl_FragDepth=1.-.00012/max(.00012,along-entry*radius);
  pixel=vec4(c,1.);
}
#endif
