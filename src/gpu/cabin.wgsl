// Cross section of the pressurised viewport, from laminated glass towards
// the pilot. Each strip is a separate extruded layer with its own material.
fn saturateValue(x: f32) -> f32 {
  return clamp(x,0.,1.);
}

fn hash1(i: f32) -> f32 {
  return fract(sin(i*13.41 + 6.)*4321.03);
}

// The thin upper retainer and two brazed joints heat before the spar.
fn hotJoint(s: f32) -> f32 {
  let d = min(abs(s-1.19),abs(s-1.81));
  return .8*exp(-d*9.)+.61*exp(-abs(s-2.36)*15.)+.18*exp(-abs(s-1.5)*2.);
}
struct Varyings {
  @builtin(position) clip: vec4f,
  @location(0) position: vec3f,
  @location(1) st: vec2f,
  @location(2) @interpolate(flat) material: i32,
}
var<private> position: vec3f;
var<private> st: vec2f;
var<private> material: i32;
var<private> vertexId: i32;
var<private> instanceId: i32;
var<private> clipPosition: vec4f;


const section: array<vec2f,15> = array<vec2f,15>(vec2f(0.,1.08),vec2f(.008,1.04),vec2f(.012,1.),vec2f(.02,.99),vec2f(.026,.943),vec2f(.044,.932),vec2f(.049,.919),vec2f(.052,.885),vec2f(.065,.875),vec2f(.086,.872),vec2f(.095,.86),vec2f(.101,.847),vec2f(.162,.839),vec2f(.179,.811),vec2f(2.41,.761));
fn project() {
  let side: i32 = vertexId%2;
  let band: i32 = instanceId;
  let profile: vec2f = section[band + side];
  let s: f32 = f32(vertexId/2)/96.;
  // Project a chamfered bulkhead with a raised instrument sill.
  let v: vec2f = select(select(select(vec2f(2.*s - 7.,-1.),vec2f(-1.,5. - 2.*s),s<3.),vec2f(3. - 2.*s,1.),s<2.),vec2f(1.,2.*s - 1.),s<1.);
  let p: f32 = uFrame.event.x;
  let load: f32 = uFrame.event.y;
  let l: f32 = abs(v.x) + abs(v.y)*.61;
  let bevel: f32 = max(0.,l - 1.373);
  var rim: vec2f = v - sign(v)*bevel*vec2f(.53,.77);
  let ledge: f32 = smoothstep(.56,.98,-v.y);
  let sill: f32 = ledge*(.029 + .05*smoothstep(.22,.78,abs(v.x)) + .049*(1. - smoothstep(.15,.27,abs(v.x))));
  rim *= vec2f(.973,.978 - sill) - vec2f(.028*load);
  var z: f32 = profile.y;
  var xy: vec2f = rim*(vec2f(1.) + profile.x*vec2f(1.51/uFrame.aspect,1.));
  // Seat recoil is strongest on the near lip of the glass.
  xy += (1.74 - z)*uFrame.seat.xy - xy*uFrame.seat.z*.68;
  xy += (1.24 - z)*vec2f(sin(uFrame.clock*13.3),cos(uFrame.clock*18.9))*(.005*load + .065*uFrame.event.z);
  if(uFrame.body==5){
    // The crown kinks, the port brace buckles and a lower fastener
    // shears away. Outer backing strips lag the inner glazing bead.
    let crown = max(0.,1.-abs(s-1.375)*4.3);
    let port = max(0.,1.-abs(s-2.5)*3.8);
    let sillJoint = max(0.,1.-abs(s-3.75)*4.7);
    let slip = .074*crown*smoothstep(.32,.336,p)
      + .088*port*smoothstep(.64,.658,p)
      + .136*sillJoint*smoothstep(.868,.878,p);
    let bow = smoothstep(.25,.966,p)*(.053+.046*(port+crown));
    let lip = 1.-smoothstep(.025,.17,profile.x);
    let bend = bow+slip*(.68+.47*lip);
    let slam = smoothstep(.966,.981,p);
    xy -= rim*(bend+slam*(1.04+.29*(port+crown+sillJoint)));
    z -= .59*bend+.22*slam;
  }
  if(uFrame.body==0){
    let joint = hotJoint(s);
    let thin = 1.-smoothstep(.025,.18,profile.x);
    let yieldAt = .64-.27*joint-.12*thin;
    let soft = smoothstep(yieldAt,yieldAt+.36,p);
    let buckle = soft*(.015+.041*thin+.146*joint);
    xy -= rim*buckle;
    z += buckle*(.18+.13*thin);
  }
  if(uFrame.body==6){
    let shear: f32 = smoothstep(.014,uFrame.joints.x+.024,p);
    let split: f32 = smoothstep(uFrame.joints.y,uFrame.joints.y+.05,p);
    xy.x += shear*.088*max(0.,-v.x)*(.63 + v.y) + .024*split*v.y;
    z += .087*shear*v.y*max(-v.x,0.);
  }
  if(uFrame.body==7){
    // The frozen seal holds as the thin retaining lip bends away. A
    // buckle travels from the top clamp to the opposite sill and jamb.
    let lip = 1.-smoothstep(.03,.17,profile.x);
    let clampTop = max(0.,1.-abs(s-1.375)*2.4);
    let heel = max(0.,1.-abs(s-3.625)*2.6);
    let jamb = max(0.,1.-abs(s-2.5)*1.9);
    let crown = smoothstep(.793,.843,p);
    let sill = smoothstep(.891,.928,p);
    let joint = crown*(.081+.34*clampTop)+sill*(.095+.38*heel+.23*jamb);
    let flex = .084*smoothstep(.49,.67,p)*(1.+clampTop);
    let dent = (flex+joint)*(.73+.35*lip);
    let snap = smoothstep(.969,.991,p);
    xy -= rim*(dent+snap*(1.03+.22*heel));
    xy.x += .064*(crown*clampTop-sill*heel);
    z -= dent*.42+.17*snap;
  }
  if(uFrame.body==8){
    let breach: f32 = smoothstep(0.,.085,p-uFrame.iceStrikes[3].z)*smoothstep(.41,1.,v.x);
    xy += vec2f(breach*.32,breach*.072*sin(v.y*18.));
    z -= .28*breach;
  }
  st = vec2f(s*8.,f32(side));
  material = band;
  position = vec3f(xy*vec2f(uFrame.aspect,1.)*z,z);
  clipPosition = vec4f(xy*z,z - .42,z);
}


