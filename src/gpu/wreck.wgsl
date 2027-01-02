// Groups of ribs, skin, frame members and engine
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
  let t = (p-select(uFrame.joints.y,uFrame.joints.x,wing))*12.6;
  var q: vec3f;
  if(i<128){
    q = bus(i%64,v,wing);
  }else if(i<156){
    // Alternating outer shells and copper conduits on the exposed spine.
    let pipe = i>=144;
    let theta = select(f32(i-128)*.392699,f32(i-144)*.523599,pipe);
    let radius = select(1.29,1.46,pipe);
    let size = select(vec3f(.28,.097,2.32),vec3f(.072,.069,2.5),pipe);
    q = size*v+vec3f(0.,radius,.48);
    q = vec3f(turn(theta)*q.xy,q.z);
    kind = select(select(1.,2.,i%4==0),5.,pipe);
  }else if(i<172){
    // Broken rim of the docking collar. Tabs bend out individually.
    let bend = smoothstep(.0,.48,t)*seed;
    q = vec3f(.26,.14,.26)*v+vec3f(0.,1.35+.24*bend,-1.86-.37*bend);
    q = vec3f(turn(f32(i-156)*.392699)*q.xy,q.z);
    kind = 2.;
  }else if(i<177){
    let spar = .64+1.03*seed;
    q = v*vec3f(spar,.092,.13)+vec3f(-1.08-spar,0.,f32(i-174)*.79);
    q.y += (.5-seed)*.26*q.x;
    kind = 5.;
  }else if(i<193){
    // Fractured locking pins and the inner liner behind the open collar.
    q = v*vec3f(.097,.087,.34)+vec3f(0.,1.12,-1.83-.23*seed);
    q = vec3f(turn(f32(i-177)*.392699)*q.xy,q.z);
    kind = 5.;
  }else{
    // The hot nozzle and the remaining starboard beacon scatter light
    // through the fog even after the pressure hull loses contrast.
    q = select(vec3f(1.86,0.,-1.89),vec3f(6.21,.14,.2),i==194);
    kind = select(9.,10.,i==194);
  }
  // Only the port array and the broken spar shed panels. Preserve the
  // rigid relationship between the hull, its surviving engine and beacon.
  if(wing || (i>=172 && i<177)){
    let loose = max(0.,t-select(2.46,1.16,wing)-seed*2.);
    q = vec3f(turn(loose*seed)*q.xz,q.y).xzy;
    q += vec3f(seed-.5,rand(seed)-.5,rand(seed*27.)-.36)*loose*2.1;
  }
  q = vec3f(q.x,turn(.41+t*select(.69,1.83,wing))*q.yz);
  q = vec3f(turn(select(-.82+t*.44,-.94-t*1.13,wing))*q.xz,q.y).xzy;
  q = vec3f(turn(select(1.02-.57*t,.72*t-.38,wing))*q.xy,q.z);
  let port = vec3f(-12.+7.6*t,2.7-2.71*t,6.3+2.75*t);
  return q+select(uFrame.hull,port,wing);
}

// Eight sectors, each a cap triangle, two wall triangles and a base.
// Ceramic spalls have a ragged perimeter and a thin broken cross section.
// Molten beads use the same topology with a rounded, tapering neck.
fn spall(bead: bool) -> vec3f {
  let corner = array<i32,12>(0,1,2, 1,2,3, 2,4,3, 3,4,5)[vertexId%12];
  if(corner==0){return vec3f(0.,0.,-1.);}
  if(corner==5){return vec3f(.0,.0,1.);}
  let sector = (vertexId/12+1-corner%2)%8;
  let t = f32(sector)*.78539816;
  let upper = corner>=3;
  let bevel = select(1.,.82,upper);
  let radius = select(bevel*(.55+.64*rand(f32(sector)+seed*17.)),.86,bead);
  return vec3f(vec2f(cos(t),sin(t))*radius,select(-.5,.5,upper));
}

