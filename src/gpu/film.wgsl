// Apply once, either in the 8-bit scene fallback or after HDR reconstruction.
// Preserve the existing display-authored midtones and the black sky. Blend
// hue-preserving and channel-wise shoulders so hot cores approach white.
fn film(in_c: vec3f) -> vec3f {
  var c = in_c;
  c = max(c,vec3f(0.));
  let peak: f32 = max(c.r,max(c.g,c.b));
  let contrast: f32 = 1. + .10*smoothstep(.034,.25,peak)*(2.*smoothstep(.21,.71,peak) - 1.);
  c *= contrast;
  let over: vec3f = max(c - vec3f(.72),vec3f(0.));
  let mapped: vec3f = min(c,vec3f(.72)) + over/(vec3f(1.) + over/vec3f(.28));
  let white: f32 = max(mapped.r,max(mapped.g,mapped.b));
  let scaled: vec3f = c*(white/max(.00001,peak*contrast));
  return mix(mapped,scaled,.34*(1. - smoothstep(1.,2.8,peak)));
}
