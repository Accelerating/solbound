// The material shaders use approximately square-root light values.
// Extract energy at each tap before reduction, keeping narrow lava lanes
// and lightning bright without letting single hot pixels flood the lens.
fn energy(uv: vec2f) -> vec3f {
  var c: vec3f = min(textureSampleLevel(sourceImage,clamped,uv,0.).rgb,vec3f(4.));
  let peak: f32 = max(c.r,max(c.g,c.b));
  return c*c*smoothstep(.71,1.21,peak);
}

fn main() {
  let uv: vec2f = screen*.5 + vec2f(.5);
  let d: vec2f = vec2f(1.)/vec2f(vec2i(textureDimensions(sourceImage,0)));
  let q: vec2f = d*vec2f(1.,-1.);
  var c: vec3f;
  if(uFrame.stage==0){
    c = .25*(energy(uv + d) + energy(uv - d) + energy(uv + q) + energy(uv - q));
  }else{
    // Overlapping bilinear footprints soften subpixel motion at each scale.
    c = .125*(textureSampleLevel(sourceImage,clamped,uv + d,0.).rgb + textureSampleLevel(sourceImage,clamped,uv - d,0.).rgb + textureSampleLevel(sourceImage,clamped,uv + q,0.).rgb + textureSampleLevel(sourceImage,clamped,uv - q,0.).rgb);
    c += .5*textureSampleLevel(sourceImage,clamped,uv,0.).rgb;
    if(uFrame.stage==2){
      c = mix(textureSampleLevel(fineImage,clamped,uv,0.).rgb,c,.61);
    }
  }
  pixel = vec4f(c,1.);
}
