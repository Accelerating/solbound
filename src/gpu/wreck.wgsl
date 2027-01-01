// One box per instance. Groups of ribs, skin, frame members and engine
// segments share a rigid transform until their individual joints part.
fn rand(x: f32) -> f32 {
  return fract(sin(x*3.31 + .41)*2319.23);
}
struct Varyings {
  @builtin(position) clip: vec4f,
  @location(0) world: vec3f,
  @location(1) local: vec3f,
  @location(2) @interpolate(flat) kind: f32,
  @location(3) @interpolate(flat) seed: f32,
}
var<private> world: vec3f;
var<private> local: vec3f;
var<private> kind: f32;
var<private> seed: f32;
var<private> vertexId: i32;
var<private> instanceId: i32;
var<private> clipPosition: vec4f;


fn turn(a: f32) -> mat2x2f {
  var c: f32 = cos(a);
  let s: f32 = sin(a);
  return mat2x2f(c,s,-s,c);
}

fn cube() -> vec3f {
  let face: i32 = vertexId/6;
  let corner: i32 = array<i32,6>(0,1,2,2,1,3)[vertexId%6];
  let v: vec3f = vec3f(f32(corner/2),f32(corner%2),f32(face%2))*2. - vec3f(1.);
  return select(select(v.zxy,v.yzx,face<4),v,face<2);
}

// The ruptured service module still carries its starboard engine. The
// other nacelle and wing spar cross the window before capsule separation.
fn bus(part: i32, v: vec3f, wing: bool) -> vec3f {
  let side: f32 = select(1.,-1.,wing);
  var a: vec3f;
  kind = 1.;
  if(part<20){
    let angle: f32 = f32(part)*.3141593;
    a = v*vec3f(.27,.119,1.67);
    a.y += .926;
    let parts1 = turn(angle)*a.xy;
    a.x = parts1.x;
    a.y = parts1.y;
    if(part%5==0){
      kind = 2.;
    }
  }else{
    if(part<40){
      a = v*vec3f(.14,.16,.157) + vec3f(0.,.741,-1.67);
      let parts2 = turn(f32(part)*.3141593)*a.xy;
      a.x = parts2.x;
      a.y = parts2.y;
      kind = 2.;
    }else{
      if(part==40){
        a = v*vec3f(.66,.66,.062) + vec3f(0.,0.,-1.46);
        kind = 3.;
      }else{
        if(part<53){
          let u: f32 = f32(part - 41);
          a = v*vec3f(1.79,.046,.171) + vec3f(2.46,0.,.38*(u - 5.5));
          a.x += .17*abs(u - 5.5);
          kind = 4.;
        }else{
          if(part<58){
            a = v*vec3f(1.89,.096,.074) + vec3f(2.61,.057,f32(part - 55)*.972);
            kind = 2.;
          }else{
            a = v*vec3f(.074,.086,1.64) + vec3f(0.,1.08,.08);
            let parts3 = turn(f32(part - 58)*1.0472)*a.xy;
            a.x = parts3.x;
            a.y = parts3.y;
            kind = 5.;
          }
        }
      }
    }
  }
  a.x *= side;
  if(!wing){
    a.x += 1.86;
  }
  return a;
}

