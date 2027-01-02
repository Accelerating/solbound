// Two overlapping ranges of wind-blown detail. Use an integer number of
// repeats around the equator and a planar projection across each pole.
fn jetSample(uv: vec2f, slope: vec2f, lod: f32) -> vec4f {
  var field = textureSampleLevel(jetMap,tiled,uv,lod);
  let shade = textureSampleLevel(jetMap,tiled,uv+slope,lod+.35);
  field.w = field.z-shade.z+.65*(field.x-shade.x)+.35*(field.w-shade.w);

  if(lod<2.){
    let fine = textureSampleLevel(jetMap,tiled,uv*4.+vec2f(.22,.68),lod+2.);
    let amount = .76*(1.-smoothstep(-1.,2.,lod));
    field.x += amount*(fine.x-.5);
    field.y += amount*(fine.y-.20);
    field.z += amount*(fine.z-.27);
  }
  return field;
}

fn jetCirrus(base: vec3f, q: vec3f, sun: vec3f, px: f32, radius: f32, stretch: f32, shear: f32, density: f32, tint: vec3f) -> vec3f {
  let angular = px/radius;
  let fade = 1.-smoothstep(.009,.033,angular);
  if(fade<=0.){return base;}
  let lat = q.y;
  let drift = uFrame.time*.00019;
  let wind = noise(q*vec3f(13.,34.,13.)+vec3f(4.))-.5;
  let sweep = noise(q*vec3f(24.,86.,24.)+vec3f(wind))-.5;
  let bend = vec2f(.026*wind+.012*shear+drift,.018*wind+.006*sweep+.01*shear);
  let along = sun-q*dot(q,sun);
  let stepSize = .0028/max(.32,dot(q,sun));
  let polar = smoothstep(.80,.956,abs(lat));
  let lod = log2(max(.001,angular*1024.*sqrt(.72*stretch)));
  var field = vec4f(0.);
  if(polar<1.){
    let uv = vec2f(4.*sphereUV(q).x,lat*stretch)+bend;
    let slope = vec2f(.637*(along.x*q.z-along.z*q.x)/max(.085,1.-lat*lat),stretch*along.y);
    field = jetSample(uv,slope*stepSize,lod);
  }
  if(polar>0.){
    let spin = rot(5.*lat+drift);
    let cap = jetSample(spin*q.xz+bend,(spin*along.xz)*stepSize,lod);
    field = mix(field,cap,polar);
  }
  let level = sat(.14+density);
  let high = smoothstep(.36,.96,field.z+.24*field.y);
  let contrast = (.24+.56*level)*(field.x-.5)+.14*(field.y-.23);
  let reliefLight = .29*field.w*(.52+.48*level);
  let low = base*max(.24,1.+contrast+reliefLight);
  let bright = mix(low,tint*(.94+.29*field.w),.46*high*level);
  return mix(base,bright,fade*sat(.42+density));
}
