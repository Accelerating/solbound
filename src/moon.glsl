// The lunar prime meridian stays pointed at Earth. Both layers run west
// to east and north to south. Pack them vertically to stay at 16 samplers.
uniform mat3 moonAxes;
const float moonRadius=1737.;
float moonHeight(vec2 uv,float lod){
  // LOLA unsigned half metres, offset by 10 km and scaled to 0..42000.
  return hasElevation(map9)?atlasSample(map9,uv,lod,1.)*21.-10.:0.;
}
vec3 moonRock(vec2 uv,float lod){
  float a=hasElevation(map9)?atlasSample(map9,uv,lod,0.):textureLod(map9,uv,lod).r;
  // Iron-rich plains are darker and cooler than the highlands. Fresh
  // material along rims and rays has the highest reflectance.
  float value=clamp(.514+(a-.56)*1.04,.212,.82);
  return value*mix(vec3(.952,.98,1.035),vec3(1.019,1.005,.989),smoothstep(.27,.61,a));
}

// The dark, flooded basins have less secondary relief than the highlands.
float lunarRoughness(float albedo){
  return mix(.38,.93,smoothstep(.27,.58,albedo));
}

// Keep the fine mantle matte. Above the dust, individual blocks expose
// angular faces with higher contrast and a cooler mineral tint.
void lunarDust(inout vec3 soil,inout vec2 slope,vec3 rock,vec3 grit,vec3 fines,float close){
  float block=smoothstep(.18,.33,relief(vec4(rock,1.)));
  float dust=(fines.b-.45)*.94+(grit.b-.45)*.55;
  float mineral=(rock.b-.45)*mix(.51,1.14,block);
  vec3 tint=mix(vec3(.985,.989,1.),vec3(.76,.79,.835),block);
  soil*=mix(vec3(1.),tint*clamp(.98+mineral+dust,.49,1.36),close);
  slope+=vec2(fines.b-.45,grit.b-.45)*(.43*close);
}

// A broad backscatter lobe with a narrow opposition surge in the regolith.
// Earthshine gets its own direction and phase. The far side stays dark.
vec3 moonLight(vec3 soil,vec3 n,vec3 rd,vec3 light,vec3 radial,float visibility,float earthVisibility,float ao){
  float nl=sat(dot(n,light)),nv=sat(-dot(rd,n));
  float back=sat(dot(-rd,light));
  float diffuse=mix(nl,2.*nl/(nl+nv+.065),.69);
  float direct=pow(diffuse,.61)*(.81+.22*back+.155*pow(back,42.));
  float day=smoothstep(-.064,.044,dot(radial,light))*parentLight(9,(center[9]+radial)*moonRadius);
  vec3 earth=moonAxes[2];
  float earthUp=dot(radial,earth);
  float phase=diffusePhase(earth,light);
  float bounce=mix(.36,.14,day)*phase*sqrt(sat(dot(n,earth)))*smoothstep(-.10,.14,earthUp);
  vec3 indirect=vec3(.56,.772,1.18)*bounce*earthVisibility;
  float wall=1.-sat(dot(n,radial));
  indirect+=vec3(.85,.9,1.)*(.010+.038*day)+vec3(.122,.105,.089)*wall*day;
  // Fine grains hide their shadows when the Sun is behind the observer.
  float dust=smoothstep(.19,.67,soil.g);
  direct*=.96+.18*dust*pow(back,112.);
  return soil*(indirect*ao*ao+vec3(1.049,1.021,.991)*direct*visibility*day*(.78+.22*ao));
}