fn serviceModule(i: i32, p: f32, v: vec3f) -> vec3f {
  let wing: bool = i<64;
  let age: f32 = (p - (select(.472,.18,wing)))*12.6;
  if(age<0.){
    return vec3f(0.,0.,-1.);
  }
  var t: f32 = age;
  var q: vec3f;
  if(i<128){
    q = bus(i%64,v,wing);
  }else{
    if(i<144){
      var a: f32 = f32(i - 128)*.392699;
      q = v*vec3f(.31,.097,2.32) + vec3f(0.,1.29,.48);
      let parts4 = turn(a)*q.xy;
      q.x = parts4.x;
      q.y = parts4.y;
      kind = select(1.,2.,i%4==0);
    }else{
      if(i<156){
        q = v*vec3f(.08,.074,2.5) + vec3f(0.,1.46,.45);
        let parts5 = turn(f32(i - 144)*.523599)*q.xy;
        q.x = parts5.x;
        q.y = parts5.y;
        kind = 5.;
      }else{
        if(i<167){
          var a: f32 = f32(i - 156)*.5712;
          q = v*vec3f(.53,.136,.18) + vec3f(0.,1.4,-1.86);
          let parts6 = turn(a)*q.xy;
          q.x = parts6.x;
          q.y = parts6.y;
          kind = 2.;
        }else{
          q = v*vec3f(1.84,.13,.29) + vec3f(-2.71,.0,f32(i - 169)*.79);
          kind = 5.;
        }
      }
    }
  }
  let loose: f32 = max(0.,t - (select(2.46,1.16,wing)) - seed*4.);
  if(loose>0.){
    let parts7 = turn(loose*seed)*q.xz;
    q.x = parts7.x;
    q.z = parts7.y;
    q += vec3f(seed - .5,rand(seed) - .5,rand(seed*27.) - .36)*loose*2.1;
  }
  let parts8 = turn(.61 + t*(select(.47,1.83,wing)))*q.yz;
  q.y = parts8.x;
  q.z = parts8.y;
  let parts9 = turn(select(-.82 + t*.25,-.94 - t*1.13,wing))*q.xz;
  q.x = parts9.x;
  q.z = parts9.y;
  let parts10 = turn(select(1.02 - .37*t,.72*t - .38,wing))*q.xy;
  q.x = parts10.x;
  q.y = parts10.y;
  // Angular separation grows with differential velocity. Both groups
  // recede in perspective instead of shrinking their geometry.
  return q + (select(vec3f(6.9 - 3.22*t,-2.75 + 1.48*t,4.8 + 1.39*t + .51*t*t),vec3f(-11. + 7.52*t,2.7 - 2.71*t,5.3 + 1.35*t),wing));
}

fn project() {
  let i: i32 = instanceId;
  let k: f32 = f32(i);
  seed = rand(k + .8);
  var a: f32 = rand(k + 54.25);
  let b: f32 = rand(k + 88.7);
  var c: f32 = rand(k + 244.7);
  let p: f32 = uFrame.event.x;
  local = cube();
  var q: vec3f = local;
  kind = 0.;
  if((uFrame.body==6 && i<172)){
    if((i>=64 && p<.472)){
      clipPosition = vec4f(0.,0.,-3.,1.);
      return;
    }
    q = serviceModule(i,p,q);
  }else{
    var origin: vec3f = vec3f(0.);
    var extent: vec3f = vec3f(.025,.018,.012);
    var t: f32 = 0.;
    if(uFrame.body==5){
      t = (p - .964 - .004*a)*61.;
      let angle: f32 = b*6.283185;
      let direction: vec2f = vec2f(cos(angle),sin(angle));
      origin = vec3f(direction*(1.64 - t*(1.29 + .87*seed)),1.43 - 1.48*t*c);
      extent = vec3f(.014 + .156*seed*seed,.006 + .023*a,.012);
      kind = select(2.,6.,i%11==0);
    }else{
      if(uFrame.body==6){
        let start: f32 = select(.472,.18,i%2==0);
        t = (p - start)*12.6 - 1.31*c;
        let side: f32 = select(1.,-1.,i%2==0);
        origin = vec3f(side*(3.69 - t*(3.5 + 5.*a)),1.3 - 2.6*b + 2.4*t*(seed - .51),2.7 + t*(seed*6. - 1.));
        kind = select(1.,6.,i%4<2);
        extent = select(vec3f(.054,.034,.017)*(.47 + seed*1.83),vec3f(.069,.005,.004),kind==6.);
      }else{
        if(uFrame.body==0){
          t = fract(p*(2.7 + 2.1*a) + c);
          let angle: f32 = b*6.283185;
          origin = vec3f(vec2f(cos(angle),sin(angle))*(1.53 - .87*t),.92 + 2.*t);
          let radius: f32 = (.004 + .074*pow(seed,5.))*smoothstep(.01,.17,t)*(1. - smoothstep(.51,.88,t));
          extent = radius*vec3f(1.64,.75,.42);
          kind = select(7.,1.,i%4==0);
          if(c>p*1.42){
            t = -1.;
          }
        }else{
          if(uFrame.body==8){
            t = (p - .704)*6.3 - .71*c;
            origin = vec3f(1.68 - .51*a - t*(1.24 + 2.14*b),.28 + .49*(c - .5) + t*(a - .62)*2.6,1.19 - t*(.34 + seed));
            extent = vec3f(.009 + .064*seed*seed,.007 + .03*a,.003);
            kind = select(8.,2.,i%9==0);
          }
        }
      }
    }
    if((t<0. || t>5.)){
      clipPosition = vec4f(0.,0.,-3.,1.);
      return;
    }
    q *= extent;
    let parts11 = turn(a*5. + t*4.78)*q.yz;
    q.y = parts11.x;
    q.z = parts11.y;
    let parts12 = turn(t*seed*7. + c*7.)*q.xz;
    q.x = parts12.x;
    q.z = parts12.y;
    let parts13 = turn(b*6.283185 + t*(a - .5)*6.2)*q.xy;
    q.x = parts13.x;
    q.y = parts13.y;
    q += origin;
  }
  if(uFrame.body==6){
    q = uFrame.capsule*q;
  }
  world = q;
  clipPosition = vec4f(q.x/uFrame.aspect,q.y,q.z - .42,q.z);
}


