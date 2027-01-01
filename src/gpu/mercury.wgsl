// Mercury, in body-fixed coordinates. Both MDIS products run from -180 to 180 E.
// Heights are km, positive outwards. Stay in linear height space through mipmaps.
const mercuryRadius: f32 = 2440.;
fn mercHeight(uv: vec2f, lod: f32) -> f32 {
  return textureSampleLevel(mercuryDEM,globe,uv,lod).r*10.2 - 5.44;
}

fn mercRock(uv: vec2f, lod: f32) -> vec3f {
  let m: vec3f = textureSampleLevel(map1,globe,uv,lod).rgb;
  let a: f32 = dot(m,vec3f(.26,.58,.16));
  // Subdued mineral colours, with a lighter tint for fresh ejecta.
  return vec3f(.99,.959,.92)*clamp(.49 + (a - .46)*.96,.22,.88) + (m - vec3f(a))*.87;
}

// Rough particulate material. A mixture of Lommel-Seeliger scattering and
// diffuse reflection avoids a glossy highlight and a bright atmospheric limb.
fn mercLight(albedo: vec3f, n: vec3f, rd: vec3f, light: vec3f, elevation: f32, visibility: f32, ao: f32) -> vec3f {
  let nl: f32 = sat(dot(n,light));
  let nv: f32 = sat(dot(n,-rd));
  let back: f32 = sat(dot(-rd,light));
  let reflectance: f32 = mix(nl,2.*nl/(nl + nv + .045),.46);
  let direct: f32 = sqrt(reflectance)*(.91 + .12*back + .11*pow(back,24.));
  let day: f32 = smoothstep(-.07,.04,elevation);
  // Warm regolith bounce on opposing slopes. Keep deep space unlit.
  let wall: f32 = sat(elevation - dot(n,light));
  let indirect: vec3f = vec3f(.022,.027,.041) + day*(vec3f(.065,.076,.095) + vec3f(.202,.138,.083)*wall);
  let rough: f32 = mix(.84,.51,smoothstep(.26,.68,albedo.g));
  let glint: f32 = min(.47,mineralGlint(n,rd,light,rough));
  let sunlit: vec3f = albedo*vec3f(1.09,1.034,.978)*direct + vec3f(.25,.231,.215)*glint;
  return albedo*indirect*ao*ao + sunlit*visibility*day*(.76 + .24*ao);
}
