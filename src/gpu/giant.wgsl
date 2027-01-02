// Convective columns share a lower shelf but rise to different heights.
// Coarse light samples omit erosion, so the silvery sunlit edges stay soft.
fn cloudDensity(p: vec3f, spacing: f32) -> f32 {
  let h: f32 = p.z;
  if(h>=101.){
    return 0.;
  }
  var shelf: f32 = 0.;
  if(h>-12.){
    let tops: f32 = smoothstep(.37,.83,cloudBanks(p.xy));
    let top: f32 = 12. + 66.*tops;
    shelf = min(.68,(top - h)*.026);
    if(h>top + 52.){
      return 0.;
    }
  }
  var q: vec3f = vec3f(p.xy*.041,h*.055);
  let parts1 = vec2f(.45,-.26)*sin(h*.077 + uFrame.time*.13);
  q.x += parts1.x;
  q.y += parts1.y;
  if(uFrame.nearID==6){
    let parts2 = vec2f(.026*h,.66*sin(.087*h + q.x*.6));
    q.x += parts2.x;
    q.y += parts2.y;
  }
  let mass: f32 = noise(q)*.56 + noise(q.zxy*2.16 + vec3f(5.3))*.29 + noise(q.yzx*4.7 + vec3f(7.1))*.15;
  var d: f32 = shelf*.32 + mass - .54;
  d -= .183*(1. - smoothstep(7.,38.,h));
  if(h<12.){
    let lower: f32 = max(.66 - abs(h - 1.)/29.,1. - abs(h + 34.)/25.);
    let banks: f32 = .5 + .5*cos((h + 76.)*.112);
    let profile: f32 = mix(.61 + .37*banks,lower,smoothstep(-64.,-39.,h));
    d = mix(mass - .825 + .382*profile,d,smoothstep(-12.,12.,h));
  }
  // Bound each positive erosion term at this step size. At long
  // strides most of the high-frequency contribution is filtered out.
  if(spacing>0.){
    var gain: f32 = .148*.34/(1. + spacing*.23) + .154*.21*(1. - smoothstep(.5,4.,spacing));
    if(uFrame.detail>0){
      gain += .0225*(1. - smoothstep(.4,2.,spacing));
    }
    if(d + gain<0.){
      return 0.;
    }
    // Suppress frequencies finer than the segment being integrated. The
    // close-up curls survive, isolated bright pixels on distant banks don't.
    let erosion: f32 = abs(noise(q*7.8) - .47);
    d += (.148 - erosion)*.34/(1. + spacing*.23);
    if(spacing<4.){
      d += (.154 - abs(noise(q.yzx*18.) - .51))*.21*(1. - smoothstep(.5,4.,spacing));
    }
    if((uFrame.detail>0 && spacing<2.)){
      d += (noise(q.zxy*40.) - .5)*.045*(1. - smoothstep(.4,2.,spacing));
    }
  }
  return max(d,0.)*smoothstep(-.03,.13,d)*(1. - smoothstep(84.,101.,h));
}

// Wind fields on the ice giants use all three coordinates at the poles.
fn giantSample(field: vec3f, z: f32, spacing: f32, front: f32) -> f32 {
  if(uFrame.nearID==7){
    return polarDensity(field,z,spacing,front);
  }
  if(uFrame.nearID==8){
    return methaneDensity(field,z,spacing,front);
  }
  return cloudDensity(vec3f(field.xy,z),spacing);
}

fn boltPath(x0: f32, seed: f32) -> f32 {
  var u: f32 = sat(x0);
  var wiggle: f32 = 0.;
  var gain: f32 = .17;
  for(var i=0; i<7; i++){
    var x: f32 = u*4.;
    wiggle += gain*(mix(hash(vec2f(floor(x),seed)),hash(vec2f(floor(x) + 1.,seed)),fract(x)) - .5);
    gain *= .592;
    u *= 2.;
  }
  return wiggle;
}

