// Distance across the northern eyewall in kilometres. Use the same
// planet-fixed elliptical coordinates as the orbital methane deck.
fn jetColumn(km: vec3f, z: f32) -> vec3f {
  let radius = length(vortexCoord(km/neptuneRadius));
  let across = (radius-.975)*3300.;
  // Fast upper strands shear off the slower, darker wave below.
  let x = km.x + 6.6*uFrame.time+.91*z;
  let warp = noise(vec3f(x*.008,across*.019,km.z*.008))-.5;
  let u = across+warp*42.+7.*sin(.014*x);
  let main = exp(-abs(u)*.014);
  let twin = exp(-abs(u-104.)*.038);
  let jet = main+.58*twin;
  let roll = vec3f(x*.028,u*.077,z*.086);
  let curl = noise(roll+vec3f(1.5*warp));
  let ridge = noise(roll.zxy*2.53+vec3f(curl*1.53));
  let top = -20.+jet*(35.+warp*24.)+14.*curl+7.*ridge;
  return vec3f(top-z,jet,curl+.46*ridge);
}

fn neptuneJet(eye: vec3f, rd: vec3f, sun: vec3f) -> vec3f {
  let dir = rd*uFrame.neptuneAxes;
  let normal = normalize(eye);
  let up = dot(dir,normal);
  let light = sun*uFrame.neptuneAxes;
  let day = smoothstep(-.18,.57,dot(light,normal));
  let h = uFrame.alt-uFrame.depthKm;
  let horizon = sqrt(max(0.,2.*h/neptuneRadius));
  let rim = exp(-abs(up+horizon)*6.1);
  let twilight = vec3f(.023,.105,.277)+vec3f(.17,.293,.369)*rim;
  let sky = (.12+.88*day)*(twilight+vec3f(.24,.37,.54)*pow(sat(dot(sun,rd)),8.));
  let pulse = uFrame.lightning.z;
  let haze = vec3f(.025,.101,.255)+vec3f(.38,.61,1.)*pulse;
  let air = mix(haze,sky,smoothstep(-35.,24.,h));
  // Top and base of the shell. Concentrate samples in the first few
  // kilometres when skimming a wave, then reach the next bank.
  let down = max(.001,-up);
  let drop = max(0.,h-48.)/(neptuneRadius+h);
  let disc = down*down-drop*(2.-drop);
  if(h>48. && (up>=0. || disc<=0.)){return air;}
  let start = (neptuneRadius+h)*drop*(2.-drop)/(down+sqrt(max(0.,disc)));
  let end = min(start+940.,max(start+99.,(h+38.)/down));
  let steps = select(23,36,uFrame.detail>0);
  let jitter = fract(52.982*fract(dot(fragCoord.xy,vec2f(.06711056,.00583715))));
  var trans = 1.;
  var color = vec3f(0.);
  var d = start;
  var weightedDistance = 0.;
  for(var i=0;i<36;i++){
    if(i>=steps || trans<.016){break;}
    let u = (f32(i)+.5)/f32(steps);
    let stride = (end-start)*(.11+2.67*u*u)/f32(steps);
    let t = d+stride*(.28+.44*jitter);
    d += stride;
    let point = eye+dir*t;
    let z = length(point)-neptuneRadius;
    if(z>48.){continue;}
    let km = point*(neptuneRadius/(neptuneRadius+z));
    let bank = jetColumn(km,z);
    if(bank.x< -3.5){continue;}
    let along = vec3f(km.x+6.6*uFrame.time+z,km.y,z);
    let eddy = noise(along*vec3f(.117,.34,.41)+vec3f(bank.z*1.84));
    let fine = noise(along*vec3f(.36,.91,.79)+vec3f(eddy*2.3));
    let tuft = eddy-.5+.47*(fine-.5);
    let mass = max(0.,bank.x+4.4*tuft);
    if(mass<=0.){continue;}
    let alpha = 1.-exp(-min(1.,mass*.098)*stride*.58);
    let thin = exp(-mass*.17);
    let ice = smoothstep(.09,.81,bank.y+.21*tuft);
    let lit = sat(.14+.46*bank.z+.48*tuft+.36*thin);
    let basin = mix(vec3f(.009,.03,.113),vec3f(.052,.174,.406),lit);
    let crest = mix(vec3f(.073,.218,.449),vec3f(1.14,1.29,1.39),lit*lit);
    let cloud = mix(basin,crest,ice)*(.17+.83*day)+vec3f(.36,.57,1.)*pulse*(.18+thin);
    let fog = 1.-exp(-t*.00093);
    color += trans*alpha*mix(cloud,air,fog);
    weightedDistance += trans*alpha*t;
    trans *= 1.-alpha;
  }
  // Anchor the wind streaks to the visible surface. The nearest waves
  // obscure the streaks on the far bank when the pilot looks along the jet.
  var result = color+trans*air;
  if(trans<.99 && h> -12.){
    let t = weightedDistance/(1.-trans);
    let lane = normalize(eye+dir*t)*neptuneRadius;
    let across = (length(vortexCoord(lane/neptuneRadius))-.975)*3300.;
    let x = lane.x+uFrame.time*8.3;
    let uv = vec2f(x*.00079,across*.00133);
    let lod = log2(max(.001,t*2.7*uFrame.fov/uFrame.size.y));
    let curl = textureSampleLevel(jetMap,tiled,uv,lod);
    let plume = textureSampleLevel(jetMap,tiled,uv*3.7+.047*curl.xy,lod+1.88);
    let veil = smoothstep(-12.,20.,h)*(1.-trans)*exp(-t*.0016);
    let white = smoothstep(.41,.85,curl.x+.23*plume.y+.31*curl.z);
    let band = exp(-abs(across)*.009);
    result *= 1.+veil*(.58*(curl.x-.5)+.33*(plume.x-.5));
    result += vec3f(.26,.453,.72)*day*veil*white*(.32+.78*band);
  }
  return blowingIce(result,dir,h,day,pulse);
}