fn project() {
  let i: i32 = instanceId;
  let k: f32 = f32(i);
  seed = rand(k + .8);
  var a: f32 = rand(k + 54.25);
  let b: f32 = rand(k + 88.7);
  var c: f32 = rand(k + 244.7);
  let p: f32 = uFrame.event.x;
  if(uFrame.body==0){
    local = spall(i%3!=0);
  }else if(uFrame.body==5){
    local = spall(i<4);
  }else if(uFrame.body==8){
    local = spall(false);
  }else{
    local = cube();
  }
  var q: vec3f = local;
  kind = 0.;
  if((uFrame.body==6 && i<195)){
    if((i>=64 && p<uFrame.joints.y)){
      clipPosition = vec4f(0.,0.,-3.,1.);
      return;
    }
    q = serviceModule(i,p,q);
  }else{
    var origin: vec3f = vec3f(0.);
    var extent: vec3f = vec3f(.025,.018,.012);
    var t: f32 = 0.;
    if(uFrame.body==5){
      // A few fasteners leave the sill before the final collapse.
      if(i<9){
        t = (p-.868)*11.-.17*c;
        origin = vec3f((.5-.24*t+.09*(b-.5))*uFrame.aspect,-.79+t*(1.11+.36*b)-.49*t*t,1.-.76*t);
        extent = select(vec3f(.027,.008,.003),vec3f(.012,.012,.018),i<4);
      }else{
        t = (p-.966-.004*a)*63.;
        let theta = b*6.283185;
        let dir = vec2f(cos(theta),sin(theta));
        let lip = dir*vec2f(uFrame.aspect,1.)/max(abs(dir.x),abs(dir.y));
        origin = vec3f(lip*(1.1-t*(1.12+.62*seed)),1.14-t*(.34+.94*c));
        extent = vec3f(.014+.148*seed*seed,.006+.033*a,.005+.009*b);
      }
      kind = 2.;
    }else{
      if(uFrame.body==6){
        let start: f32 = select(uFrame.joints.y,uFrame.joints.x,i%2==0);
        t = (p - start)*12.6 - .52*c;
        let side: f32 = select(1.,-1.,i%2==0);
        origin = vec3f(side*(3.69 - t*(3.5 + 5.*a)),1.3 - 2.6*b + 2.4*t*(seed - .51),2.7 + t*(seed*6. - 1.));
        kind = select(1.,6.,i%4<2);
        extent = select(vec3f(.054,.034,.017)*(.47 + seed*1.83),vec3f(.069,.005,.004),kind==6.);
      }else{
        if(uFrame.body==0){
          let bead = i%3!=0;
          let start = select(.12,.38,bead)+c*select(.57,.37,bead);
          t = (p-start)/(.09+.096*a);
          let side = select(-1.,1.,i%2==0);
          let lip = select(vec2f(side*.62,1.),vec2f(-1.,.28),i%5==0);
          let source = (lip+.12*vec2f(a-.5,b-.5))*vec2f(uFrame.aspect,1.);
          origin = vec3f(source*(1.-t*(.17+.18*seed))+vec2f(.38*(b-.5),-.16)*t,1.04+.56*t*t);
          let radius = (.003+.038*pow(seed,4.))*smoothstep(.0,.1,t)*(1.-smoothstep(.58,.99,t));
          extent = radius*select(vec3f(1.54,.79,.19),vec3f(.63,.63,1.31-.65*t),bead);
          kind = select(1.,7.,bead);
          if(t>=1.){
            t = -1.;
          }
        }else{
          if(uFrame.body==8){
            let hit = uFrame.iceStrikes[3];
            let centre = hit.xy*vec2f(uFrame.aspect,1.);
            let delta = vec2f(cos(6.283185*a),sin(6.283185*a))*.55*c;
            t = (p-hit.z)*9.7-.35*c;
            let speed = vec3f(-1.76-2.23*b,(a-.65)*1.67,-.31-.48*seed);
            origin = vec3f(centre+delta,1.)+speed*t;
            extent = vec3f(.008+.054*seed*seed,.005+.024*a,.0026);
            kind = select(8.,2.,i%17==0);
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
    if(kind>=9.){
      // Camera-facing light volumes share the moving nozzle and wing tip.
      q += vec3f(local.xy*select(1.39,.79,kind==10.),0.);
    }
    world = q;
    clipPosition = vec4f(q.xy/uFrame.lens,q.z-.42,q.z);
    return;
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
  let light = normalize(select(vec3f(-.65,.49,.39),uFrame.lamp,uFrame.body==6));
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
    let p = uFrame.event.x;
    let uv = vec2f(.5)+.5*world.xy/(world.z*uFrame.lens);
    let scene = textureSampleLevel(sceneColor,clamped,uv,0.).rgb;
    let air = select(scene,film(scene),uFrame.hdrScene!=0);
    // A rising bank crosses the lower hull first, then the second deck
    // overtakes the capsule. Work in the release frame even during free look.
    let delta = world*uFrame.capsule;
    let edge = .034*delta.y+.019*delta.x+.08*sin(delta.z*.38+delta.x*.74);
    let bank = smoothstep(.28,.54,p-.35*edge);
    let mist = smoothstep(9.,29.,uFrame.depthKm);
    let veil = (1.-bank*.86)*(1.-smoothstep(.41,.56,p))*(1.-.46*mist);
    c += paint*(.12+.13*air)+vec3f(.68,.45,.28)*uFrame.event.w;
    c = mix(air,c,veil);
    if(p>=.56 && kind<9.){discard;}
    if(kind==3. || kind>=9.){
      let r = length(local.xy);
      let ember = (1.-smoothstep(.53,.71,p))*(.79+.21*sin(uFrame.clock*13.))*(1.-.31*bank);
      if(kind==3.){
        c += vec3f(1.,.45,.11)*ember*exp(-11.*abs(r-.68));
      }else{
        if(r>=1.){discard;}
        let blink = .34+.66*pow(.5+.5*cos(9.*uFrame.clock),6.);
        let beacon = blink*(1.-smoothstep(.79,.866,p))*(1.-.16*mist);
        let flux = select(vec3f(1.,.34,.061)*ember,vec3f(1.,.089,.026)*beacon,kind==10.);
        let halo = exp(-r*r*5.)*.45+exp(-r*r*65.)*2.6;
        pixel = vec4f(flux*halo,0.);
        return;
      }
    }
  }
  if(uFrame.body==0){
    let uv = .5+.5*world.xy/(world.z*vec2f(uFrame.aspect,1.));
    let reflected = textureSampleLevel(sceneColor,clamped,uv+n.xy*.055,0.).rgb;
    c = vec3f(.13,.048,.023)*(.4+sun)+reflected*.18+vec3f(.85,.19,.012)*smoothstep(.68,1.,length(local.xy));
    if(kind==7.){
      c = vec3f(1.,.31+.32*seed,.025)+reflected*(.21+.64*fresnel)+vec3f(.78)*specular;
    }
    c = mix(c,vec3f(1.),smoothstep(.76,.93,uFrame.event.x));
  }
  if(uFrame.body==8){
    if(kind==8.){
      let uv = .5+.5*world.xy/(world.z*vec2f(uFrame.aspect,1.));
      let glass = textureSampleLevel(sceneColor,clamped,uv+.036*n.xy,0.).rgb;
      let glitter = .32*smoothstep(.62,.93,length(local.xy))+.73*specular+.47*fresnel+uFrame.event.w;
      c = glass*.68+vec3f(.59,.816,1.)*(.19+glitter);
      let alpha = .54+.46*min(1.,glitter);
      pixel = vec4f(c*alpha,alpha);
      return;
    }
  }
  if(uFrame.body==5){
    let rim = smoothstep(.72,1.,length(local.xy));
    c = c*vec3f(.27,.19,.16)+vec3f(1.,.48,.21)*(.16*rim+.39*specular+.07*fresnel)*(.21+uFrame.event.z);
    c *= 1.-smoothstep(.977,.984,uFrame.event.x);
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
