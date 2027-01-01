fn hash(p: vec2f) -> f32 {
  var q: vec3f = fract(p.xyx*vec3f(.1031,.103,.0973));
  q += vec3f(dot(q,q.yzx + vec3f(33.33)));
  return fract((q.x + q.y)*q.z);
}

fn noise(p: vec2f) -> f32 {
  let i: vec2f = floor(p);
  var f: vec2f = fract(p);
  f = f*f*(vec2f(3.) - 2.*f);
  return mix(mix(hash(i),hash(i + vec2f(1,0)),f.x),mix(hash(i + vec2f(0,1)),hash(i + vec2f(1.)),f.x),f.y);
}

fn dust(in_p: vec2f) -> f32 {
  var p = in_p;
  var sum: f32 = 0.;
  var a: f32 = .52;
  for(var i=0; i<6; i++){
    sum += noise(p)*a;
    p = mat2x2f(1.6,1.3,-1.3,1.6)*p + vec2f(5.7);
    a *= .51;
  }
  return sum;
}

fn stars(p: vec2f, spacing: f32, chance: f32) -> vec3f {
  let ij: vec2f = floor(p/vec2f(spacing));
  let t: f32 = hash(ij);
  if(t>chance){
    return vec3f(0);
  }
  let v: vec2f = fract(p/vec2f(spacing)) - vec2f(.15) - .7*vec2f(hash(ij + vec2f(8.3)),hash(ij - vec2f(3.6)));
  let d: f32 = length(v)*spacing;
  let l: f32 = pow(t/chance,9.);
  return mix(vec3f(.62,.8,1.),vec3f(1.,.88,.7),hash(ij + vec2f(9.)))*(.38 + l*1.6)*(exp(-d*d/(.32 + l*.76)) + l*.23*exp(-d*.57));
}

fn cosmos(p: vec2f) -> vec3f {
  var q: vec2f = p*vec2f(.55,1.);
  let filaments: f32 = dust(q*4. + vec2f(dust(q*1.9)*2.));
  let band: f32 = exp(-abs(q.y + .45*q.x - .6 + .9*filaments)*2.9);
  var c: vec3f = vec3f(.007,.014,.029) + vec3f(.13,.18,.26)*pow(filaments,3.)*(.27 + band*3.);
  c += vec3f(.11,.074,.033)*pow(dust(q*3.7 + vec2f(51.)),3.)*band;
  return c + stars(fragCoord.xy,8.,.29)*.72 + stars(fragCoord.xy + vec2f(47.),26.,.19);
}

// Positions in the plane of the rings. A radial density profile resolves the
// separate rings, the Cassini Division, braided strands and the dusty inner edge.
fn rings(r: f32, footprint: f32) -> f32 {
  if((r<1.12 || r>2.39)){
    return 0.;
  }
  var f: f32 = noise(vec2f(r*108.,31.));
  // Filter finer strands once they approach a single screen pixel.
  let detail: f32 = 1. - smoothstep(.001,.006,footprint);
  let v: f32 = mix(.5,noise(vec2f(r*425.,28.)),detail);
  let tau: f32 = select(select(select(select(select(select(select(select(select(select(select(select(0.,.25,r<2.35),.035,r<2.34),.52,r<2.27),.05,r<2.215),.77,r<2.20),.055,r<2.015),.13,r<1.96),.98,r<1.92),.82,r<1.72),.61,r<1.63),.26,r<1.51),.055,r<1.24);
  return tau*(.41 + .41*f + .35*v + .2*detail*sin(r*1722.) + .18*noise(vec2f(r*17.,4.)));
}

fn moon(color: vec3f, p: vec2f, sun: vec3f, r: f32) -> vec3f {
  let d: f32 = length(p);
  if(d>1.){
    return color;
  }
  let n: vec3f = vec3f(p,sqrt(1. - d*d));
  let land: f32 = dust(n.xy*3. + vec2f(n.z*1.2));
  let diffuse: f32 = max(0.,dot(n,sun) + .08*(land - .56));
  let m: vec3f = vec3f(.026,.032,.045) + vec3f(1.,.885,.78)*sqrt(diffuse)*(.41 + land*.68);
  return mix(color,m,smoothstep(0.,1.3,r*(1. - d)));
}

