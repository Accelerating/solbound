// East, north and outward at the centre of the Voyager-era dark spot.
const neptuneRadius: f32 = 24622.;
// Low optical depth dust. Integrate the narrow rings over the pixel cone,
// with localised brighter arcs only on the outermost Adams ring.
fn dustRing(r: f32, centre: f32, width: f32) -> f32 {
  let x: f32 = (r - centre)/width;
  return exp(-x*x);
}

fn neptuneRings(col: vec3f, rd: vec3f, closest: f32) -> vec3f {
  let eye: vec3f = -uFrame.center[8]*neptuneRadius;
  let tilt: f32 = dot(rd,uFrame.neptunePole);
  if(abs(tilt)<.0001){
    return col;
  }
  let d: f32 = -dot(eye,uFrame.neptunePole)/tilt;
  if((d<=0. || d>=closest)){
    return col;
  }
  let p: vec3f = eye + rd*d;
  let r: f32 = length(p);
  if((r<37000. || r>67000.)){
    return col;
  }
  let px: f32 = 2.*d*uFrame.fov/uFrame.size.y;
  let slope: f32 = dot(p,rd)/(r*tilt);
  let w: f32 = min(1600.,max(55.,px*sqrt(1. + slope*slope)));
  let light: vec3f = normalize(uFrame.sun - uFrame.center[8]*neptuneRadius);
  let umbra: f32 = select(1.,smoothstep(.97,1.045,length(cross(p,light))/neptuneRadius),dot(p,light)<0.);
  let angle: f32 = atan2(dot(p,uFrame.neptuneAxes[0]),dot(p,uFrame.neptuneAxes[2]));
  let arc: f32 = dustRing(angle,-.66,.09) + dustRing(angle,-.42,.066) + dustRing(angle,-.25,.051) + dustRing(angle,-.116,.045);
  let thin: f32 = .032*dustRing(r,41900.,w) + .083*dustRing(r,53200.,w) + .043*dustRing(r,57600.,w) + (.097 + .29*arc)*dustRing(r,62930.,w);
  let dust: f32 = .017*dustRing(r,55400.,2370.) + thin*min(1.,135./w);
  let phase: f32 = .81 + 2.9*pow(sat(dot(light,rd)),9.);
  return mix(col,vec3f(.55,.64,.7)*phase*(.11 + .89*umbra),dust*smoothstep(15.,1100.,d));
}

// The jet bends around a broad anticyclone. Its core is an opening in
// deeper haze. The white clouds are carried on a separate, higher shell.
