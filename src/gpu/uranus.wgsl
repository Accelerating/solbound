// Local Y is the spin pole. The equatorial rings and the boundary of the
// summer haze cap use this same frame, even during the bank into descent.
const uranusRadius: f32 = 25362.;
// Gaussian approximation to a pixel integrating a narrow ringlet, in km.
// Preserve area at distance. The width floor favours visibility in flight.
fn narrowRing(d: f32, w: f32, footprint: f32) -> f32 {
  let inv: f32 = inverseSqrt(w*w + footprint*footprint);
  return exp(-d*d*inv*inv)*w*inv;
}

fn uranusRingDepth(p: vec2f, r: f32, footprint: f32) -> f32 {
  let dir: vec2f = p/vec2f(r);
  let apsis: f32 = dot(dir,vec2f(.89,-.456));
  let e: f32 = r - 51149. + 402.*apsis;
  var depth: f32 = .97*narrowRing(e,104. - 56.*apsis,footprint);
  depth += .26*narrowRing(r - 50024.,42.,footprint);
  depth += .32*narrowRing(r - 48300.,71.,footprint);
  depth += .41*narrowRing(r - 47627.,53.,footprint);
  depth += .18*narrowRing(r - 47176.,51.,footprint);
  depth += .53*narrowRing(r - 45661.,67.,footprint);
  depth += .55*narrowRing(r - 44718.,74.,footprint);
  depth += .28*narrowRing(r - 42571.,54.,footprint);
  depth += .21*narrowRing(r - 42234.,57.,footprint);
  depth += .3*narrowRing(r - 41837.,62.,footprint);
  return depth;
}

fn uranusRings(in_col: vec3f, rd: vec3f, closest: f32) -> vec3f {
  var col = in_col;
  let eye: vec3f = -uFrame.center[7]*uranusRadius*uFrame.uranusAxes;
  let ray: vec3f = rd*uFrame.uranusAxes;
  let pixelAngle: f32 = 2.*uFrame.fov/uFrame.size.y;
  let light: vec3f = normalize(uFrame.sun - uFrame.center[7]*uranusRadius)*uFrame.uranusAxes;
  let phase: f32 = pow(sat(dot(ray,light)),7.);
  let tint: vec3f = vec3f(.628,.678,.704)*(.91 + phase*.74);
  // A plane intersection alone loses the entire ring system on the frame
  // of the crossing. Resolve the nearest edge as a thin band in elevation.
  let edgeOn: f32 = 1. - smoothstep(.001,.022,abs(ray.y));
  if((edgeOn>0. && abs(eye.y)<80.)){
    let r: f32 = length(eye.xz);
    if((r>45661. && r<47176.)){
      let a: f32 = dot(ray.xz,ray.xz);
      let b: f32 = dot(eye.xz,ray.xz);
      let delta: f32 = b*b - a*(r*r - 45661.*45661.);
      let k: f32 = select((-b + sqrt(b*b + a*(47176.*47176. - r*r)))/a,(-b - sqrt(delta))/a,((b<0. && delta>=0.)));
      if(k<closest){
        let line: f32 = narrowRing(eye.y + k*ray.y,1.8,k*pixelAngle*.8);
        col = mix(col,tint,line*.65*edgeOn*(1. - smoothstep(28.,80.,abs(eye.y))));
      }
    }
  }
  if(abs(ray.y)<.00001){
    return col;
  }
  let k: f32 = -eye.y/ray.y;
  if((k<=0. || k>=closest)){
    return col;
  }
  let p: vec2f = eye.xz + k*ray.xz;
  let r: f32 = length(p);
  if((r<31500. || r>109000.)){
    return col;
  }
  let slope: f32 = dot(p/vec2f(r),ray.xz)/ray.y;
  let px: f32 = k*pixelAngle*sqrt(1. + slope*slope);
  let width: f32 = min(5200.,px*.59);
  let point: vec3f = vec3f(p.x,0.,p.y);
  let lit: f32 = select(smoothstep(.975,1.042,length(cross(point,light))/uranusRadius),1.,dot(point,light)>0.);
  var dense: f32 = select(0.,uranusRingDepth(p,r,width),r<57500.);
  var dust: f32 = .063*dustRing(r,39100.,1780.) + .034*dustRing(r,47600.,2600.);
  dust += .019*dustRing(r,67300.,1850.) + .011*dustRing(r,97700.,4730.);
  if((px<36. && dense>.002)){
    let grain: f32 = noise(point*.039)*.65 + noise(point*.218)*.35;
    dense *= 1. + (grain - .5)*(1. - smoothstep(1.,36.,px));
  }
  let grazing: f32 = inverseSqrt(.055 + abs(ray.y));
  var tau: f32 = min(1.,(dense + .63*dust*(1. + phase*5.))*grazing);
  tau *= smoothstep(.6,25.,k)*(1. - smoothstep(4100.,25300.,px));
  // At close range resolve the dark core of a ring inside its dust halo.
  let core: f32 = smoothstep(.045,.75,dense)*(1. - smoothstep(26.,170.,px));
  // A carbon-dark interior with fine lanes of sunlit grains on its edges.
  let lanes = (noise(vec3f(r*.122,4.,11.))-.5)*(1.-smoothstep(2.,18.,px));
  let shoulder = 4.*core*(1.-core);
  let stone = mix(tint,vec3f(.058,.081,.096),core)
    +vec3f(.73,.889,.94)*(.13+lanes*.24)*shoulder;
  tau = min(1.,tau*(1. + .79*smoothstep(38.,200.,px)));
  return mix(col,stone*(.07 + .93*lit),tau);
}

fn uranusTransmission(q: vec3f, light: vec3f) -> f32 {
  if(q.y*light.y>=0.){
    return 1.;
  }
  let p: vec2f = (q.xz - q.y*light.xz/vec2f(light.y))*uranusRadius;
  let r: f32 = length(p);
  if((r<38000. || r>54000.)){
    return 1.;
  }
  return 1. - .52*uranusRingDepth(p,r,257.);
}

// Flow follows latitude at low latitudes, then curves around the pole.
// Keep XYZ throughout so the fields remain continuous above the pole.
