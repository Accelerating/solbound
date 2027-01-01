// Mercury, in body-fixed coordinates. Both MDIS products run from -180 to 180 E.
// Heights are km, positive outwards. Stay in linear height space through mipmaps.
uniform sampler2D mercuryDEM;
const float mercuryRadius=2440.;
float mercHeight(vec2 uv,float lod){
  return textureLod(mercuryDEM,uv,lod).r*10.2-5.44;
}
vec3 mercRock(vec2 uv,float lod){
  vec3 m=textureLod(map1,uv,lod).rgb;
  float a=dot(m,vec3(.26,.58,.16));
  // Subdued mineral colours, with a lighter tint for fresh ejecta.
  return vec3(.99,.959,.92)*clamp(.49+(a-.46)*.96,.22,.88)+(m-a)*.87;
}
// Rough particulate material. A mixture of Lommel-Seeliger scattering and
// diffuse reflection avoids a glossy highlight and a bright atmospheric limb.
vec3 mercLight(vec3 albedo,vec3 n,vec3 rd,vec3 light,float elevation,float visibility,float ao){
  float nl=sat(dot(n,light));
  float nv=sat(dot(n,-rd));
  float back=sat(dot(-rd,light));
  float reflectance=mix(nl,2.*nl/(nl+nv+.045),.46);
  float direct=sqrt(reflectance)*(.91+.12*back+.11*pow(back,24.));
  float day=smoothstep(-.07,.04,elevation);
  // Warm regolith bounce on opposing slopes. Keep deep space unlit.
  float wall=sat(elevation-dot(n,light));
  vec3 indirect=vec3(.022,.027,.041)+day*(vec3(.065,.076,.095)+vec3(.202,.138,.083)*wall);
  float rough=mix(.84,.51,smoothstep(.26,.68,albedo.g));
  float glint=min(.47,mineralGlint(n,rd,light,rough));
  vec3 sunlit=albedo*vec3(1.09,1.034,.978)*direct+vec3(.25,.231,.215)*glint;
  return albedo*indirect*ao*ao+sunlit*visibility*day*(.76+.24*ao);
}
