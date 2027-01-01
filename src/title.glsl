#version 300 es
precision highp float;
in vec2 screen;
out vec4 pixel;
uniform vec2 size;
uniform vec3 planet;

float hash(vec2 p){
  vec3 q=fract(p.xyx*vec3(.1031,.103,.0973));
  q+=dot(q,q.yzx+33.33);
  return fract((q.x+q.y)*q.z);
}
float noise(vec2 p){
  vec2 i=floor(p),f=fract(p);
  f=f*f*(3.-2.*f);
  return mix(mix(hash(i),hash(i+vec2(1,0)),f.x),mix(hash(i+vec2(0,1)),hash(i+1.),f.x),f.y);
}
float dust(vec2 p){
  float sum=0.,a=.52;
  for(int i=0;i<6;i++){
    sum+=noise(p)*a;
    p=mat2(1.6,1.3,-1.3,1.6)*p+5.7;
    a*=.51;
  }
  return sum;
}
vec3 stars(vec2 p,float spacing,float chance){
  vec2 ij=floor(p/spacing);
  float t=hash(ij);
  if(t>chance)return vec3(0);
  vec2 v=fract(p/spacing)-.15-.7*vec2(hash(ij+8.3),hash(ij-3.6));
  float d=length(v)*spacing;
  float l=pow(t/chance,9.);
  return mix(vec3(.62,.8,1.),vec3(1.,.88,.7),hash(ij+9.))*
    (.38+l*1.6)*(exp(-d*d/(.32+l*.76))+l*.23*exp(-d*.57));
}
vec3 cosmos(vec2 p){
  vec2 q=p*vec2(.55,1.);
  float filaments=dust(q*4.+dust(q*1.9)*2.);
  float band=exp(-abs(q.y+.45*q.x-.6+.9*filaments)*2.9);
  vec3 c=vec3(.007,.014,.029)+vec3(.13,.18,.26)*pow(filaments,3.)*(.27+band*3.);
  c+=vec3(.11,.074,.033)*pow(dust(q*3.7+51.),3.)*band;
  return c+stars(gl_FragCoord.xy,8.,.29)*.72+stars(gl_FragCoord.xy+47.,26.,.19);
}
// Positions in the plane of the rings. A radial density profile resolves the
// separate rings, the Cassini Division, braided strands and the dusty inner edge.
float rings(float r,float footprint){
  if(r<1.12||r>2.39)return 0.;
  float f=noise(vec2(r*108.,31.));
  // Filter finer strands once they approach a single screen pixel.
  float detail=1.-smoothstep(.001,.006,footprint);
  float v=mix(.5,noise(vec2(r*425.,28.)),detail);
  float tau=r<1.24?.055:r<1.51?.26:r<1.63?.61:r<1.72?.82:r<1.92?.98:
    r<1.96?.13:r<2.015?.055:r<2.20?.77:r<2.215?.05:r<2.27?.52:r<2.34?.035:r<2.35?.25:0.;
  return tau*(.41+.41*f+.35*v+.2*detail*sin(r*1722.)+.18*noise(vec2(r*17.,4.)));
}
vec3 moon(vec3 color,vec2 p,vec3 sun,float r){
  float d=length(p);
  if(d>1.)return color;
  vec3 n=vec3(p,sqrt(1.-d*d));
  float land=dust(n.xy*3.+n.z*1.2);
  float diffuse=max(0.,dot(n,sun)+.08*(land-.56));
  vec3 m=vec3(.026,.032,.045)+vec3(1.,.885,.78)*sqrt(diffuse)*(.41+land*.68);
  return mix(color,m,smoothstep(0.,1.3,r*(1.-d)));
}
void main(){
  vec2 uv=screen*.5+.5;
  vec2 p=(uv-planet.xy)*size/planet.z;
  vec2 q=mat2(.943,-.333,.333,.943)*p;
  vec3 light=normalize(vec3(-.52,.64,-.58));
  vec3 axis=vec3(0,.951,.309);
  float d=length(p);
  float z=sqrt(max(0.,1.-d*d));
  float px=1./planet.z;
  float glow=pow(max(0.,dot(normalize(q),normalize(light.xy))),3.);
  vec3 c=cosmos(q);
  float outDist=max(0.,d-1.);
  c+=vec3(1.,.66,.34)*glow*(.15*exp(-outDist*4.)+.26*exp(-outDist*30.)+.44*exp(-outDist*175.));
  if(d<1.){
    vec3 n=vec3(q,z);
    float lat=dot(n,axis);
    vec2 at=vec2(atan(n.x,n.z),lat);
    float t=lat+.012*dust(at*vec2(3.,13.))+.0015*noise(at*95.);
    float gas=.44*noise(vec2(t*9.,7.))+.35*noise(vec2(t*31.,19.))+
      .17*noise(vec2(t*123.,3.))+.055*noise(vec2(t*520.,2.));
    gas+=.11*dust(at*vec2(35.,105.));
    vec3 albedo=mix(vec3(.39,.27,.2),vec3(1.19,1.035,.75),smoothstep(.12,.92,gas));
    albedo=mix(albedo,vec3(.4,.45,.47),.5*smoothstep(.68,.98,abs(t)));
    float mu=dot(n,light);
    float h=-lat/dot(axis,light);
    float shadow=h>0.?max(0.,rings(length(n+light*h),px)):0.;
    float soft=.5*(mu+sqrt(mu*mu+.002));
    vec3 night=vec3(.011,.018,.032)*(.38+gas*gas+.74*(1.-z));
    vec3 surface=night+albedo*pow(soft,.52)*smoothstep(-.19,.07,mu)*(1.-.9*shadow);
    surface+=vec3(1.,.82,.6)*glow*(.66*exp(-z*5.)+.09*exp(-z*1.5));
    surface+=vec3(.12,.19,.29)*pow(1.-z,5.)*(.2+.8*glow);
    c=mix(c,surface,smoothstep(0.,px,1.-d));
  }
  float rz=-q.y*axis.y/axis.z;
  vec3 point=vec3(q,rz);
  float r=length(point);
  if((d>1.||rz>z)&&r<2.39&&r>1.12){
    float proj=dot(point,light);
    float shadow=proj<0.?1.-smoothstep(.95,1.06,length(point-proj*light)):0.;
    float opacity=0.;
    float width=px*length(vec2(point.x,point.y/(axis.z*axis.z)))/r;
    for(int i=0;i<5;i++)opacity+=max(0.,rings(r+float(i-2)*width*.2,width))*.2;
    vec3 tint=mix(vec3(.6,.61,.62),vec3(1.,.85,.68),.44+.45*noise(vec2(r*23.,1.)));
    vec3 lit=mix(tint*(.85+.35*opacity),vec3(.065,.078,.105),shadow);
    c=mix(c,lit,clamp(opacity,0.,1.));
  }
  c=moon(c,(p-vec2(-1.31,-.96))/.085,light,.085*planet.z);
  c=moon(c,(p-vec2(.72,1.16))/.032,light,.032*planet.z);
  c+=(hash(gl_FragCoord.xy+3.)-.5)*(.012+.032*c);
  pixel=vec4(c,1.);
}
