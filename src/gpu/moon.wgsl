// The lunar prime meridian stays pointed at Earth. Both layers run west
// to east and north to south. Pack them vertically to stay at 16 samplers.
const moonRadius: f32 = 1737.;
fn moonHeight(uv: vec2f, lod: f32) -> f32 {
  // LOLA unsigned half metres, offset by 10 km and scaled to 0..42000.
  return select(0.,atlasSample(map9,uv,lod,1.)*21. - 10.,hasElevation(map9));
}

fn moonRock(uv: vec2f, lod: f32) -> vec3f {
  let a: f32 = select(textureSampleLevel(map9,globe,uv,lod).r,atlasSample(map9,uv,lod,0.),hasElevation(map9));
  // Iron-rich plains are darker and cooler than the highlands. Fresh
  // material along rims and rays has the highest reflectance.
  let value: f32 = clamp(.514 + (a - .56)*1.04,.212,.82);
  return value*mix(vec3f(.952,.98,1.035),vec3f(1.019,1.005,.989),smoothstep(.27,.61,a));
}

// The dark, flooded basins have less secondary relief than the highlands.
fn lunarRoughness(albedo: f32) -> f32 {
  return mix(.38,.93,smoothstep(.27,.58,albedo));
}

// Keep the fine mantle matte. Above the dust, individual blocks expose
// angular faces with higher contrast and a cooler mineral tint.
fn lunarDust(soil: ptr<function,vec3f>, slope: ptr<function,vec2f>, rock: vec3f, grit: vec3f, fines: vec3f, close: f32) {
  let block: f32 = smoothstep(.18,.33,relief(vec4f(rock,1.)));
  let dust: f32 = (fines.b - .45)*.94 + (grit.b - .45)*.55;
  let mineral: f32 = (rock.b - .45)*mix(.51,1.14,block);
  let tint: vec3f = mix(vec3f(.985,.989,1.),vec3f(.76,.79,.835),block);
  (*soil) *= mix(vec3f(1.),tint*clamp(.98 + mineral + dust,.49,1.36),close);
  (*slope) += vec2f(fines.b - .45,grit.b - .45)*(.43*close);
}

// A broad backscatter lobe with a narrow opposition surge in the regolith.
// Earthshine gets its own direction and phase. The far side stays dark.
fn moonLight(soil: vec3f, n: vec3f, rd: vec3f, light: vec3f, radial: vec3f, visibility: f32, earthVisibility: f32, ao: f32) -> vec3f {
  let nl: f32 = sat(dot(n,light));
  let nv: f32 = sat(-dot(rd,n));
  let back: f32 = sat(dot(-rd,light));
  let diffuse: f32 = mix(nl,2.*nl/(nl + nv + .065),.69);
  var direct: f32 = pow(diffuse,.61)*(.81 + .22*back + .155*pow(back,42.));
  let day: f32 = smoothstep(-.064,.044,dot(radial,light))*parentLight(9,(uFrame.center[9] + radial)*moonRadius);
  let earth: vec3f = uFrame.moonAxes[2];
  let earthUp: f32 = dot(radial,earth);
  let phase: f32 = diffusePhase(earth,light);
  let bounce: f32 = mix(.36,.14,day)*phase*sqrt(sat(dot(n,earth)))*smoothstep(-.10,.14,earthUp);
  var indirect: vec3f = vec3f(.56,.772,1.18)*bounce*earthVisibility;
  let wall: f32 = 1. - sat(dot(n,radial));
  indirect += vec3f(.85,.9,1.)*(.010 + .038*day) + vec3f(.122,.105,.089)*wall*day;
  // Fine grains hide their shadows when the Sun is behind the observer.
  let dust: f32 = smoothstep(.19,.67,soil.g);
  direct *= .96 + .18*dust*pow(back,112.);
  return soil*(indirect*ao*ao + vec3f(1.049,1.021,.991)*direct*visibility*day*(.78 + .22*ao));
}
