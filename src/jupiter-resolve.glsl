uniform float strength,previousFov;
uniform sampler2D historyColor;
uniform mat3 previousView;
uniform vec3 translation;

// Reproject the centre ray (the two raw samples already carry opposite
// quarter-pixel offsets). Work in the rotating body frame over terrain.
vec3 temporal(vec2 uv,vec4 current){
  vec2 lens=vec2(size.x/size.y,1.);
  vec3 ray=previousView*normalize(vec3(screen*lens*fov,1.));
  vec3 point=ray*(exp2(current.a*32.)-1.)+translation;
  if(point.z<=0.)return current.rgb;
  vec2 last=.5+.5*point.xy/(point.z*previousFov*lens);
  if(any(greaterThan(abs(last-.5),vec2(.5))))return current.rgb;
  vec4 prev=textureLod(historyColor,last,0.);
  float motion=length((uv-last)*size);
  // At a stationary silhouette one sample can see sky and the other
  // rock. A depth rejection there would alternate between black and white.
  if(motion<.04)return .5*(texelFetch(historyColor,ivec2(gl_FragCoord.xy),0).rgb+current.rgb);
  float parallax=length(translation)*size.y/max(.001,2.*fov*length(point));
  // A moving HDR glint can be many times brighter than the surrounding
  // terrain. Keep subpixel coverage at rest but reject its moving trail.
  float hot=max(prev.r,max(prev.g,prev.b));
  float here=max(current.r,max(current.g,current.b));
  float trail=smoothstep(.16,1.4,motion)*smoothstep(.28,1.42,hot-max(.79,here));
  if(motion<.8&&parallax<.2)return mix(current.rgb,prev.rgb,.5*(1.-trail));
  float error=abs(prev.a-log2(1.+length(point))/32.);
  float keep=(1.-smoothstep(.006,.022,error))*(1.-smoothstep(6.,18.,motion));
  keep*=1.-trail;
  if(keep<=0.)return current.rgb;
  // Reject newly exposed terrain and clamp remaining history to nearby
  // colours. This keeps a bright horizon out of the dark side of a ridge.
  vec2 dx=vec2(1./size.x,0.),dy=vec2(0.,1./size.y);
  vec3 a=textureLod(sceneColor,uv+dx,0.).rgb,b=textureLod(sceneColor,uv-dx,0.).rgb;
  vec3 c=textureLod(sceneColor,uv+dy,0.).rgb,d=textureLod(sceneColor,uv-dy,0.).rgb;
  vec3 lo=min(current.rgb,min(min(a,b),min(c,d)));
  vec3 hi=max(current.rgb,max(max(a,b),max(c,d)));
  return mix(current.rgb,clamp(prev.rgb,lo-.012,hi+.012),.5*keep);
}

// Interleaved rays visit different parts of a cloud. Reconstruct their
// average with bilinear taps, keeping the unfiltered limb and deep lightning.
void main(){
  vec2 uv=screen*.5+.5;
  vec2 dx=vec2(1.33,0.)/vec2(textureSize(sceneColor,0));
  vec2 dy=vec2(0.,1.33)/vec2(textureSize(sceneColor,0));
  vec4 current=texelFetch(sceneColor,ivec2(gl_FragCoord.xy),0);
  vec3 c=previousFov>0.?temporal(uv,current):current.rgb;
  if(strength>0.){
    vec3 sides=texture(sceneColor,uv+dx).rgb+texture(sceneColor,uv-dx).rgb
              +texture(sceneColor,uv+dy).rgb+texture(sceneColor,uv-dy).rgb;
    vec3 corners=texture(sceneColor,uv+dx+dy).rgb+texture(sceneColor,uv+dx-dy).rgb
                +texture(sceneColor,uv-dx+dy).rgb+texture(sceneColor,uv-dx-dy).rgb;
    vec3 avg=(c*4.+sides*3.+corners)*.05;
    c=mix(c,avg,strength);
  }
  if(bloomActive){
    vec3 glow=texture(bloomColor,uv).rgb;
    // Blend in energy space, with a soft floor for near-black sky.
    vec3 base=max(c,vec3(0.))+.063;
    c=sqrt(base*base+.083*glow)-.063;
  }
  c=canopy(c);
  if(incident.x>0.)c=windowLight(c,uv);
  pixel=vec4(hdrScene?film(c):c,1.);
}
