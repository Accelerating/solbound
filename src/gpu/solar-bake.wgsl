// Active regions are shared by the surface bake and the ray/loop intersections.
// Each local frame has its X axis along the pair of magnetic footpoints.
const regionCount: i32 = 12;
const regionPole: array<vec3f,regionCount> = array<vec3f,regionCount>(vec3f(.9522,-.2736,.1356),vec3f(.8896,-.3800,.2533),vec3f(.8794,-.0608,.4721),vec3f(.2883,-.1470,.9462),vec3f(.3260,-.2196,-.9195),vec3f(.7234,-.3375,-.6023),vec3f(.2609,.9648,.0313),vec3f(-.8290,.3335,-.4489),vec3f(-.7805,-.0514,.6230),vec3f(-.1940,.4901,-.8498),vec3f(-.8423,.4934,.2171),vec3f(.5759,-.7422,.3429));
// Tilt, half span, apex height in solar radii.
const regionShape: array<vec3f,regionCount> = array<vec3f,regionCount>(vec3f(-2.878,.057,.046),vec3f(-2.696,.036,.021),vec3f(-2.517,.084,.067),vec3f(-1.911,.129,.137),vec3f(1.679,.081,.074),vec3f(2.934,.092,.06),vec3f(.183,.063,.04),vec3f(-1.76,.073,.051),vec3f(1.741,.105,.12),vec3f(-1.693,.072,.043),vec3f(1.536,.124,.082),vec3f(-.579,.075,.047));
fn solarFrame(pole: vec3f, angle: f32) -> mat3x3f {
  let y: vec3f = normalize(pole);
  let east: vec3f = normalize(cross(vec3f(0,1,0),y));
  let x: vec3f = east*cos(angle) + cross(y,east)*sin(angle);
  return mat3x3f(x,y,cross(x,y));
}

// A seamless tile of convective granules. Distort the lattice at three
// scales, vary the shape of the upwellings, and keep narrow sinking lanes.
fn granulation(uv: vec2f) -> f32 {
  var p: vec2f = uv*vec2f(64.,32.);
  let a: vec3f = vec3f(uv*256.,19.);
  let flow: vec2f = vec2f(noise(a),noise(a + vec3f(75.2))) - vec2f(.5);
  let bend: vec2f = vec2f(noise(a*2.),noise(a*2. + vec3f(13.7))) - vec2f(.5);
  p += .31*flow + .11*bend;
  let cell: vec2f = floor(p);
  let f: vec2f = fract(p);
  var first: f32 = 5.;
  var second: f32 = 5.;
  var id: f32 = 0.;
  for(var y=-1; y<=1; y++){
    for(var x=-1; x<=1; x++){
      let o: vec2f = vec2f(f32(x),f32(y));
      let key: vec2f = wrap2(cell + o,vec2f(64.,32.));
      var d: vec2f = f - o - vec2f(.04) - .92*vec2f(hash(key),hash(key + vec2f(11.6)));
      let r: f32 = dot(d,d);
      if(r<first){
        second = first;
        first = r;
        id = hash(key + vec2f(33.));
      }else{
        second = min(second,r);
      }
    }
  }
  let gap: f32 = sqrt(second) - sqrt(first);
  let lane: f32 = 1. - smoothstep(.0,.17,gap);
  let top: f32 = .61 + .33*(id - .5) - .28*first + .3*flow.x + .14*bend.x;
  // The brightest rims sit just inside cool intergranular lanes.
  let wall = exp(-abs(gap-.145)*15.);
  let breakup = noise(a*4.)-.5;
  return sat(top+.155*wall-.435*lane+breakup*(.085+.15*wall));
}

fn main() {
  let uv: vec2f = screen*.5 + vec2f(.5);
  let angle: vec2f = vec2f((uv.x - .5)*2.,.5 - uv.y)*PI;
  let n: vec3f = vec3f(sin(angle.x)*cos(angle.y),sin(angle.y),cos(angle.x)*cos(angle.y));
  var p: vec3f = n*6.;
  let twist: vec3f = vec3f(fbm(p),fbm(p + vec3f(18.7)),fbm(p + vec3f(51.3))) - vec3f(.5);
  let q: vec3f = p + twist*1.47;
  let band: f32 = fbm(q*1.9);
  let field: f32 = fbm(q*3.1 + vec3f(band*3.));
  let network: f32 = fbm(q*11.3 + vec3f(field*4.));
  let thread: f32 = exp(-abs(field - .42)*32.);
  var base: f32 = .48 + .65*(band - .5) + .47*(network - .5) - thread*.13;
  var activity: f32 = smoothstep(.56,.84,field);
  var spot: f32 = 0.;
  for(var i=0; i<regionCount; i++){
    let shape: vec3f = regionShape[i];
    if(dot(n,regionPole[i])<1. - 6.*shape.y*shape.y){
      continue;
    }
    let loc: vec3f = n*solarFrame(regionPole[i],shape.x);
    var v: vec2f = loc.xz/vec2f(shape.y);
    v += .34*twist.xy + .23*vec2f(field - .5,network - .5);
    let u: f32 = sign(v.x);
    let foot: vec2f = v - vec2f(u,0.);
    let dist: f32 = length(foot*vec2f(.95,1.15));
    let force: f32 = exp(-dist*1.65);
    let rotAngle: f32 = atan2(foot.y,foot.x) + u*force*2.;
    let fan: vec3f = vec3f(cos(rotAngle),sin(rotAngle),dist*.19);
    let fibril: f32 = fbm(fan*12. + vec3f(7.*f32(i)));
    let activePatch: f32 = exp(-dot(v*vec2f(.59,1.),v*vec2f(.59,1.))*.64);
    activity += force*(.7 + fibril) + activePatch*(.32 + 2.1*(network - .5));
    base += force*(fibril - .5)*1.38;
    // Group a large umbra with several smaller trailing pores.
    var d: f32 = min(dist,1.85*length(foot - vec2f(-u*.33,.18)));
    d = min(d,2.45*length(foot + vec2f(u*.45,.12)));
    d *= 1. + .25*u + .59*(network - .5) + .45*(fibril - .5);
    let fingers = .5+.5*cos(24.*rotAngle+9.*fibril+6.*dist);
    let sheath = smoothstep(.09,.22,d)*(1.-smoothstep(.39,.64,d));
    let penumbra = (1.-smoothstep(.26,.53,d))*(.69-.48*fibril+.18*(fingers-.5));
    base += sheath*(.22*fingers-.12);
    activity += .32*sheath*smoothstep(.41,.73,fibril);
    spot = max(spot,mix(penumbra,1.,1. - smoothstep(.105,.235,d)));
  }
  pixel = vec4f(sat(base),sat(activity),spot,granulation(uv));
}
