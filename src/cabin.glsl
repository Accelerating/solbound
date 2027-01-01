// Cross section of the pressurised viewport, from laminated glass towards
// the pilot. Each strip is a separate extruded layer with its own material.
precision highp float;
precision highp int;
uniform vec4 event;  // progress, overload, impact, lightning
uniform vec3 lamp;   // direction of sunlight in cockpit coordinates
uniform float clock,aspect,directSun;
uniform int body;
uniform sampler2D sceneColor;
float saturate(float x){return clamp(x,0.,1.);}
float hash1(float i){return fract(sin(i*13.41+6.)*4321.03);}
#ifdef VERTEX
uniform vec3 seat;
out vec3 position;
out vec2 st;
flat out int material;
const vec2 section[15]=vec2[](
  vec2(0.,1.08),vec2(.008,1.04),vec2(.012,1.),
  vec2(.02,.99),vec2(.026,.943),vec2(.044,.932),
  vec2(.049,.919),vec2(.052,.885),vec2(.065,.875),
  vec2(.086,.872),vec2(.095,.86),vec2(.101,.847),
  vec2(.162,.839),vec2(.179,.811),vec2(2.41,.761));
void main(){
  int side=gl_VertexID%2;
  int band=gl_InstanceID;
  vec2 profile=section[band+side];
  float s=float(gl_VertexID/2)/96.;
  // Project a chamfered bulkhead with a raised instrument sill.
  vec2 v=s<1.?vec2(1.,2.*s-1.):s<2.?vec2(3.-2.*s,1.):
         s<3.?vec2(-1.,5.-2.*s):vec2(2.*s-7.,-1.);
  float p=event.x,load=event.y;
  float l=abs(v.x)+abs(v.y)*.61;
  float bevel=max(0.,l-1.373);
  vec2 rim=v-sign(v)*bevel*vec2(.53,.77);
  float ledge=smoothstep(.56,.98,-v.y);
  float sill=ledge*(.029+.05*smoothstep(.22,.78,abs(v.x))+.049*(1.-smoothstep(.15,.27,abs(v.x))));
  rim*=vec2(.973,.978-sill)-.028*load;
  float z=profile.y;
  vec2 xy=rim*(1.+profile.x*vec2(1.51/aspect,1.));
  // Seat recoil is strongest on the near lip of the glass.
  xy+=(1.74-z)*seat.xy-xy*seat.z*.68;
  xy+=(1.24-z)*vec2(sin(clock*13.3),cos(clock*18.9))*(.005*load+.065*event.z);
  if(body==5){
    float strain=smoothstep(.28,.93,p);
    float slam=smoothstep(.966,.981,p);
    // A compressed spar yields first at the joints, then folds inwards.
    float folds=max(0.,1.-abs(v.x+.29-.39*v.y)*2.35)
                +.76*max(0.,1.-abs(v.y+.32*v.x)*3.14);
    xy-=rim*vec2(.133,.169)*strain*(.39+1.05*folds);
    xy-=rim*slam*(1.07+.28*folds+.08*abs(fract(s*8.)-.5));
    z-=.064*strain*folds+.22*slam;
  }
  if(body==0){
    float soft=smoothstep(.32,.92,p);
    float melt=.47+.17*sin(31.*s+clock*1.4)+.35*cos(14.*s+clock*.44);
    xy.y-=soft*max(0.,rim.y)*(.18+.38*melt);
    xy+=soft*vec2(.05*sin(s*25.+clock*1.7),.021*cos(s*64.+clock));
    z+=soft*.046*cos(s*31.);
  }
  if(body==6){
    float shear=smoothstep(.127,.274,p);
    float split=smoothstep(.47,.59,p);
    xy.x+=shear*.088*max(0.,-v.x)*(.63+v.y)+.024*split*v.y;
    z+=.087*shear*v.y*max(-v.x,0.);
  }
  if(body==7){
    float dent=.16*smoothstep(.49,.56,p)+.39*smoothstep(.793,.822,p)+.38*smoothstep(.891,.922,p);
    float kink=max(0.,1.-abs(v.x-.43*v.y)*1.32);
    xy.y-=sign(v.y)*dent*abs(v.y)*(.45+.56*kink);
    xy.x-=rim.x*.24*dent*(1.-abs(v.y));
    xy-=rim*smoothstep(.969,.994,p)*1.04;
    z-=kink*dent*.14;
  }
  if(body==8){
    float breach=smoothstep(.702,.787,p)*smoothstep(.41,1.,v.x);
    xy+=vec2(breach*.32,breach*.072*sin(v.y*18.));
    z-=.28*breach;
  }
  st=vec2(s*8.,float(side));
  material=band;
  position=vec3(xy*vec2(aspect,1.)*z,z);
  gl_Position=vec4(xy*z,z-.42,z);
}
#else
in vec3 position;
in vec2 st;
flat in int material;
out vec4 pixel;
float band(float d,float w){return 1.-smoothstep(w,w+.013,abs(d));}
void main(){
  float p=event.x,load=event.y;
  vec3 n=normalize(cross(dFdx(position),dFdy(position)));
  vec3 eye=normalize(-position);
  if(dot(n,eye)<0.)n=-n;
  vec3 reflected=reflect(-eye,n);
  vec2 xy=position.xy/position.z/vec2(aspect,1.);
  float glint=pow(saturate(dot(reflected,normalize(vec3(-.34,.68,-.67)))),24.);
  float sun=pow(saturate(dot(reflected,lamp)),48.)*directSun;
  float grain=hash1(floor(st.x*606.)+9.*floor(st.y*62.));
  float u=fract(st.x);
  float seam=1.-smoothstep(.003,.009,min(u,1.-u));
  float lip=material==0||material==3||material==6||material==10?1.:.0;
  float rubber=material==1||material==5||material==7||material==13?1.:0.;
  vec3 steel=mix(vec3(.154,.189,.216),vec3(.345,.389,.411),lip);
  steel*=.7+.23*hash1(floor(st.x))+.14*grain;
  float diffuse=.39+.35*max(dot(n,lamp),0.)*directSun+.31*abs(n.y);
  float fresnel=pow(1.-abs(dot(n,eye)),3.);
  vec3 c=steel*diffuse+vec3(.72,.84,1.)*(.18*glint+sun+.16*fresnel+.056*lip);
  c*=1.-.72*rubber;
  c*=1.-.67*seam;
  // Broad reflected colour from the outside scene, sharper on polished
  // edges. Let the existing emergency illumination take over under load.
  vec2 uv=xy*.37+.5+reflected.xy*.15;
  vec3 env=textureLod(sceneColor,uv,0.).rgb;
  vec3 bounce=.5*env+.25*(textureLod(sceneColor,uv+.038,0.).rgb+textureLod(sceneColor,uv-.038,0.).rgb);
  vec3 emergency=c*(.21+.95*env)+env*(.054+.15*lip+.12*fresnel);
  c*=.63+.77*bounce;
  c+=bounce*(.08+.23*lip+.18*fresnel)*(1.-.86*rubber)*(1.-.6*seam);
  c=mix(c,emergency,load);
  // Recessed Torx heads, ribbed seals, warning paint and power indicators.
  float light=0.;
  if(material==4||material==11){
    vec2 bolt=vec2((abs(u-.5)-.411)*10.,st.y-.5);
    if(material==11)bolt.x*=.46;
    float d=length(bolt);
    if(d<.39){
      float a=atan(bolt.y,bolt.x);
      c*=.18;
      c+=vec3(.29,.34,.40)*band(d-.28,.037)*(.55+.44*sin(a));
      c+=vec3(.094)*smoothstep(.11,.13,d+.017*sin(6.*a))*(1.-smoothstep(.19,.24,d));
    }
    if(material==11){
      float slot=band(u-.5,.212)*band(st.y-.5,.25);
      c*=1.-slot*.85;
      float bars=step(.31,fract(u*21.));
      light=slot*bars*band(st.y-.5,.113)*step(u,.63);
    }
  }
  if(material==7)c*=.66+.34*step(.55,fract(st.x*47.));
  if(material==8){
    float stripe=step(.52,fract(12.*st.x+.64*st.y));
    if(mod(floor(st.x),4.)==1.)c=mix(c,vec3(.67,.424,.142),stripe*band(u-.5,.261)*.71);
    else light=band(u-.5,.118)*band(st.y-.5,.11);
  }
  float ambient=dot(bounce,vec3(.22,.7,.08));
  c*=mix(.32,1.,sqrt(max(directSun,ambient*(1.-load))))+.28*load*(1.-directSun);
  c+=vec3(.64,.82,1.)*(body==7?.09:1.)*event.w*(.19+lip*.47)*(1.-.8*rubber);
  c+=vec3(1.,.39,.16)*event.z*(.12+.23*lip);
  float power=1.-smoothstep(.57,.92,p+.22*hash1(floor(st.x)));
  if(body==7)power*=1.-smoothstep(.29,.58,p);
  c+=mix(vec3(.41,.829,.932),vec3(1.,.21,.041),load)*power*light;
  if(body==0&&load>0.){
    float heat=load*(.29+.118*sin(st.x*2.3+clock*.72)+.064*grain)+p*.88;
    c+=vec3(1.43,.25,.024)*smoothstep(.27,.85,heat);
    c+=vec3(.91,.86,.62)*smoothstep(.64,1.134,heat);
    c=mix(c,vec3(1.),smoothstep(.842,.995,p));
  }
  if(body==7){
    c=mix(c,c*.55+vec3(.023,.051,.064)*grain,smoothstep(.12,.64,p));
    c*=1.-smoothstep(.974,1.,p);
  }
  if(body==5)c*=1.-smoothstep(.978,.987,p);
  pixel=vec4(c,1);
}
#endif
