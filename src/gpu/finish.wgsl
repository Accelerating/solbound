fn main() {
  var col: vec3f = textureLoad(exterior,vec2i(fragCoord.xy),0).rgb;
  let plane: vec2f = screen*uFrame.size*(uFrame.fov/uFrame.size.y);
  let giant: bool = (uFrame.nearID>=5 && uFrame.nearID<=8);
  // Adapt the world before drawing damage, instruments and cabin lights.
  // Preserve over-range highlights until the lens pass.
  if(uFrame.photometry.w>0.){
    var eye: vec3f = max(col,vec3f(0.))*uFrame.photometry.x;
    let lum: f32 = dot(eye,vec3f(.2126,.7152,.0722));
    let dark: f32 = (1. - smoothstep(.006,.125,lum))*(1. - uFrame.photometry.z);
    eye = mix(eye,vec3f(lum)*vec3f(.86,.94,1.06),dark*.43);
    eye *= 1. - .32*dark;
    col = mix(col,eye,uFrame.photometry.w);
  }
  if(uFrame.warp>.01){
    let q: vec2f = vec2f(atan2(plane.y,plane.x)*112.,length(plane)*4. - uFrame.time*8.);
    let v: f32 = hash(floor(q));
    col += vec3f(.56,.7,1.)*smoothstep(.96,1.,v)*uFrame.warp*length(plane);
  }
  let edge: f32 = dot(screen,screen);
  let damage: f32 = max(uFrame.fall,uFrame.flash);
  if(((!giant && uFrame.nearID!=0) && ((damage>0. || uFrame.heat>.02)))){
    let burn: f32 = fbm(vec3f(plane*5.,uFrame.time*4.));
    col += vec3f(1.,.2,.04)*pow(edge*.61,2.)*burn*(uFrame.heat + damage*2.)*(select(1.,.54,uFrame.nearID==0));
    // Fractures propagate inward from the canopy rim as pressure rises.
    if(damage>.31){
      let p: vec2f = screen - vec2f(-.91,.68);
      let a: f32 = atan2(p.y,p.x);
      let r: f32 = length(p);
      let jitter: f32 = noise(vec3f(p*22.,7.))*.16 + noise(vec3f(p*80.,7.))*.04;
      let line: f32 = abs(sin(a*9. + r*1.8 + jitter*4.))*r;
      let wave: f32 = fract(r*6. + jitter + sin(5.*a)*.37);
      let crack: f32 = max(1. - smoothstep(.001,.019,line),(1. - smoothstep(.0,.018,wave))*.56);
      col += vec3f(crack*(1. - smoothstep(.0,(damage - .31)*3.6,r))*.78);
      col += vec3f(step(.92,damage)*hash(vec2f(floor(screen.y*155.),uFrame.time))*.15);
    }
    col += vec3f(1.,.76,.56)*(smoothstep(.82,.95,damage)*2. + step(.001,uFrame.flash)*exp(-uFrame.flash*16.));
    col *= 1. - smoothstep(.95,1.,damage);
  }
  col *= 1. - .17*edge;
  col += vec3f((hash(fragCoord.xy) - .5)*.012);
  col = clamp(col,vec3f(0.),vec3f(12.));
  if(uFrame.hdrScene==0){col = film(col);}
  pixel = vec4f(col,textureLoad(exterior,vec2i(fragCoord.xy),0).a);
}
