// One box per instance. Groups of ribs, skin, frame members and engine
// segments share a rigid transform until their individual joints part.
precision highp float;
precision highp int;
uniform vec4 event;
uniform int body;
uniform float aspect,clock;
float rand(float x){return fract(sin(x*3.31+.41)*2319.23);}
#ifdef VERTEX
uniform mat3 capsule;
out vec3 world,local;
flat out float kind,seed;
mat2 turn(float a){float c=cos(a),s=sin(a);return mat2(c,s,-s,c);}
vec3 cube(){
  int face=gl_VertexID/6;
  int corner=int[6](0,1,2,2,1,3)[gl_VertexID%6];
  vec3 v=vec3(float(corner/2),float(corner%2),float(face%2))*2.-1.;
  return face<2?v:face<4?v.yzx:v.zxy;
}
// The ruptured service module still carries its starboard engine. The
// other nacelle and wing spar cross the window before capsule separation.
vec3 bus(int part,vec3 v,bool wing){
  float side=wing?-1.:1.;

  vec3 a;
  kind=1.;
  if(part<20){
    float angle=float(part)*.3141593;
    a=v*vec3(.27,.119,1.67);
    a.y+=.926;
    a.xy=turn(angle)*a.xy;
    if(part%5==0)kind=2.;
  }else if(part<40){
    a=v*vec3(.14,.16,.157)+vec3(0.,.741,-1.67);
    a.xy=turn(float(part)*.3141593)*a.xy;
    kind=2.;
  }else if(part==40){
    a=v*vec3(.66,.66,.062)+vec3(0.,0.,-1.46);
    kind=3.;
  }else if(part<53){
    float u=float(part-41);
    a=v*vec3(1.79,.046,.171)+vec3(2.46,0.,.38*(u-5.5));
    a.x+=.17*abs(u-5.5);
    kind=4.;
  }else if(part<58){
    a=v*vec3(1.89,.096,.074)+vec3(2.61,.057,float(part-55)*.972);
    kind=2.;
  }else{
    a=v*vec3(.074,.086,1.64)+vec3(0.,1.08,.08);
    a.xy=turn(float(part-58)*1.0472)*a.xy;
    kind=5.;
  }
  a.x*=side;
  if(!wing)a.x+=1.86;
  return a;
}
vec3 serviceModule(int i,float p,vec3 v){
  bool wing=i<64;
  float age=(p-(wing?.18:.472))*12.6;
  if(age<0.)return vec3(0.,0.,-1.);
  float t=age;
  vec3 q;
  if(i<128)q=bus(i%64,v,wing);
  else if(i<144){
    float a=float(i-128)*.392699;
    q=v*vec3(.31,.097,2.32)+vec3(0.,1.29,.48);
    q.xy=turn(a)*q.xy;
    kind=i%4==0?2.:1.;
  }else if(i<156){
    q=v*vec3(.08,.074,2.5)+vec3(0.,1.46,.45);
    q.xy=turn(float(i-144)*.523599)*q.xy;
    kind=5.;
  }else if(i<167){
    float a=float(i-156)*.5712;
    q=v*vec3(.53,.136,.18)+vec3(0.,1.4,-1.86);
    q.xy=turn(a)*q.xy;
    kind=2.;
  }else{
    q=v*vec3(1.84,.13,.29)+vec3(-2.71,.0,float(i-169)*.79);
    kind=5.;
  }
  float loose=max(0.,t-(wing?1.16:2.46)-seed*4.);
  if(loose>0.){
    q.xz=turn(loose*seed)*q.xz;
    q+=vec3(seed-.5,rand(seed)-.5,rand(seed*27.)-.36)*loose*2.1;
  }
  q.yz=turn(.61+t*(wing?1.83:.47))*q.yz;
  q.xz=turn(wing?-.94-t*1.13:-.82+t*.25)*q.xz;
  q.xy=turn(wing?.72*t-.38:1.02-.37*t)*q.xy;
  // Angular separation grows with differential velocity. Both groups
  // recede in perspective instead of shrinking their geometry.
  return q+(wing?vec3(-11.+7.52*t,2.7-2.71*t,5.3+1.35*t):
                 vec3(6.9-3.22*t,-2.75+1.48*t,4.8+1.39*t+.51*t*t));
}
void main(){
  int i=gl_InstanceID;
  float k=float(i);
  seed=rand(k+.8);
  float a=rand(k+54.25),b=rand(k+88.7),c=rand(k+244.7);
  float p=event.x;
  local=cube();
  vec3 q=local;
  kind=0.;
  if(body==6&&i<172){
    if(i>=64&&p<.472){gl_Position=vec4(0.,0.,-3.,1.);return;}
    q=serviceModule(i,p,q);
  }
  else{
    vec3 origin=vec3(0.);
    vec3 extent=vec3(.025,.018,.012);
    float t=0.;
    if(body==5){
      t=(p-.964-.004*a)*61.;
      float angle=b*6.283185;
      vec2 direction=vec2(cos(angle),sin(angle));
      origin=vec3(direction*(1.64-t*(1.29+.87*seed)),1.43-1.48*t*c);
      extent=vec3(.014+.156*seed*seed,.006+.023*a,.012);
      kind=i%11==0?6.:2.;
    }else if(body==6){
      float start=i%2==0?.18:.472;
      t=(p-start)*12.6-1.31*c;
      float side=i%2==0?-1.:1.;
      origin=vec3(side*(3.69-t*(3.5+5.*a)),1.3-2.6*b+2.4*t*(seed-.51),2.7+t*(seed*6.-1.));
      kind=i%4<2?6.:1.;
      extent=kind==6.?vec3(.069,.005,.004):vec3(.054,.034,.017)*(.47+seed*1.83);
    }else if(body==0){
      t=fract(p*(2.7+2.1*a)+c);
      float angle=b*6.283185;
      origin=vec3(vec2(cos(angle),sin(angle))*(1.53-.87*t),.92+2.*t);
      float radius=(.004+.074*pow(seed,5.))*smoothstep(.01,.17,t)*(1.-smoothstep(.51,.88,t));
      extent=radius*vec3(1.64,.75,.42);
      kind=i%4==0?1.:7.;
      if(c>p*1.42)t=-1.;
    }else if(body==8){
      t=(p-.704)*6.3-.71*c;
      origin=vec3(1.68-.51*a-t*(1.24+2.14*b),.28+.49*(c-.5)+t*(a-.62)*2.6,1.19-t*(.34+seed));
      extent=vec3(.009+.064*seed*seed,.007+.03*a,.003);
      kind=i%9==0?2.:8.;
    }
    if(t<0.||t>5.){gl_Position=vec4(0.,0.,-3.,1.);return;}
    q*=extent;
    q.yz=turn(a*5.+t*4.78)*q.yz;
    q.xz=turn(t*seed*7.+c*7.)*q.xz;
    q.xy=turn(b*6.283185+t*(a-.5)*6.2)*q.xy;
    q+=origin;
  }
  if(body==6)q=capsule*q;
  world=q;
  gl_Position=vec4(q.x/aspect,q.y,q.z-.42,q.z);
}
#else
in vec3 world,local;
flat in float kind,seed;
out vec4 pixel;
void main(){
  vec3 n=normalize(cross(dFdx(world),dFdy(world)));
  vec3 v=normalize(-world);
  if(dot(v,n)<0.)n=-n;
  vec3 light=normalize(vec3(-.65,.49,.39));
  float sun=max(.0,dot(n,light));
  float fresnel=pow(1.-abs(dot(n,v)),2.);
  float specular=pow(max(0.,dot(reflect(-v,n),light)),15.);
  vec3 paint=kind==2.?vec3(.18,.226,.255):vec3(.804,.836,.784);
  if(kind==4.)paint=vec3(.063,.12,.17);
  if(kind==5.)paint=vec3(.64,.257,.061);
  vec3 q=abs(local);
  float edge=max(min(q.x,q.y),min(q.z,max(q.x,q.y)));
  float seam=smoothstep(.923,.994,edge);
  float bars=step(.66,fract(local.z*12.));
  paint*=.66+.42*seed-.35*seam-.14*bars;
  if(kind==4.)paint+=.29*step(.85,fract(local.x*9.));
  vec3 c=paint*(.18+sun*.77)*vec3(1.12,.946,.687)+vec3(1.,.8,.61)*(.19*fresnel+.49*specular);
  if(kind==3.){
    float r=length(local.xy);
    c=vec3(1.,.33,.075)*(.58+.42*sin(clock*13.))*(.23+exp(-16.*abs(r-.65)));
  }
  if(kind==6.)c=vec3(1.25,.608,.23);
  if(body==6){
    c+=vec3(.46,.54,.62)*event.w+paint*vec3(.223,.181,.132);
    c=mix(c,vec3(.378,.268,.157),smoothstep(13.,55.,world.z)*.78);
  }
  if(body==0){
    c=mix(c,vec3(1.,.43,.014),.16+seed*.47);
    if(kind==7.){
      float r=length(local.xy);
      if(r>.94)discard;
      c=vec3(1.41,.38+.78*r,.01+.64*pow(r,4.))+vec3(.74)*specular;
    }
    c=mix(c,vec3(1.),smoothstep(.76,.93,event.x));
  }
  if(body==8){
    if(kind==8.&&local.x+local.y*.72>.49)discard;
    c=mix(c,vec3(.41,.74,1.)*(.36+fresnel+event.w),.72)+vec3(.6*seam);
  }
  if(body==5)c+=vec3(.451,.562,.82)*(seam*.64+.21)*event.z;
  pixel=vec4(c,1.);
}
#endif
