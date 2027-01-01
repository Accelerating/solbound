// Periodic fields for eroded mesas (RG), wind-shaped dunes (B) and
// exposed strata (A). Bake once on arrival. No per-step noise synthesis.
precision highp int;
float lattice(ivec2 cell){
  // Integer hash avoids floating-point contraction changing the last
  // bit across a fract() boundary in neighbouring shader expressions.
  uvec2 p=uvec2(cell);
  uint h=p.x*1597334677u+p.y*3812015801u+2798796415u;
  h=(h^(h>>16u))*2246822519u;
  h=(h^(h>>13u))*3266489917u;
  return float(h>>8u)/16777216.;
}
float sediment(vec2 uv,float k){
  vec2 p=uv*k,f=fract(p);
  // Both cells sharing a corner must hash the exact same coordinates.
  int period=int(k);
  ivec2 a=(ivec2(floor(p))+period)%period,b=(a+1)%period;
  f=f*f*(3.-2.*f);
  return mix(mix(lattice(a),lattice(ivec2(b.x,a.y)),f.x),
             mix(lattice(ivec2(a.x,b.y)),lattice(b),f.x),f.y);
}
void main(){
  vec2 p=.5+.5*screen;
  vec2 warp=vec2(sediment(p,7.),sediment(p+.47,9.))-.5;
  vec2 grit=vec2(sediment(p,68.),sediment(p+.3,53.))-.5;
  vec2 q=p+warp*.061+grit*.006;
  float rock=0.,ridge=0.,w=.48;
  for(int i=0;i<8;i++){
    float n=sediment(q,6.*exp2(float(i)));
    rock+=w*n;
    ridge+=w*(1.-abs(n*2.-1.));
    w*=.53;
  }
  float bench=rock+.11*(ridge-.5);
  float bluff=smoothstep(.48,.586,bench)+.36*smoothstep(.602,.67,bench);
  float band=sin(bench*104.+grit.x*.6);
  float h=7.4*(rock-.5)+4.8*(ridge-.5)+11.9*(bluff-.53)+.135*band;
  float code=floor(sat((26.+h)/44.)*4095.+.5);
  // Windward slopes rise gradually. Leeward slip faces break at the crest.
  float flow=sediment(p+warp*.03,6.)+.24*sediment(q,17.);
  float wave=4.*p.x+10.*p.y+1.96*flow+.05*grit.x;
  float phase=fract(wave);
  float dune=min(phase/.74,(1.-phase)/.26);
  dune*=1.-smoothstep(.365,.546,bench);
  float colour=.345+.15*bluff+.056*band+.22*(ridge-.5)+.14*grit.y;
  pixel=vec4(floor(code/16.)/255.,mod(code,16.)/15.,dune,colour);
}
