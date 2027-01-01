// Reproject the centre ray (the two raw samples already carry opposite
// quarter-pixel offsets). Work in the rotating body frame over terrain.
fn temporal(uv: vec2f, current: vec4f) -> vec3f {
  let lens: vec2f = vec2f(uFrame.size.x/uFrame.size.y,1.);
  let ray: vec3f = uFrame.previousView*normalize(vec3f(screen*lens*uFrame.fov,1.));
  let point: vec3f = ray*(exp2(current.a*32.) - 1.) + uFrame.translation;
  if(point.z<=0.){
    return current.rgb;
  }
  let last: vec2f = vec2f(.5) + .5*point.xy/(point.z*uFrame.previousFov*lens);
  if(any((abs(last - vec2f(.5))>vec2f(.5)))){
    return current.rgb;
  }
  let prev: vec4f = textureSampleLevel(historyColor,clamped,last,0.);
  let motion: f32 = length((uv - last)*uFrame.size);
  // At a stationary silhouette one sample can see sky and the other
  // rock. A depth rejection there would alternate between black and white.
  if(motion<.04){
    return .5*(textureLoad(historyColor,vec2i(fragCoord.xy),0).rgb + current.rgb);
  }
  let parallax: f32 = length(uFrame.translation)*uFrame.size.y/max(.001,2.*uFrame.fov*length(point));
  // A moving HDR glint can be many times brighter than the surrounding
  // terrain. Keep subpixel coverage at rest but reject its moving trail.
  let hot: f32 = max(prev.r,max(prev.g,prev.b));
  let here: f32 = max(current.r,max(current.g,current.b));
  let trail: f32 = smoothstep(.16,1.4,motion)*smoothstep(.28,1.42,hot - max(.79,here));
  if((motion<.8 && parallax<.2)){
    return mix(current.rgb,prev.rgb,.5*(1. - trail));
  }
  let error: f32 = abs(prev.a - log2(1. + length(point))/32.);
  var keep: f32 = (1. - smoothstep(.006,.022,error))*(1. - smoothstep(6.,18.,motion));
  keep *= 1. - trail;
  if(keep<=0.){
    return current.rgb;
  }
  // Reject newly exposed terrain and clamp remaining history to nearby
  // colours. This keeps a bright horizon out of the dark side of a ridge.
  let dx: vec2f = vec2f(1./uFrame.size.x,0.);
  let dy: vec2f = vec2f(0.,1./uFrame.size.y);
  let a: vec3f = textureSampleLevel(sceneColor,clamped,uv + dx,0.).rgb;
  let b: vec3f = textureSampleLevel(sceneColor,clamped,uv - dx,0.).rgb;
  var c: vec3f = textureSampleLevel(sceneColor,clamped,uv + dy,0.).rgb;
  let d: vec3f = textureSampleLevel(sceneColor,clamped,uv - dy,0.).rgb;
  let lo: vec3f = min(current.rgb,min(min(a,b),min(c,d)));
  let hi: vec3f = max(current.rgb,max(max(a,b),max(c,d)));
  return mix(current.rgb,clamp(prev.rgb,lo - vec3f(.012),hi + vec3f(.012)),.5*keep);
}

// Interleaved rays visit different parts of a cloud. Reconstruct their
// average with bilinear taps, keeping the unfiltered limb and deep lightning.
fn main() {
  let uv: vec2f = screen*.5 + vec2f(.5);
  let dx: vec2f = vec2f(1.33,0.)/vec2f(vec2i(textureDimensions(sceneColor,0)));
  let dy: vec2f = vec2f(0.,1.33)/vec2f(vec2i(textureDimensions(sceneColor,0)));
  let current: vec4f = textureLoad(sceneColor,vec2i(fragCoord.xy),0);
  var c = current.rgb;
  if(uFrame.previousFov>0.){ c = temporal(uv,current); }
  if(uFrame.strength>0.){
    let sides: vec3f = textureSampleLevel(sceneColor,clamped,uv + dx,0.).rgb + textureSampleLevel(sceneColor,clamped,uv - dx,0.).rgb + textureSampleLevel(sceneColor,clamped,uv + dy,0.).rgb + textureSampleLevel(sceneColor,clamped,uv - dy,0.).rgb;
    let corners: vec3f = textureSampleLevel(sceneColor,clamped,uv + dx + dy,0.).rgb + textureSampleLevel(sceneColor,clamped,uv + dx - dy,0.).rgb + textureSampleLevel(sceneColor,clamped,uv - dx + dy,0.).rgb + textureSampleLevel(sceneColor,clamped,uv - dx - dy,0.).rgb;
    let avg: vec3f = (c*4. + sides*3. + corners)*.05;
    c = mix(c,avg,uFrame.strength);
  }
  if((uFrame.bloomActive!=0)){
    let glow: vec3f = textureSampleLevel(bloomColor,clamped,uv,0.).rgb;
    // Blend in energy space, with a soft floor for near-black sky.
    let base: vec3f = max(c,vec3f(0.)) + vec3f(.063);
    c = sqrt(base*base + .083*glow) - vec3f(.063);
  }
  c = canopy(c);
  if(uFrame.incident.x>0.){
    c = windowLight(c,uv);
  }
  pixel = vec4f(select(c,film(c),(uFrame.hdrScene!=0)),1.);
}
