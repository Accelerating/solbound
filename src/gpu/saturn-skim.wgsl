// Long ammonia rolls shear across a darker, counter-moving lower deck.
// Coordinates and optical distances are in kilometres.
fn saturnMist(p: vec3f, stride: f32) -> f32 {
  let lower = smoothstep(12.,26.,-p.z);
  let flow = mix(1.8,-2.7,lower)*uFrame.time;
  let q = vec3f((p.x+flow+.84*p.z)*.031,p.y*.094,p.z*.119);
  let roll = noise(q*.41);
  let curl = q+vec3f(roll*.71,roll*1.68,.38*sin(q.y+roll*5.));
  let cell = noise(curl);
  let top = -12.8+13.*(roll-.5)+9.*(cell-.5);
  let cap = min(.43,(top-p.z)*.15);
  let belt = .14+.14*cos(p.z*.34+roll*4.);
  var d = mix(cap,belt,lower)+.31*(noise(curl.zxy*2.47)-.5);
  if(d<-.18 || stride<0.){return max(0.,d);}
  let wisp = abs(noise(curl.yzx*6.86)-.46);
  d += (.18-wisp)*.73;
  if(stride<2.4){
    d += (.46-noise(curl*13.7))*.14*(1.-smoothstep(.28,2.4,stride));
  }
  return max(0.,d);
}

fn saturnSkim(bg: vec4f, rd: vec3f, sunlight: vec3f) -> vec3f {
  let axis = -normalize(uFrame.center[6]);
  let vertical = saturnNormal(axis);
  let pole = uFrame.saturnAxes[1];
  let side = cross(pole,vertical);
  let east = select(normalize(side),uFrame.saturnAxes[0],length(side)<.001);
  let basis = mat3x3f(east,cross(vertical,east),vertical);
  let ray = rd*basis;
  let sun = sunlight*basis;
  let q = axis*uFrame.saturnAxes;
  let h = uFrame.alt-uFrame.depthKm;
  let day = smoothstep(-.17,.31,sun.z);
  let directLight = saturnTransmission(q,sunlight*uFrame.saturnAxes,0.);
  let glow = pow(sat(dot(rd,sunlight)),9.);
  let rim = exp(-abs(ray.z+sqrt(max(0.,2.*h/saturnRadius)))*4.6);
  let ambient = vec3f(.096,.066,.058)+vec3f(.31,.206,.127)*rim;
  let dusk = vec3f(1.,.61,.26)*glow*(.16+.61*rim);
  let light = .14+1.12*day;
  let haze = (ambient+dusk)*light;
  // The rings pass stores log distance in alpha. Keep the real intersections
  // and gaps, including the changing arc when the pilot looks away.
  let rings = 1.-step(.999,bg.a);
  let window = smoothstep(-.035,.16,ray.z)*(1.-smoothstep(9.,23.,-h));
  var sky = haze+window*bg.rgb*mix(.46,1.24,rings)*vec3f(1.,.87,.68);
  let deep = smoothstep(16.,111.,-h);
  sky = mix(sky,vec3f(.068,.035,.024),deep);
  let crest = 1.;
  let first = max(0.,(h-crest)/max(.001,-ray.z));
  if(h>crest && (ray.z>=0. || first>1350.)){return sky;}
  let start = vec3f(saturnWeather(q*saturnRadius),h);
  let dir = vec3f(dot(rd*uFrame.saturnAxes,vec3f(.523,0.,-.852))*.84,
    dot(rd,pole)*1.22,ray.z);
  let incident = normalize(vec3f(sun.xy,max(.19,sun.z)));
  let steps = select(26,42,uFrame.detail>0);
  let jitter = fract(52.982*fract(dot(fragCoord.xy,vec2f(.06711056,.00583715))));
  let span = mix(85.,245.,smoothstep(4.,83.,h));
  let scale = span/f32(steps);
  var dist = first;
  var trans = 1.;
  var radiance = vec3f(0.);
  for(var i=0;i<42;i++){
    if(i>=steps || trans<.012){break;}
    let u = (f32(i)+.5)/f32(steps);
    let stride = scale*(.13+2.61*u*u);
    let t = dist+stride*(.24+.52*jitter);
    dist += stride;
    let p = start+dir*t+vec3f(0.,0.,(1.-ray.z*ray.z)*t*t/(2.*saturnRadius));
    if(p.z>crest && ray.z>=0.){break;}
    let d = saturnMist(p,stride);
    if(d<.001){continue;}
    let opacity = 1.-exp(-d*stride*1.32);
    let shade = saturnMist(p+incident*2.6,-1.)*2.4+saturnMist(p+incident*9.,-1.)*3.5;
    let thin = exp(-d*3.9);
    let sunlit = exp(-shade)*(.37+.83*thin)*(.5+.5*directLight);
    let warm = vec3f(1.,.685,.348)*sunlit*(1.04+1.17*glow);
    let base = mix(vec3f(.155,.106,.099),vec3f(.45,.287,.157),thin);
    let beam = exp(min(0.,(p.z+16.)*.043));
    let crestUV = p*vec3f(.47,1.47,1.11);
    let tuft = noise(crestUV+vec3f(d*1.3))-.5;
    let fibre = noise(crestUV.yzx*2.77+vec3f(tuft*1.55))-.5;
    let relief = (tuft+.53*fibre)*(1.-smoothstep(48.,179.,t));
    let fringe = vec3f(1.,.82,.58)*max(0.,relief)*thin*1.46;
    var col = light*((base+warm)*(1.+.91*relief)+fringe)*(.12+.88*beam);
    col += vec3f(1.,.63,.32)*uFrame.lightning.z*(.054+.19*thin);
    col = mix(col,sky,1.-exp(-t*.0046));
    radiance += trans*opacity*col;
    trans *= 1.-opacity;
  }
  // Slant-lit strands rush past the window as the deeper belt takes over.
  let below = smoothstep(9.,24.,-h)*(1.-smoothstep(47.,104.,-h));
  let lane = vec3f(ray.x*1.6+ray.z,ray.y*5.6+ray.z*7.3+.16*h,uFrame.time*.33);
  let plume = noise(lane);
  let filament = noise(lane*3.8+vec3f(plume*1.5));
  let shafts = smoothstep(.26,.82,plume*.72+filament*.28)*(.31+.69*sat(.48+ray.z));
  radiance += vec3f(.41,.216,.084)*below*shafts*(light+uFrame.lightning.z);
  return (radiance+trans*sky)*(1.-smoothstep(.81,1.,uFrame.fall));
}
