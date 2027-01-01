precision highp float;
precision highp sampler2D;
uniform mat3 frame;
uniform vec2 lens,size;
uniform sampler2D dust,survey;

float longitude(vec3 d){
  return abs(d.y)>.999999?.5:atan(d.x,d.z)/6.2831853+.5;
}
vec2 bandUV(float u,float y){return vec2(u,.5+y/1.36);}

#ifdef VERTEX
#ifdef STARS
layout(location=0) in vec3 direction;
layout(location=1) in vec3 photometric;
out vec2 offset;
flat out vec3 light;
flat out vec2 profile;
void main(){
  vec3 p=direction*frame;
  if(p.z<=0.||any(greaterThan(abs(p.xy),lens*(p.z+.12)))){
    gl_Position=vec4(2.,2.,2.,1.);
    return;
  }
  float transmission=textureLod(dust,bandUV(longitude(direction),direction.y),0.).a;
  float amount=photometric.z*(1.-transmission);
  float level=photometric.x*(1.-amount);
  float t=photometric.y;
  vec3 colour=mix(vec3(.53,.709,1.),vec3(.971,.973,1.),smoothstep(.09,.61,t));
  colour=mix(colour,vec3(1.,.615,.344),smoothstep(.62,.969,t));
  colour*=vec3(1.,1.-.12*amount,1.-.35*amount);
  float bright=smoothstep(.45,1.91,level);
  // Keep unresolved cores wider than half a pixel even when the automatic
  // pixel budget drops. Integrate the same footprint at the screen edges.
  float scale=clamp(size.y/965.,.66,1.88);
  float sigma=sqrt(.254+scale*scale*(.106+.57*bright));
  profile=vec2(.5/(sigma*sigma),bright);
  // At low resolution the same stars share fewer pixels. Reduce the
  // energy of unresolved sources while keeping landmark stars visible.
  float faint=mix(.56,1.,smoothstep(380.,860.,size.y));
  light=colour*level*(1.45+.32*scale)*mix(faint,1.,bright);
  vec2 corner=vec2(gl_VertexID%2,gl_VertexID/2)*2.-1.;
  offset=corner*(3.65*sigma+bright*14.*scale);
  gl_Position=vec4(p.xy/(p.z*lens)+2.*offset/size,0.,1.);
}
#else
out vec2 screen;
void main(){
  screen=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);
  gl_Position=vec4(screen,0.,1.);
}
#endif
#else
out vec4 pixel;
#ifdef STARS
in vec2 offset;
flat in vec3 light;
flat in vec2 profile;
void main(){
  float r2=dot(offset,offset)*profile.x;
  float image=exp(-r2);
  float halo=profile.y*(.108*exp(-r2*.124)+.019*exp(-r2*.017));
  if(profile.y>.55){
    vec2 p=abs(offset)*sqrt(profile.x);
    float streak=exp(-min(p.x,p.y)*3.-max(p.x,p.y)*.31);
    halo+=.068*smoothstep(.55,1.,profile.y)*streak;
  }
  pixel=vec4(light*(image+halo)*.58,0.);
}
#else
in vec2 screen;
void main(){
  vec3 ray=vec3(screen*lens,1.);
  vec3 d=normalize(frame*ray);
  float u=longitude(d);
  // Explicit angular footprints ignore the wrap of atan at +/- PI.
  float footprint=lens.y/(size.y*3.14159265*length(ray));
  float lod=max(0.,log2(footprint*float(textureSize(dust,0).x)));
  vec3 cloud=textureLod(dust,bandUV(u,d.y),lod).rgb;
  vec2 uv=vec2(u,.5-asin(clamp(d.y,-1.,1.))/3.14159265);
  float width=float(textureSize(survey,0).x);
  float mapLod=max(1.65,log2(width*footprint/max(.17,length(d.xz))));
  float detail=textureLod(survey,uv,mapLod).r;
  detail*=1.-smoothstep(.82,.99,abs(d.y));
  vec3 background=vec3(.0045,.008,.016)+cloud+vec3(.65,.76,1.02)*min(.18,detail*.94);
  pixel=vec4(background*.58,1.);
}
#endif
#endif