fn shade() {
  var n: vec3f = normalize(cross(dpdx(world),dpdy(world)));
  let v: vec3f = normalize(-world);
  if(dot(v,n)<0.){
    n = -n;
  }
  let light: vec3f = normalize(vec3f(-.65,.49,.39));
  let sun: f32 = max(.0,dot(n,light));
  let fresnel: f32 = pow(1. - abs(dot(n,v)),2.);
  let specular: f32 = pow(max(0.,dot(reflect(-v,n),light)),15.);
  var paint: vec3f = select(vec3f(.804,.836,.784),vec3f(.18,.226,.255),kind==2.);
  if(kind==4.){
    paint = vec3f(.063,.12,.17);
  }
  if(kind==5.){
    paint = vec3f(.64,.257,.061);
  }
  var q: vec3f = abs(local);
  let edge: f32 = max(min(q.x,q.y),min(q.z,max(q.x,q.y)));
  let seam: f32 = smoothstep(.923,.994,edge);
  let bars: f32 = step(.66,fract(local.z*12.));
  paint *= .66 + .42*seed - .35*seam - .14*bars;
  if(kind==4.){
    paint += vec3f(.29*step(.85,fract(local.x*9.)));
  }
  var c: vec3f = paint*(.18 + sun*.77)*vec3f(1.12,.946,.687) + vec3f(1.,.8,.61)*(.19*fresnel + .49*specular);
  if(kind==3.){
    let r: f32 = length(local.xy);
    c = vec3f(1.,.33,.075)*(.58 + .42*sin(uFrame.clock*13.))*(.23 + exp(-16.*abs(r - .65)));
  }
  if(kind==6.){
    c = vec3f(1.25,.608,.23);
  }
  if(uFrame.body==6){
    c += vec3f(.46,.54,.62)*uFrame.event.w + paint*vec3f(.223,.181,.132);
    c = mix(c,vec3f(.378,.268,.157),smoothstep(13.,55.,world.z)*.78);
  }
  if(uFrame.body==0){
    c = mix(c,vec3f(1.,.43,.014),.16 + seed*.47);
    if(kind==7.){
      let r: f32 = length(local.xy);
      if(r>.94){
        discard;
      }
      c = vec3f(1.41,.38 + .78*r,.01 + .64*pow(r,4.)) + vec3f(.74)*specular;
    }
    c = mix(c,vec3f(1.),smoothstep(.76,.93,uFrame.event.x));
  }
  if(uFrame.body==8){
    if((kind==8. && local.x + local.y*.72>.49)){
      discard;
    }
    c = mix(c,vec3f(.41,.74,1.)*(.36 + fresnel + uFrame.event.w),.72) + vec3f(.6*seam);
  }
  if(uFrame.body==5){
    c += vec3f(.451,.562,.82)*(seam*.64 + .21)*uFrame.event.z;
  }
  pixel = vec4f(c,1.);
}

@vertex fn vertex(@builtin(vertex_index) vid: u32, @builtin(instance_index) iid: u32) -> Varyings {
  vertexId = i32(vid);
  instanceId = i32(iid);
  project();
  clipPosition.z = .5*(clipPosition.z + clipPosition.w);
  return Varyings(clipPosition, world, local, kind, seed);
}

@fragment fn fragment(input: Varyings) -> @location(0) vec4f {
  fragCoord = input.clip;
  world = input.world;
  local = input.local;
  kind = input.kind;
  seed = input.seed;
  shade();
  return pixel;
}
