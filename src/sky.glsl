#version 300 es
precision highp float;
precision highp sampler2D;
in vec2 screen;
out vec4 pixel;
uniform sampler2D map0,map1,map2,map3,map4,map5,map6,map7,map8,map9,map10,randMap,terrainMap;
const int worldCount=14;
uniform float radius[worldCount];
uniform vec3 center[worldCount],sun,groundX;
uniform vec4 photometry; // exposure gain, star visibility, clear solar fraction, scene weight
uniform vec4 crescent;   // glare direction and signed angular clearance at the limb
uniform vec2 size;
uniform float subpixel;
uniform float fov,time,alt,fall,flash,heat,warp;
uniform mat3 view;
uniform int nearID,detail;
const float PI=3.14159265;
uniform mat3 saturnAxes,solarAxes,mercuryAxes,venusAxes,satelliteFrames[4];
// Longitude and latitude (radians) on the cylindrical Jupiter map.
// Both the generated map and the orbital flow use this same ellipse.
const vec2 spotCenter=vec2(-.1338*2.*PI,-.354);
vec2 spotPosition(vec3 q){
  return q.xy*vec2(8.6,13.4);
}
float sat(float a){return clamp(a,0.,1.);}
// Apparent radii at the shaded point. A moon's daylight footprint
// softens into a partial eclipse as its umbra falls short of the deck.
float occlusion(vec3 point,vec3 light,int caster){
  vec3 toBody=center[caster]*radius[caster]-point;
  float along=dot(light,toBody);
  if(along<=0.)return 0.;
  float spread=max(1.,along*696340./length(sun-point));
  float d=length(toBody-light*along);
  float r=radius[caster];
  float sizeRatio=min(1.,r/spread);
  return sizeRatio*sizeRatio*(1.-smoothstep(abs(r-spread),r+spread,d));
}
float parentLight(int id,vec3 point){
  vec3 light=normalize(sun-point);
  if(id==9)return 1.-occlusion(point,light,3);
  return 1.-occlusion(point,light,id<12?5:6);
}

float relief(vec4 sampleValue){
  // RG encodes the upper eight and lower four bits, respectively.
  return dot(sampleValue.rg,vec2(4080.,15.))/4095.;
}
bool hasElevation(sampler2D atlas){
  ivec2 dim=textureSize(atlas,0);
  return dim.x==dim.y; // The shared 2:1 preview contains only albedo.
}
float atlasSample(sampler2D atlas,vec2 uv,float lod,float layer){
  // Keep bilinear taps in the same half even at a pole and between mips.
  float edge=min(.5,exp2(ceil(lod))/float(textureSize(atlas,0).x));
  return textureLod(atlas,vec2(uv.x,.5*(clamp(uv.y,edge,1.-edge)+layer)),lod).r;
}
float noise(vec3 p){
  vec3 i=floor(p),u=fract(p);
  u=u*u*(3.-2.*u);
  vec2 uv=i.xy+vec2(37,17)*i.z+u.xy;
  vec2 n=textureLod(randMap,(uv+.5)/256.,0.).rg;
  return mix(n.x,n.y,u.z);
}
float fbm(vec3 p){
  float n=0.,a=.52;
  for(int i=0;i<5;i++){
    n+=a*noise(p);
    p=p.yzx*2.08+17.2;
    a*=.49;
  }
  return n;
}
mat2 rot(float a){
  return mat2(cos(a),sin(a),-sin(a),cos(a));
}
vec2 sphereUV(vec3 n){
  return vec2(atan(n.x,n.z)/6.2831853+.5,.5-asin(clamp(n.y,-1.,1.))/PI);
}
float hash(vec2 p){
  vec3 q=fract(p.xyx*vec3(.1031,.1030,.0973));
  q+=dot(q,q.yzx+33.33);
  return fract((q.x+q.y)*q.z);
}
vec3 glare(vec3 rd,vec3 s,float radius){
  float dist=length(rd-s),a=dist/max(radius,.002);
  float line=abs(dot(rd-s,view[1]));
  return vec3(1.,.73,.43)*(.61*exp(-a*2.4)+.13*exp(-a*.86)+.1*exp(-a*.47))
    +vec3(1.,.88,.71)*exp(-line*240.)*.25*exp(-dist*4.);
}

// Apply once, either in the 8-bit scene fallback or after HDR reconstruction.
// Preserve the existing display-authored midtones and the black sky. Blend
// hue-preserving and channel-wise shoulders so hot cores approach white.
uniform bool hdrScene;
vec3 film(vec3 c){
  c=max(c,vec3(0.));
  float peak=max(c.r,max(c.g,c.b));
  float contrast=1.+.10*smoothstep(.034,.25,peak)*(2.*smoothstep(.21,.71,peak)-1.);
  c*=contrast;
  vec3 over=max(c-.72,vec3(0.));
  vec3 mapped=min(c,vec3(.72))+over/(1.+over/.28);
  float white=max(mapped.r,max(mapped.g,mapped.b));
  vec3 scaled=c*(white/max(.00001,peak*contrast));
  return mix(mapped,scaled,.34*(1.-smoothstep(1.,2.8,peak)));
}

// GGX dielectric lobe with Schlick Fresnel and correlated Smith visibility.
// The roughness floor represents the unresolved facets in a terrain pixel.
// Convert the reflected contribution into the shaders' light-value space.
float mineralGlint(vec3 n,vec3 rd,vec3 light,float roughness){
  float nl=sat(dot(n,light)),nv=sat(dot(n,-rd));
  vec3 h=light-rd;
  h*=inversesqrt(max(.00001,dot(h,h)));
  float nh=sat(dot(n,h)),lh=sat(dot(light,h));
  float a=max(.055,roughness*roughness),a2=a*a;
  float k=1.-nh*nh*(1.-a2);
  float distribution=a2/(PI*k*k);
  float v=nl*sqrt(a2+(1.-a2)*nv*nv)+nv*sqrt(a2+(1.-a2)*nl*nl);
  float fresnel=.034+.966*pow(1.-lh,5.);
  return sqrt(nl*distribution*fresnel*.5/max(.025,v));
}

// A diffuse sphere reflects less than its illuminated area at quadrature.
float diffusePhase(vec3 toParent,vec3 light){
  float c=clamp(-dot(toParent,light),-1.,1.);
  return (sqrt(max(0.,1.-c*c))+(PI-acos(c))*c)/PI;
}
