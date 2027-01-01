fn longitude(d: vec3f) -> f32 {
  return select(atan2(d.x,d.z)/6.2831853 + .5,.5,abs(d.y)>.999999);
}

fn bandUV(u: f32, y: f32) -> vec2f {
  return vec2f(u,.5 + y/1.36);
}

fn main() {
  let ray: vec3f = vec3f(screen*uFrame.lens,1.);
  let d: vec3f = normalize(uFrame.frame*ray);
  let u: f32 = longitude(d);
  // Explicit angular footprints ignore the wrap of atan at +/- PI.
  let footprint: f32 = uFrame.lens.y/(uFrame.size.y*3.14159265*length(ray));
  let lod: f32 = max(0.,log2(footprint*f32(vec2i(textureDimensions(dust,0)).x)));
  let cloud: vec3f = textureSampleLevel(dust,globe,bandUV(u,d.y),lod).rgb;
  let uv: vec2f = vec2f(u,.5 - asin(clamp(d.y,-1.,1.))/3.14159265);
  let width: f32 = f32(vec2i(textureDimensions(survey,0)).x);
  let mapLod: f32 = max(1.65,log2(width*footprint/max(.17,length(d.xz))));
  var detail: f32 = textureSampleLevel(survey,globe,uv,mapLod).r;
  detail *= 1. - smoothstep(.82,.99,abs(d.y));
  let background: vec3f = vec3f(.0045,.008,.016) + cloud + vec3f(.65,.76,1.02)*min(.18,detail*.94);
  pixel = vec4f(background*.58,1.);
}
