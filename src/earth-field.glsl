// One repeatable relief field and a two-channel slope field for wind waves.
// All frequencies repeat on integer boundaries, including displaced samples.
float landNoise(vec2 uv,float count){
  vec2 p=uv*count,f=fract(p);
  f=f*f*(3.-2.*f);
  vec2 i=mod(floor(p),count),j=mod(i+1.,count);
  return mix(mix(hash(i),hash(vec2(j.x,i.y)),f.x),
             mix(hash(vec2(i.x,j.y)),hash(j),f.x),f.y);
}
void main(){
  vec2 uv=screen*.5+.5;
  vec2 bend=vec2(landNoise(uv,6.),landNoise(uv+.17,7.))-.5;
  vec2 v=uv+.072*bend+.009*vec2(landNoise(uv,32.),landNoise(uv+.27,37.));
  float ridge=0.,amplitude=.44,weight=1.;
  for(int i=0;i<8;i++){
    float f=landNoise(v,5.*exp2(float(i)));
    float crest=1.-abs(f*2.-1.);
    ridge+=crest*crest*amplitude*weight;
    weight=.28+.72*mix(weight,crest,.76);
    amplitude*=.544;
    v=vec2(-v.y,v.x)+.137;
  }
  float hills=landNoise(uv+.03*bend,4.);
  float h=.038+.26*hills+ridge*(.27+.79*hills);
  float code=floor(4095.*sat(h)+.5);
  // An irregular spectrum of choppy wave slopes, steeper at their crests.
  vec2 slope=vec2(0);
  for(int i=0;i<23;i++){
    float j=float(i);
    float theta=hash(vec2(j,16.)) * 3.14;
    vec2 d=vec2(cos(theta),sin(theta));
    vec2 k=floor(d*(6.+j*1.75)+.5);
    float phase=(dot(k,uv)+hash(vec2(j,3.3)))*2.*PI;
    slope+=d*(sin(phase)+.39*sin(2.*phase)+.14*sin(3.*phase));
  }
  pixel=vec4(floor(code/16.)/255.,mod(code,16.)/15.,.5+.077*slope);
}
