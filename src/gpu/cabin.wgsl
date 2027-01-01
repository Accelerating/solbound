// Cross section of the pressurised viewport, from laminated glass towards
// the pilot. Each strip is a separate extruded layer with its own material.
fn saturateValue(x: f32) -> f32 {
  return clamp(x,0.,1.);
}

fn hash1(i: f32) -> f32 {
  return fract(sin(i*13.41 + 6.)*4321.03);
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
    let strain: f32 = smoothstep(.28,.93,p);
    let slam: f32 = smoothstep(.966,.981,p);
    // A compressed spar yields first at the joints, then folds inwards.
    let folds: f32 = max(0.,1. - abs(v.x + .29 - .39*v.y)*2.35) + .76*max(0.,1. - abs(v.y + .32*v.x)*3.14);
    xy -= rim*vec2f(.133,.169)*strain*(.39 + 1.05*folds);
    xy -= rim*slam*(1.07 + .28*folds + .08*abs(fract(s*8.) - .5));
    z -= .064*strain*folds + .22*slam;
  }
  if(uFrame.body==0){
    let soft: f32 = smoothstep(.32,.92,p);
    let melt: f32 = .47 + .17*sin(31.*s + uFrame.clock*1.4) + .35*cos(14.*s + uFrame.clock*.44);
    xy.y -= soft*max(0.,rim.y)*(.18 + .38*melt);
    xy += soft*vec2f(.05*sin(s*25. + uFrame.clock*1.7),.021*cos(s*64. + uFrame.clock));
    z += soft*.046*cos(s*31.);
  }
  if(uFrame.body==6){
    let shear: f32 = smoothstep(.127,.274,p);
    let split: f32 = smoothstep(.47,.59,p);
    xy.x += shear*.088*max(0.,-v.x)*(.63 + v.y) + .024*split*v.y;
    z += .087*shear*v.y*max(-v.x,0.);
  }
  if(uFrame.body==7){
    let dent: f32 = .16*smoothstep(.49,.56,p) + .39*smoothstep(.793,.822,p) + .38*smoothstep(.891,.922,p);
    let kink: f32 = max(0.,1. - abs(v.x - .43*v.y)*1.32);
    xy.y -= sign(v.y)*dent*abs(v.y)*(.45 + .56*kink);
    xy.x -= rim.x*.24*dent*(1. - abs(v.y));
    xy -= rim*smoothstep(.969,.994,p)*1.04;
    z -= kink*dent*.14;
  }
  if(uFrame.body==8){
    let breach: f32 = smoothstep(.702,.787,p)*smoothstep(.41,1.,v.x);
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
    power *= 1. - smoothstep(.29,.58,p);
  }
  c += mix(vec3f(.41,.829,.932),vec3f(1.,.21,.041),load)*power*light;
  if((uFrame.body==0 && load>0.)){
    let heat: f32 = load*(.29 + .118*sin(st.x*2.3 + uFrame.clock*.72) + .064*grain) + p*.88;
    c += vec3f(1.43,.25,.024)*smoothstep(.27,.85,heat);
    c += vec3f(.91,.86,.62)*smoothstep(.64,1.134,heat);
    c = mix(c,vec3f(1.),smoothstep(.842,.995,p));
  }
  if(uFrame.body==7){
    c = mix(c,c*.55 + vec3f(.023,.051,.064)*grain,smoothstep(.12,.64,p));
    c *= 1. - smoothstep(.974,1.,p);
  }
  if(uFrame.body==5){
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
