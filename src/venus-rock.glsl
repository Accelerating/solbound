// Seamless relief, evaluated once on the GPU. All lattice counts are integral.
float field(vec2 p,vec2 cells){
  vec2 f=fract(p*cells),i=floor(p*cells);
  f=f*f*(3.-2.*f);
  vec2 a=mod(i,cells),b=mod(i+1.,cells);
  return mix(mix(hash(a),hash(vec2(b.x,a.y)),f.x),
             mix(hash(vec2(a.x,b.y)),hash(b),f.x),f.y);
}
float grain(vec2 p,float cells){return field(p,vec2(cells));}

// Fracture a cooled flow into plates. The two closest sites give the
// distance to a joint, the nearest site also sets ledge tilt and weathering.
vec3 plates(vec2 uv,vec2 count,float seed){
  vec2 p=uv*count;
  vec2 cell=floor(p),f=fract(p),delta=vec2(0.);
  float first=8.,second=8.,id=0.;
  for(int j=-1;j<=1;j++)for(int i=-1;i<=1;i++){
    vec2 o=vec2(i,j),label=mod(cell+o,count)+seed;
    vec2 site=.09+.82*vec2(hash(label),hash(label+11.17));
    vec2 v=f-o-site;
    float d=dot(v,v);
    if(d<first){
      second=first;first=d;delta=v;id=hash(label+5.35);
    }else second=min(second,d);
  }
  float gap=sqrt(second)-sqrt(first);
  float angle=id*173.;
  float tilt=dot(delta,vec2(cos(angle),sin(angle)));
  float top=.28+.5*id+.31*tilt;
  return vec3(gap,top,id);
}
void main(){
  vec2 uv=screen*.5+.5;
  // Deformed highlands alternate with smoother lava plains.
  vec2 bend=vec2(grain(uv,5.),grain(uv+.38,7.))-.5;
  vec2 p=uv+.058*bend+.006*vec2(grain(uv,27.),grain(uv+.75,34.));
  float base=grain(p,5.);
  float folds=0.,a=.33;
  for(int i=0;i<6;i++){
    float n=field(p,vec2(11.,23.)*exp2(float(i)));
    float ridge=1.-abs(2.*n-1.);
    folds+=ridge*ridge*a;
    a*=.46;
    p=vec2(p.y,-p.x)+.24;
  }
  float lava=field(uv+.026*bend,vec2(33.,10.));
  float h=.11+.32*base+(.13+.71*smoothstep(.23,.77,base))*folds+.075*lava;
  h+=.0023*sin(h*167.+2.*lava);
  float code=floor(sat(h)*4095.+.5);

  // Slightly curved fracture boundaries, partially buried in granular fines.
  float chips=grain(uv,153.),fines=grain(uv,497.);
  vec2 fracture=uv+.013*bend+.0024*vec2(grain(uv,46.),grain(uv+.24,72.))+.0011*vec2(chips,fines);
  vec3 slab=plates(fracture,vec2(10.,18.),7.);
  vec3 rubble=plates(fracture+.27,vec2(36.,48.),26.);
  float joint=smoothstep(.007,.065+.087*chips,slab.x);
  float fill=smoothstep(.29,.68,.59*lava+.41*grain(uv+.3,5.)+.24*(chips-.5));
  float crown=smoothstep(.053,.265,rubble.x)*smoothstep(.55,.98,rubble.z);
  float split=smoothstep(.005,.084,rubble.x);
  float crust=slab.y*joint*(.93+.07*split);
  float stone=crown*(.09+.58*fill);
  float relief=.065+mix(.19,crust*.73,.98-.92*fill)+stone*(1.-.36*joint)+.047*chips+.019*fines;
  float tint=.48+.31*(joint-.82)*(1.-.85*fill)+.12*(slab.z-.5)+.19*(chips-.5)+.23*(fines-.5);
  tint+=.14*stone-.076*(1.-split)+.035*sin(crust*86.+chips*1.7);
  pixel=vec4(floor(code/16.)/255.,mod(code,16.)/15.,sat(relief),sat(tint));
}