fn band(d: f32, w: f32) -> f32 {
  return 1. - smoothstep(w,w + .013,abs(d));
}

fn shade() {
  let p: f32 = uFrame.event.x;
  let load: f32 = uFrame.event.y;
  var n: vec3f = normalize(cross(dpdx(position),dpdy(position)));
  let eye: vec3f = normalize(-position);
  if(dot(n,eye)<0.){
    n = -n;
  }
  let reflected: vec3f = reflect(-eye,n);
  var xy: vec2f = position.xy/vec2f(position.z)/vec2f(uFrame.aspect,1.);
  let glint: f32 = pow(saturateValue(dot(reflected,normalize(vec3f(-.34,.68,-.67)))),24.);
  let sun: f32 = pow(saturateValue(dot(reflected,uFrame.lamp)),48.)*uFrame.directSun;
  let grain: f32 = hash1(floor(st.x*606.) + 9.*floor(st.y*62.));
  let u: f32 = fract(st.x);
  let seam: f32 = 1. - smoothstep(.003,.009,min(u,1. - u));
  let lip: f32 = select(.0,1.,(((material==0 || material==3) || material==6) || material==10));
  let rubber: f32 = select(0.,1.,(((material==1 || material==5) || material==7) || material==13));
  var steel: vec3f = mix(vec3f(.154,.189,.216),vec3f(.345,.389,.411),lip);
  steel *= .7 + .23*hash1(floor(st.x)) + .14*grain;
  let diffuse: f32 = .39 + .35*max(dot(n,uFrame.lamp),0.)*uFrame.directSun + .31*abs(n.y);
  let fresnel: f32 = pow(1. - abs(dot(n,eye)),3.);
  var c: vec3f = steel*diffuse + vec3f(.72,.84,1.)*(.18*glint + sun + .16*fresnel + .056*lip);
  c *= 1. - .72*rubber;
  c *= 1. - .67*seam;
  // Broad reflected colour from the outside scene, sharper on polished
  // edges. Let the existing emergency illumination take over under load.
  let uv: vec2f = xy*.37 + vec2f(.5) + reflected.xy*.15;
  let env: vec3f = textureSampleLevel(sceneColor,clamped,uv,0.).rgb;
  let bounce: vec3f = .5*env + .25*(textureSampleLevel(sceneColor,clamped,uv + vec2f(.038),0.).rgb + textureSampleLevel(sceneColor,clamped,uv - vec2f(.038),0.).rgb);
  let emergency: vec3f = c*(vec3f(.21) + .95*env) + env*(.054 + .15*lip + .12*fresnel);
  c *= vec3f(.63) + .77*bounce;
  c += bounce*(.08 + .23*lip + .18*fresnel)*(1. - .86*rubber)*(1. - .6*seam);
  c = mix(c,emergency,load);
  // Recessed Torx heads, ribbed seals, warning paint and power indicators.
  var light: f32 = 0.;
  if((material==4 || material==11)){
    var bolt: vec2f = vec2f((abs(u - .5) - .411)*10.,st.y - .5);
    if(material==11){
      bolt.x *= .46;
    }
    let d: f32 = length(bolt);
    if(d<.39){
      let a: f32 = atan2(bolt.y,bolt.x);
      c *= .18;
      c += vec3f(.29,.34,.40)*band(d - .28,.037)*(.55 + .44*sin(a));
      c += vec3f(.094)*smoothstep(.11,.13,d + .017*sin(6.*a))*(1. - smoothstep(.19,.24,d));
    }
    if(material==11){
      let slot: f32 = band(u - .5,.212)*band(st.y - .5,.25);
      c *= 1. - slot*.85;
      let bars: f32 = step(.31,fract(u*21.));
      light = slot*bars*band(st.y - .5,.113)*step(u,.63);
    }
  }
  if(material==7){
    c *= .66 + .34*step(.55,fract(st.x*47.));
  }
  if(material==8){
    let stripe: f32 = step(.52,fract(12.*st.x + .64*st.y));
    if(wrap1(floor(st.x),4.)==1.){
      c = mix(c,vec3f(.67,.424,.142),stripe*band(u - .5,.261)*.71);
    }else{
      light = band(u - .5,.118)*band(st.y - .5,.11);
    }
  }
  let ambient: f32 = dot(bounce,vec3f(.22,.7,.08));
  c *= mix(.32,1.,sqrt(max(uFrame.directSun,ambient*(1. - load)))) + .28*load*(1. - uFrame.directSun);
  c += vec3f(.64,.82,1.)*(select(1.,.09,uFrame.body==7))*uFrame.event.w*(.19 + lip*.47)*(1. - .8*rubber);
  c += vec3f(1.,.39,.16)*uFrame.event.z*(.12 + .23*lip);
  var power: f32 = 1. - smoothstep(.57,.92,p + .22*hash1(floor(st.x)));
  if(uFrame.body==7){
    power *= 1.-smoothstep(.38,.56,p+.046*hash1(floor(st.x)));
  }
  c += mix(vec3f(.41,.829,.932),vec3f(1.,.21,.041),load)*power*light;
  if((uFrame.body==0 && load>0.)){
    let joint = hotJoint(st.x);
    let heat = .115*load+p*(.59+.23*lip)+joint*(.28*load+.39*p)+.062*grain;
    let charred = rubber*smoothstep(.32,.54,heat);
    c *= 1.-.84*charred;
    let edgeHeat = heat-.35*charred+.16*seam;
    c += vec3f(.85,.085,.008)*smoothstep(.27,.77,edgeHeat);
    c += vec3f(.46,.61,.135)*smoothstep(.62,1.04,edgeHeat);
    c += vec3f(.22,.35,.75)*smoothstep(.88,1.29,edgeHeat);
    c = mix(c,vec3f(1.),smoothstep(.88,.994,p));
  }
  if(uFrame.body==7){
    let joint = exp(-abs(st.x-11.)*1.55)+exp(-abs(st.x-29.)*1.87)+exp(-abs(st.x-20.)*2.3);
    let rime = smoothstep(.15,.63,p+.17*joint)*(.15+.85*lip);
    let silver = vec3f(.41,.72,.82)*(.13+.54*grain)*rime;
    c = c*(1.-.45*rime)+silver*(.32+seam+joint*.61);
    c *= 1.-.49*smoothstep(.52,.75,p);
    c *= 1.-smoothstep(.969,.993,p);
  }
  if(uFrame.body==5){
    let crease = exp(-abs(st.x-11.)*2.)+exp(-abs(st.x-20.)*2.6)+exp(-abs(st.x-30.)*3.);
    let edge = (lip*.66+glint+.35*fresnel)*(1.-rubber);
    c *= 1.-.55*smoothstep(.68,.87,p);
    c += vec3f(.59,.16,.038)*crease*edge*smoothstep(.31,.84,p)*(.21+uFrame.event.z);
    c *= 1. - smoothstep(.978,.987,p);
  }
  pixel = vec4f(c,1);
}

@vertex fn vertex(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varyings {
  vertexId = i32(vid);
  instanceId = i32(iid);
  project();
  clipPosition.z = .5*(clipPosition.z + clipPosition.w);
  return Varyings(clipPosition, position, st, material);
}

@fragment fn fragment(input: Varyings) -> @location(0) vec4f {
  fragCoord = input.clip;
  position = input.position;
  st = input.st;
  material = input.material;
  shade();
  return pixel;
}
