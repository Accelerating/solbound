// Flight supplies true ground clearance. The tracer restores the exact
// local datum once, independent of camera resolution and pixel footprint.
// Interpolate the final sign change. Choosing the end of the interval
// makes a slow descent advance in visible steps, especially at low detail.
float surfaceHit(float a,float b,float above,float below){
  return mix(a,b,clamp(above/max(1.e-9,above-below),0.,1.));
}

// Shared by the orbit and local ray tests. Reduce the relief itself to
// zero at the outer boundary, keeping one opaque intersection per ray.
float sphereDrop(float d2,float radius){
  return d2/(radius+sqrt(max(0.,radius*radius-d2)));
}

// Filtering the packed RG bytes on some GPUs rounds highland heights
// into metre-high terraces. Match the landing sampler at texel centres,
// including the wrap across negative tile coordinates.
float highland(sampler2D field,vec2 uv){
  ivec2 dim=textureSize(field,0);
  vec2 q=fract(uv)*vec2(dim)-.5;
  vec2 f=fract(q);
  ivec2 a=ivec2(floor(q)),b=a+1;
  a+=ivec2(lessThan(a,ivec2(0)))*dim;
  b-=ivec2(greaterThanEqual(b,dim))*dim;
  vec2 top=mix(texelFetch(field,a,0).rg,texelFetch(field,ivec2(b.x,a.y),0).rg,f.x);
  vec2 bottom=mix(texelFetch(field,ivec2(a.x,b.y),0).rg,texelFetch(field,b,0).rg,f.x);
  return dot(mix(top,bottom,f.y),vec2(4080.,15.))/4095.;
}
float preciseHeight(sampler2D field,vec3 uv,vec3 weights){
  float h=0.;
  if(weights.x>0.)h+=weights.x*highland(field,uv.zy);
  if(weights.y>0.)h+=weights.y*highland(field,uv.xz);
  if(weights.z>0.)h+=weights.z*highland(field,uv.yx);
  return h;
}
