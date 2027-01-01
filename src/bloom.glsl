#version 300 es
precision highp float;
precision highp sampler2D;
in vec2 screen;
out vec4 pixel;
uniform sampler2D sourceImage,fineImage;
uniform int stage;

// The material shaders use approximately square-root light values.
// Extract energy at each tap before reduction, keeping narrow lava lanes
// and lightning bright without letting single hot pixels flood the lens.
vec3 energy(vec2 uv){
  vec3 c=min(texture(sourceImage,uv).rgb,vec3(4.));
  float peak=max(c.r,max(c.g,c.b));
  return c*c*smoothstep(.71,1.21,peak);
}

void main(){
  vec2 uv=screen*.5+.5;
  vec2 d=1./vec2(textureSize(sourceImage,0));
  vec2 q=d*vec2(1.,-1.);
  vec3 c;
  if(stage==0){
    c=.25*(energy(uv+d)+energy(uv-d)+energy(uv+q)+energy(uv-q));
  }else{
    // Overlapping bilinear footprints soften subpixel motion at each scale.
    c=.125*(texture(sourceImage,uv+d).rgb+texture(sourceImage,uv-d).rgb
           +texture(sourceImage,uv+q).rgb+texture(sourceImage,uv-q).rgb);
    c+=.5*texture(sourceImage,uv).rgb;
    if(stage==2)c=mix(texture(fineImage,uv).rgb,c,.61);
  }
  pixel=vec4(c,1.);
}
