// The same body-fixed source list drives orbital colour, local relief
// and collision (src/io.js). xyz is in rim radii, w in kilometres.
fn ioBasin(p: vec3f, count: i32) -> vec4f {
  for(var i=0;i<count;i++){
    let vent = uFrame.ioVents[i];
    let v = p-vent.xyz;
    let extent = select(3.*vent.w,8.,vent.w<1.);
    if(dot(v,v)<extent*extent){return vec4f(v/vent.w,vent.w);}
  }
  return vec4f(0.);
}

fn ioRadius(v: vec3f) -> f32 {
  return length(v*vec3f(1.,1.17,.93))+.12*sin(3.*v.x+2.*v.z)*sin(3.*v.y-v.z)
    +.052*sin(7.*v.y+2.*v.x+3.*v.z)+.031*sin(11.*v.x-5.*v.y+8.*v.z);
}

fn ioHeight(p: vec3f) -> f32 {
  let v = ioBasin(p,i32(uFrame.ioOrigin.w));
  if(v.w==0.){return 0.;}
  let d = ioRadius(v.xyz);
  let ridge = 1.+.32*sin(4.*v.y+2.*v.z)+.22*sin(7.*v.x-3.*v.y);
  let rim = (.17*(1.-smoothstep(1.,1.39,d))+.09*(1.-smoothstep(1.24,1.64,d)))*ridge;
  let hollow = .38*(1.-smoothstep(.55,.83,d))+.39*(1.-smoothstep(.84,1.02,d));
  if(v.w<1.){
    let downstream = .48*v.x-.88*v.y;
    let channel = .88*v.x+.48*v.y+.27*sin(1.7*downstream);
    let breach = exp(-5.*channel*channel)*smoothstep(0.,1.,downstream)*smoothstep(.5,.96,d)*(1.-smoothstep(1.16,3.9,d));
    return 1.94*pow(1.-smoothstep(1.,8.,d),1.82)+rim-hollow-.47*breach;
  }
  return 1.24*(.32*(1.-smoothstep(1.,2.48,d))+rim-hollow);
}

// A fractured lid with incandescent seams, a dark bench at the high
// water mark and a few spillways through the low side of the rim.
// x = basalt cover, y = exposed melt, z = indirect glow.
fn ioLava(v: vec4f, pixelKm: f32) -> vec3f {
  if(v.w==0.){return vec3f(0.);}
  let p = v.xyz;
  let d = ioRadius(p);
  let px = pixelKm/v.w;
  let scale = max(1.,v.w*.39);
  let field = p*scale;
  let block = noise(field*3.6+vec3f(12.));
  let stone = noise(field*11.3+vec3f(1.7*block));
  let grit = noise(field*37.+vec3f(1.24*stone));
  let edge = d+.23*(block-.5)+.09*(stone-.5)+.04*(grit-.5);
  let floorMask = 1.-smoothstep(.62,.81,edge);
  // Resolve smaller splinters only when the footprint is narrow enough.
  let fine = 1.-smoothstep(.008,.052,px*scale);
  let splinter = noise(field*128.+vec3f(2.4*grit))-.5;
  let rift = abs(block-.48+.21*(stone-.5)+.13*(grit-.5)+.052*fine*splinter);
  let seams = 1.-smoothstep(.004,.047+.037*(1.-fine),rift);
  let threads = 1.-smoothstep(.005,.043,abs(stone-.46+.21*(grit-.5)+.12*splinter));
  let width = .073+.054*stone+.47*px;
  let hotEdge = exp(-abs(edge-.645)/width);
  let lake = floorMask*(.07+seams*(.58+.67*grit)+fine*threads*.44+.19*smoothstep(.49,.77,stone));
  let band = hotEdge*(.19+1.08*block+.31*stone);
  var heat = max(lake,band);
  var basalt = 1.-smoothstep(1.19,2.01,edge+.49*(block-.5));
  var glow = exp(-abs(edge-.69)*3.8);
  if(v.w<1.){
    // A forked apron with different run-out lengths and cooled margins.
    let downstream = .48*p.x-.88*p.y;
    let across = .88*p.x+.48*p.y;
    let bend = .27*sin(1.7*downstream)+.44*(block-.5)+.17*(stone-.5);
    let main = abs(across+bend-.1*downstream);
    let split = abs(across+.67*bend+.41*max(0.,downstream-1.36));
    let branch = abs(p.y-.22*p.x+.52*bend+.35);
    let channel = min(min(main,split+.073),branch+.065);
    let reach = smoothstep(.35,.92,downstream)*(1.-smoothstep(3.8,6.8,d));
    let flow = max(reach, smoothstep(.61,1.24,p.x)*(1.-smoothstep(2.,4.,d)));
    let lobes = (1.-smoothstep(.12,.51,channel))*flow;
    basalt = max(basalt,(1.-smoothstep(.23,.86,channel))*flow);
    heat = max(heat,lobes*(.25+.77*seams+.54*stone)*(1.-smoothstep(.03,.28,channel)));
    glow = max(glow,lobes);
  }
  return vec3f(basalt,heat/(1.+2.8*px),glow);
}