fn dischargeBranch(p: vec2f, seed: f32, thickness: f32) -> f32 {
  var d: f32 = abs(p.y - boltPath(p.x,seed));
  let w: f32 = thickness*(1.15 - .63*sat(p.x));
  return (2.25*exp(-d/w) + .33*exp(-d*92.))*smoothstep(-.004,.005,p.x)*(1. - smoothstep(.82,1.,p.x));
}

fn giantClouds(backdrop: vec3f, rd: vec3f, sunlight: vec3f) -> vec3f {
  let saturn: bool = uFrame.nearID==6;
  let uranus: bool = uFrame.nearID==7;
  let neptune: bool = uFrame.nearID==8;
  let radius: f32 = select(select(select(69911.,58232.,saturn),neptuneRadius,neptune),uranusRadius,uranus);
  let axis: vec3f = -normalize(uFrame.center[uFrame.nearID]);
  let h: f32 = uFrame.alt - uFrame.depthKm;
  let vertical: vec3f = select(axis,saturnNormal(axis),saturn);
  let down: f32 = -dot(rd,vertical);
  var day: f32 = .035 + .965*smoothstep(-.12,.55,dot(vertical,sunlight));
  let axes: mat3x3f = chooseAxes(chooseAxes(chooseAxes(uFrame.jupiterAxes,uFrame.saturnAxes,saturn),uFrame.neptuneAxes,neptune),uFrame.uranusAxes,uranus);
  var q: vec3f = axis*axes;
  if(uranus){
    day *= uranusTransmission(q,sunlight*axes);
  }
  if(saturn){
    day *= mix(.39,1.,saturnTransmission(q,sunlight*axes,0.));
  }
  let red: f32 = select(0.,1. - smoothstep(.66,1.14,length(spotPosition(q))),q.z>0.);
  var sand: vec3f = select(select(mix(vec3f(1.,.887,.765),vec3f(1.,.55,.307),red),vec3f(1.,.789,.465),saturn),vec3f(.212,.509,.805),neptune);
  if(uranus){
    sand = mix(vec3f(.196,.554,.627),vec3f(.55,.738,.725),smoothstep(.78,.97,q.y));
  }
  // Optical thickness grows along slant paths first. Far terrain and stars
  // vanish in the same air mass, before crossing the reference sphere.
  let high: f32 = smoothstep(-44.,90.,h);
  let tangentCos: f32 = sqrt(max(0.,2.*h/radius));
  let slant: f32 = 1./sqrt(.008 + pow(abs(down - tangentCos),2.));
  var tau: f32 = .71*exp(clamp((125. - h)*.018,-12.,3.))*slant;
  tau += 3.5*exp(-abs(down - tangentCos)*21.)*(1. - smoothstep(120.,400.,h));
  let twilight: f32 = pow(sat(dot(rd,sunlight)*.5 + .5),4.);
  var veil: vec3f = mix(sand*.46,vec3f(1.08,.763,.544),high*.65 + twilight*.32);
  if(neptune){
    veil = mix(vec3f(.065,.252,.497),vec3f(.654,.881,1.025),high*.61 + twilight*.35);
  }
  if(saturn){
    veil = mix(sand*.56,vec3f(1.04,.86,.62),high*.58 + twilight*.39);
  }
  if(uranus){
    veil = mix(vec3f(.036,.22,.242),vec3f(.702,.944,.928),high*.63 + twilight*.33);
  }
  veil *= day*(.36 + .64*exp(-abs(down - tangentCos)*3.));
  var abyss: vec3f = vec3f(.014,.023,.046) + sand*day*.18*exp(min(0.,h*.037));
  if(neptune){
    abyss = vec3f(.002,.008,.023) + vec3f(.036,.194,.424)*day*exp(min(0.,h*.044));
  }
  if(uranus){
    abyss = vec3f(.003,.011,.014) + vec3f(.047,.238,.245)*day*exp(min(0.,h*.037));
  }
  let air: vec3f = mix(abyss,veil,smoothstep(-27.,42.,h));
  var distant: vec3f = mix(air,backdrop,exp(-tau)*smoothstep(45.,96.,h));
  // Intersect the actual top of the shell. Rationalise the root to avoid
  // subtracting two nearly equal distances just above the cloud tops.
  let ceiling: f32 = 103.;
  var enter: f32 = 0.;
  if(h>ceiling){
    let tangent: f32 = (h - ceiling)/(radius + h);
    let discr: f32 = down*down - tangent*(2. - tangent);
    if((down<=0. || discr<=0.)){
      return distant;
    }
    enter = (h - ceiling)*(2. - tangent)/(down + sqrt(discr));
    if(enter>1250.){
      return distant;
    }
  }
  let pole: vec3f = select(select(select(uFrame.jupiterAxes*vec3f(0.,.938,-.347),uFrame.saturnAxes[1],saturn),uFrame.neptunePole,neptune),uFrame.uranusAxes[1],uranus);
  var east: vec3f = cross(pole,vertical);
  east = select(normalize(east),axes[0],length(east)<.001);
  let frame: mat3x3f = mat3x3f(east,cross(vertical,east),vertical);
  let ray: vec3f = rd*frame;
  var weatherDir: vec3f = rd*axes;
  var sunRay: vec3f = normalize(sunlight*frame + vec3f(.55,-1.18,-.38));
  if(uranus){
    sunRay = sunlight*frame;
  }
  let front: f32 = select(select(0.,companionCloud(q),neptune),strip(q.y,.819,.959,.049),uranus);
  var shadowOffset: vec3f = select(vec3f(sunRay.xy,0.),normalize(sunlight*axes + vec3f(.12,-.6,.07)),neptune);
  // Advection is a rotation about the pole. Rotate the ray once, keeping
  // both the march and the light probes in the same moving frame.
  if(uranus){
    shadowOffset = polarWeather(sunlight*axes - q*sunRay.z);
    weatherDir = polarWeather(weatherDir);
    q = polarWeather(q);
  }
  var bolt: vec3f = vec3f(0.);
  let pulse: f32 = uFrame.lightning.z*(select(1.,.15,uranus));
  let event: f32 = uFrame.lightning.x;
  let jupiter: bool = uFrame.nearID==5;
  if(pulse>0.){
    bolt = vec3f(16.,5.,uFrame.depthKm - uFrame.lightning.y - 28.);
    let parts3 = vec2f(sin(event*3.7),cos(event*4.88))*11.;
    bolt.x += parts3.x;
    bolt.y += parts3.y;
    if(jupiter){
      // Sweep progressively deeper cells around the eye. In the clearing
      // the full span of the discharge can be seen between the cloud walls.
      bolt = vec3f(38. + 9.*sin(event*2.4),14. + 19.*cos(event*2.8),uFrame.depthKm - uFrame.lightning.y - 26. + 21.*cos((event - 2.)*1.74));
    }
    if(uranus){
      let parts4 = vec2f(0.,13.) + vec2f(sin(event*4.18),cos(event*5.21))*11.;
      bolt.x = parts4.x;
      bolt.y = parts4.y;
    }
    if(neptune){
      let parts5 = vec2f(-13.,16.) + vec2f(sin(event*3.7),cos(event*4.88))*13.;
      bolt.x = parts5.x;
      bolt.y = parts5.y;
    }
  }
  // Distant flashes, attenuated by foreground cloud, keep silhouettes
  // legible in the long pauses between the nearby strokes.
  var distantCell: vec3f = vec3f(32. + 32.*sin(uFrame.time*.61),37.*cos(uFrame.time*.946),-52.);
  if(neptune){
    distantCell = vec3f(-31. + 27.*cos(uFrame.time*.94),35.*sin(uFrame.time*1.02),-46.);
  }
  var glimmer: f32 = .1 + .31*pow(.5 + .5*sin(uFrame.time*3.7 + cos(uFrame.time*1.5)),4.);
  let cavity: f32 = select(0.,smoothstep(2.,28.,uFrame.depthKm),jupiter);
  if(jupiter){
    distantCell = vec3f(39.,-4.,38. + .42*uFrame.depthKm);
    glimmer = mix(glimmer,.61*(1. - smoothstep(19.,133.,uFrame.depthKm)),cavity);
    distant = mix(distant,vec3f(.004,.006,.014) + vec3f(.57,.34,.24)*smoothstep(-.29,.76,ray.z)*glimmer,cavity);
  }
  if(uranus){
    glimmer *= .25;
  }
  let shear: f32 = select(0.,smoothstep(-82.,3.,-h),saturn);
  if(saturn){
    glimmer *= 1. - .95*shear;
    distant = mix(distant,vec3f(.605,.368,.162),shear);
  }
  let farRay: f32 = smoothstep(80.,1250.,enter);
  var lengthKm: f32 = mix(95.,145.,smoothstep(10.,102.,h));
  lengthKm += smoothstep(48.,150.,h)*min(185.,68.*(1./max(.24,down) - 1.));
  let steps: i32 = select(48,27,uFrame.detail==0);
  let stride: f32 = lengthKm/f32(steps);
  let jitter: f32 = .5 + (fract(52.982*fract(dot(fragCoord.xy,vec2f(.06711056,.00583715)))) - .5)*mix(.22,.91,smoothstep(-15.,2.,h));
  var trans: f32 = 1.;
  var boltTrans: f32 = 1.;
  let boltRange: f32 = length(bolt);
  var radiance: vec3f = vec3f(0);
  var electric: vec3f = select(select(vec3f(.45,.63,1.),vec3f(.54,.72,1.),saturn),vec3f(.372,.697,1.26),neptune);
  if(uranus){
    electric = vec3f(.493,.879,.914);
  }
  if(saturn){
    electric = mix(electric,vec3f(1.,.742,.436),shear);
  }
  // Broad forward scattering by small droplets, narrower for ice crystals.
  let cosine: f32 = sat(dot(rd,sunlight));
  let forward: f32 = pow(cosine,select(select(9.,24.,neptune),17.,uranus));
  let halo: f32 = pow(cosine,3.);
  let gas: bool = (jupiter || saturn);
  // Integrate the nearby shadow at the weighted centroid of the 1.4
  // and 4 km probes. The 14 km probe still sees separate cloud banks.
  let nearWeight: f32 = select(6.,8.8,uFrame.detail>0);
  let nearKm: f32 = select(4.,(1.4*2.8 + 4.*6.)/8.8,uFrame.detail>0);
  let lightStep: vec3f = vec3f(shadowOffset.xy,sunRay.z);
  var t: f32 = enter;
  let start: vec3f = q*(radius + h);
  for(var i=0; i<48; i++){
    if((i>=steps || trans<.016)){
      break;
    }
    let stepKm: f32 = stride*mix(.45,1.55,(f32(i) + .5)/f32(steps));
    let distanceKm: f32 = t + stepKm*jitter;
    let local: vec3f = ray*distanceKm;
    let z: f32 = h + local.z + dot(local.xy,local.xy)/(2.*radius);
    let km: vec3f = (start + weatherDir*distanceKm)*(radius/(radius + z));
    t += stepKm;
    if(z>ceiling){
      if(ray.z>0.){
        break;
      }
      continue;
    }
    // A fully open shaft has no extinction or emission. Test the wall
    // before fetching cloud noise. Bound billow in [0,1] for the first test.
    var wallMask: f32 = 1.;
    var billow: f32 = 0.;
    if(cavity>0.){
      let offset: vec2f = vec2f(8.*sin(z*.051),6.*sin(z*.087));
      let wall: f32 = length((local.xy - offset)*vec2f(.51,1.73));
      let rock: f32 = noise(vec3f(local.xy*.054,z*.019));
      let rim: f32 = 35. + 24.*(rock - .5) + 6.*sin(z*.131);
      if((cavity>=1. && wall<=rim - 10.5)){
        continue;
      }
      billow = noise(vec3f(local.xy*.19,z*.082) + vec3f(3.*rock));
      let threshold: f32 = rim + 9.*(billow - .5);
      wallMask = smoothstep(threshold - 6.,threshold + 9.,wall);
      if((cavity>=1. && wallMask==0.)){
        continue;
      }
    }
    var field = km;
    if(jupiter){field = vec3f(jovianWeather(km),0.);}
    else if(saturn){field = vec3f(saturnWeather(km),0.);}
    else if(neptune){field = methaneWeather(km);}
    var d: f32 = giantSample(field,z,stepKm,front);
    if(cavity>0.){
      d = mix(d,(d + .39*max(0.,billow - .41))*wallMask,cavity);
    }
    if(d<=.001){
      continue;
    }
    let extinction: f32 = 1. - exp(-d*stepKm*.41);
    let solar: f32 = day*exp(min(0.,(z - 34.)*.044));
    var shadow: f32 = 0.;
    if(solar>.014){
      if(gas){
        let column: vec3f = vec3f(field.xy,z);
        shadow = cloudDensity(column + lightStep*nearKm,0.)*nearWeight + cloudDensity(column + lightStep*14.,0.)*8.;
      }else{
        shadow = giantSample(field + shadowOffset*4.,z + sunRay.z*4.,0.,front)*6. + giantSample(field + shadowOffset*14.,z + sunRay.z*14.,0.,front)*8.;
        if(uFrame.detail>0){
          shadow += giantSample(field + shadowOffset*1.4,z + sunRay.z*1.4,0.,front)*2.8;
        }
      }
    }
    var ambient: vec3f = mix(vec3f(.018,.024,.041),vec3f(.058,.075,.125),smoothstep(-205.,-44.,z));
    if(neptune){
      ambient = mix(vec3f(.004,.011,.029),vec3f(.061,.136,.237),smoothstep(-126.,72.,z));
    }
    if(uranus){
      ambient = mix(vec3f(.006,.017,.024),vec3f(.073,.159,.176),smoothstep(-157.,58.,z));
    }
    var lit: vec3f = ambient*(.51 + .72*d);
    var ice: vec3f = mix(sand,select(vec3f(1.,.95,.87),vec3f(1.,.948,.786),saturn),smoothstep(24.,85.,z)*.88);
    if(uranus){
      ice = mix(vec3f(.12,.412,.427),vec3f(.897,.981,.951),smoothstep(0.,69.,z));
      lit += solar*(sand*.21 + ice*(.94*exp(-shadow) + .33*exp(-d*9.)));
    }else{
      if(neptune){
        ice = mix(vec3f(.19,.493,.83),vec3f(.935,.989,1.),smoothstep(4.,72.,z));
        lit += solar*(sand*.25 + ice*(1.11*exp(-shadow) + .36*exp(-d*10.)));
      }else{
        lit += solar*(sand*.24 + ice*1.37*exp(-shadow) + vec3f(.31*exp(-d*11.)));
      }
    }
    // Reuse the optical depth to the sun at each march point. Dense
    // cores receive diffuse light from the decks below the shaft.
    let thin: f32 = exp(-d*5.);
    // Light escaping a thin sun-facing edge is cooler on methane ice.
    // Reuse both optical depths, without another density march.
    let crest = thin*(1.-thin)*4.*exp(-1.25*shadow);
    let scattering = select(vec3f(.51,.78,1.),vec3f(1.,.846,.65),gas);
    lit += solar*scattering*crest*(.16+.39*forward);
    lit *= 1.-.16*(1.-thin)*(1.-exp(-shadow));
    let beam: f32 = exp(-1.41*shadow)*(.19*halo + 1.27*forward);
    let bounce: vec3f = mix(sand,ice,.27)*(.21 + .08*halo)*(1. - thin);
    lit += solar*(ice*beam*(.42 + .92*thin) + bounce);
    let back: vec3f = local - distantCell;
    lit += electric*glimmer*1170./vec3f((450. + dot(back,back)))*(1. - smoothstep(-17.,25.,z));
    if(pulse>0.){
      let delta: vec3f = local - bolt;
      let light: f32 = (select(440.,640.,uranus))/(127. + dot(delta,delta));
      lit += electric*pulse*light*(.19 + 1.04*exp(-7.*d));
    }
    if(cavity>0.){
      let litSide: f32 = .18 + .82*exp(-8.*d);
      var fill: vec3f = vec3f(.59,.34,.214)*exp(min(0.,z*.027))*litSide;
      let arc: f32 = select(0.,exp(-.029*length(local - bolt)),pulse>0.);
      let rim: f32 = exp(-.057*abs(local.y + 14.))*exp(-.27*abs(sin(.17*z)));
      fill += electric*(.048 + .29*glimmer + .14*rim + 2.04*pulse*arc)*litSide;
      lit = mix(lit,lit*.64 + fill,cavity);
    }
    if(shear>0.){
      // Gaps between two counter-moving banks admit oblique rays.
      var u: f32 = local.y + .41*local.z;
      let tier: f32 = sin(.25*z + .42*local.x);
      let gap: f32 = noise(vec3f(u*.107,local.x*.12 + tier*.26,uFrame.time*.23));
      let streak: f32 = smoothstep(.28,.78,gap);
      let scatter: vec3f = mix(vec3f(.12,.059,.036),vec3f(1.12,.694,.299),(.13 + .87*streak)*(.63 + .37*tier));
      lit = mix(lit,scatter*(.62 + .64*exp(-d*8.)) + .55*lit,shear);
    }
    let alongPath: f32 = distanceKm - enter;
    let mist: f32 = exp(-alongPath*.004*smoothstep(-30.,80.,z));
    lit = mix(air,lit,mist);
    radiance += lit*trans*extinction;
    trans *= 1. - extinction;
    if(distanceKm<boltRange){
      boltTrans = trans;
    }
  }
  // The flash is behind the near clouds. A filament is visible only through
  // gaps, but its scattered light reaches the cockpit through thicker vapour.
  // At Uranus only diffuse flashes reach the hull through the haze.
  if(((pulse>.008 && !uranus) && !saturn)){
    let forward: vec3f = normalize(bolt);
    let across: vec3f = normalize(cross(forward,vec3f(0.,0.,1.)));
    let facing: f32 = dot(ray,forward);
    if(facing>.48){
      var p: vec2f = vec2f(dot(ray,across),dot(ray,cross(across,forward)))/vec2f(facing);
      p = rot(event*1.43)*p*(select(.74,.46,jupiter)) + vec2f(.5,0.);
      let penumbra: f32 = smoothstep(.48,.68,facing);
      if(jupiter){
        radiance += electric*pulse*penumbra*boltTrans*.37*exp(-abs(p.y - boltPath(p.x,event))*14.);
      }
      var line: f32 = dischargeBranch(p,event,.0025);
      for(var i=1; i<=4; i++){
        var u: f32 = f32(i)*.163;
        let joint: vec2f = vec2f(u,boltPath(u,event));
        let seed: f32 = event + f32(i)*18.;
        let a: f32 = select(-.65,.84,i%2==0);
        var branch: vec2f = rot(a)*(p - joint)*(select(3.4,1.88,i==2));
        branch.y += boltPath(0.,seed);
        line += .53*dischargeBranch(branch,seed,.0025);
      }
      radiance += vec3f(1.68,1.89,2.33)*line*penumbra*pulse*sqrt(boltTrans);
    }
  }
  var result: vec3f = mix(radiance + trans*distant,distant,farRay);
  if((saturn && shear>0.)){
    let angle: f32 = ray.y + .41*ray.z;
    let haze: f32 = noise(vec3f(angle*6.,ray.x*2.,uFrame.time*.19));
    let shafts: f32 = noise(vec3f(angle*29.,ray.x*1.3,uFrame.time*.49));
    let shine: f32 = pow(sat(.52 + .68*ray.y - .32*ray.z),6.);
    result += vec3f(1.,.717,.324)*shear*(.58*haze + .28*shafts)*shine;
    result *= 1. - .86*smoothstep(.76,1.,uFrame.fall);
  }
  return select(result,blowingIce(result,ray,h,day,pulse),neptune);
}