fn main() {
  let uv: vec2f = screen*.5 + vec2f(.5);
  var p: vec2f = (uv - uFrame.planet.xy)*uFrame.size/vec2f(uFrame.planet.z);
  var q: vec2f = mat2x2f(.943,-.333,.333,.943)*p;
  let light: vec3f = normalize(vec3f(-.52,.64,-.58));
  let axis: vec3f = vec3f(0,.951,.309);
  let d: f32 = length(p);
  let z: f32 = sqrt(max(0.,1. - d*d));
  let px: f32 = 1./uFrame.planet.z;
  let glow: f32 = pow(max(0.,dot(normalize(q),normalize(light.xy))),3.);
  var c: vec3f = cosmos(q);
  let outDist: f32 = max(0.,d - 1.);
  c += vec3f(1.,.66,.34)*glow*(.15*exp(-outDist*4.) + .26*exp(-outDist*30.) + .44*exp(-outDist*175.));
  if(d<1.){
    let n: vec3f = vec3f(q,z);
    let lat: f32 = dot(n,axis);
    let at: vec2f = vec2f(atan2(n.x,n.z),lat);
    let t: f32 = lat + .012*dust(at*vec2f(3.,13.)) + .0015*noise(at*95.);
    var gas: f32 = .44*noise(vec2f(t*9.,7.)) + .35*noise(vec2f(t*31.,19.)) + .17*noise(vec2f(t*123.,3.)) + .055*noise(vec2f(t*520.,2.));
    gas += .11*dust(at*vec2f(35.,105.));
    var albedo: vec3f = mix(vec3f(.39,.27,.2),vec3f(1.19,1.035,.75),smoothstep(.12,.92,gas));
    albedo = mix(albedo,vec3f(.4,.45,.47),.5*smoothstep(.68,.98,abs(t)));
    let mu: f32 = dot(n,light);
    let h: f32 = -lat/dot(axis,light);
    let shadow: f32 = select(0.,max(0.,rings(length(n + light*h),px)),h>0.);
    let soft: f32 = .5*(mu + sqrt(mu*mu + .002));
    let night: vec3f = vec3f(.011,.018,.032)*(.38 + gas*gas + .74*(1. - z));
    var surface: vec3f = night + albedo*pow(soft,.52)*smoothstep(-.19,.07,mu)*(1. - .9*shadow);
    surface += vec3f(1.,.82,.6)*glow*(.66*exp(-z*5.) + .09*exp(-z*1.5));
    surface += vec3f(.12,.19,.29)*pow(1. - z,5.)*(.2 + .8*glow);
    c = mix(c,surface,smoothstep(0.,px,1. - d));
  }
  let rz: f32 = -q.y*axis.y/axis.z;
  let point: vec3f = vec3f(q,rz);
  let r: f32 = length(point);
  if(((((d>1. || rz>z)) && r<2.39) && r>1.12)){
    let proj: f32 = dot(point,light);
    let shadow: f32 = select(0.,1. - smoothstep(.95,1.06,length(point - proj*light)),proj<0.);
    var opacity: f32 = 0.;
    let width: f32 = px*length(vec2f(point.x,point.y/(axis.z*axis.z)))/r;
    for(var i=0; i<5; i++){
      opacity += max(0.,rings(r + f32(i - 2)*width*.2,width))*.2;
    }
    let tint: vec3f = mix(vec3f(.6,.61,.62),vec3f(1.,.85,.68),.44 + .45*noise(vec2f(r*23.,1.)));
    let lit: vec3f = mix(tint*(.85 + .35*opacity),vec3f(.065,.078,.105),shadow);
    c = mix(c,lit,clamp(opacity,0.,1.));
  }
  c = moon(c,(p - vec2f(-1.31,-.96))/vec2f(.085),light,.085*uFrame.planet.z);
  c = moon(c,(p - vec2f(.72,1.16))/vec2f(.032),light,.032*uFrame.planet.z);
  c += (hash(fragCoord.xy + vec2f(3.)) - .5)*(vec3f(.012) + .032*c);
  pixel = vec4f(c,1.);
}
