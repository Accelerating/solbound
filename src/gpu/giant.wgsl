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
      bolt = vec3f(41. + 8.*sin(event*2.4),9. + 14.*cos(event*2.8),
        uFrame.depthKm - uFrame.lightning.y - 23. + 14.*cos((event - 2.)*1.74));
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
  // The guided pass intersects the western side of the rotating vortex.
  let eye = vec2f(-352.,0.);
  let region = select(0.,1.-smoothstep(950.,1800.,length(q.xy*radius-eye)),jupiter && q.z>0.);
  let storm = region>0.;
  let fade = 1.-smoothstep(175.,286.,uFrame.depthKm);
  if(jupiter){
    if(fade<=0.){return vec3f(0.);}
    distantCell = vec3f(65.,-14.,-59.+.21*uFrame.depthKm);
    glimmer = .13 + .11*glimmer;
    let opening = smoothstep(-.38,.5,ray.z);
    var below = vec3f(.002,.003,.009)+vec3f(.69,.351,.168)*opening*day*exp(min(0.,h*.032));
    if(storm && h>0. && h<116. && ray.z>-.08){
      // Thin upper veil above the convective towers. Intersect the high
      // sheet in weather coordinates, fading toward grazing incidence.
      let sheet = (q.xy*radius+weatherDir.xy*(122.-h)/sqrt(.021+ray.z*ray.z))*vec2f(.004,.014);
      let cirrus = fbm(vec3f(sheet+vec2f(.003*uFrame.time,0.),2.7));
      let haze = smoothstep(-.08,.13,ray.z)*smoothstep(0.,49.,h);
      below += vec3f(1.,.69,.44)*day*haze*(.12+.38*smoothstep(.31,.76,cirrus));
    }
    distant = mix(distant,below,region*(1.-smoothstep(40.,116.,h)));
  }
  if(uranus){
    glimmer *= .25;
  }
  let farRay: f32 = smoothstep(80.,1250.,enter);
  var lengthKm: f32 = mix(95.,145.,smoothstep(10.,102.,h));
  lengthKm += smoothstep(48.,150.,h)*min(185.,68.*(1./max(.24,down) - 1.));
  if(storm){
    lengthKm = mix(lengthKm,mix(173.,305.,smoothstep(24.,114.,h)),region);
  }
  let steps: i32 = select(select(48,27,uFrame.detail==0),select(38,25,uFrame.detail==0),storm);
  // In deep methane fog the last visible light is from nearby cells.
  // Gradually widen the sampling interval as the last skylight fades.
  let deep = select(0.,smoothstep(41.,114.,-h),neptune);
  let samples = f32(steps)*mix(1.,.405,deep);
  let stride = lengthKm/samples;
  let jitter: f32 = .5 + (fract(52.982*fract(dot(fragCoord.xy,vec2f(.06711056,.00583715)))) - .5)*mix(.22,.91,smoothstep(-15.,2.,h));
  var trans: f32 = 1.;
  var boltTrans: f32 = 1.;
  let boltRange: f32 = length(bolt);
  var radiance: vec3f = vec3f(0);
  var electric: vec3f = select(select(vec3f(.45,.63,1.),vec3f(.54,.72,1.),saturn),vec3f(.372,.697,1.26),neptune);
  if(uranus){
    electric = vec3f(.493,.879,.914);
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
    if(i>=steps || trans<.016 || t>=enter+lengthKm){
      break;
    }
    let stepKm = min(enter+lengthKm-t,stride*mix(.45,1.55,(f32(i)+.5)/samples));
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
    var field = km;
    var d = 0.;
    if(storm){
      field = vec3f(km.xy-eye,z);
      d = stormDensity(field,stepKm);
      if(region<1.){
        d = mix(cloudDensity(vec3f(jovianWeather(km),z),stepKm),d,region);
      }
    }else{
      if(jupiter){field = vec3f(jovianWeather(km),0.);}
      else if(saturn){field = vec3f(saturnWeather(km),0.);}
      else if(neptune){field = methaneWeather(km);}
      d = giantSample(field,z,stepKm,front);
    }
    if(d<=.001){
      continue;
    }
    let extinction: f32 = 1. - exp(-d*stepKm*.41);
    var solar: f32 = day*exp(min(0.,(z - 34.)*.044));
    if(storm){solar = mix(solar,day*exp(min(0.,(z - 39.)*.038)),region);}
    var shadow: f32 = 0.;
    if(solar>.014){
      if(storm){
        // One nearby probe resolves the rim. Distant banks only need
        // their broad profile, without the fine-scale erosion.
        shadow = stormDensity(field+lightStep*nearKm,0.)*nearWeight +
          stormDensity(field+lightStep*16.,-1.)*9.;
        if(region<1.){
          let column = vec3f(jovianWeather(km),z);
          let shelf = cloudDensity(column + lightStep*nearKm,0.)*nearWeight + cloudDensity(column + lightStep*14.,0.)*8.;
          shadow = mix(shelf,shadow,region);
        }
      }else if(gas){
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
    if(storm){
      let cap = smoothstep(20.,64.,z+11.*d);
      let ochre = mix(vec3f(.59,.109,.034),vec3f(1.,.46,.15),smoothstep(-14.,41.,z));
      let base = lit + solar*(sand*.24 + ice*1.37*exp(-shadow) + vec3f(.31*exp(-d*11.)));
      ice = mix(ice,mix(ochre,vec3f(1.,.931,.771),cap),region);
      lit = mix(base,ambient*.16 + solar*(ochre*.115 + ice*(1.79*exp(-shadow)+.16*exp(-9.*d))),region);
    }else if(uranus){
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
    if(storm){
      // Warm skylight grazes the lip. Only indirect blue light reaches
      // the underside, scattered from more distant storm cells.
      let outside = lit;
      let grazed = exp(-9.*d);
      let side = exp(-abs(field.y+22.)*.049);
      lit += vec3f(.85,.28,.088)*exp(min(0.,z*.026))*(.049+.59*grazed)*day;
      lit += electric*(.04+.31*side)*grazed*(1.-smoothstep(-70.,12.,z));
      if(pulse>0.){
        let channel = local-bolt;
        lit += electric*pulse*(.105+3.1*grazed)*exp(-.027*length(channel));
      }
      // Dense knots cast a close shadow over the finer filaments.
      let crestLight = exp(-shadow*.42);
      let fringe = noise(field*.83+vec3f(1.7*d));
      lit = mix(outside,lit*(.55+.21*crestLight+.62*fringe),region);
    }
    let alongPath: f32 = distanceKm - enter;
    let mist: f32 = exp(-alongPath*.004*smoothstep(-30.,80.,z));
    if(storm){
      lit = mix(mix(air,lit,mist),mix(vec3f(.67,.307,.136)*solar,lit,sqrt(mist)),region);
    }else{
      lit = mix(air,lit,mist);
    }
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
      var line: f32 = dischargeBranch(p,event,select(.0025,.00135,jupiter));
      for(var i=1; i<=4; i++){
        var u: f32 = f32(i)*.163;
        let joint: vec2f = vec2f(u,boltPath(u,event));
        let seed: f32 = event + f32(i)*18.;
        let a: f32 = select(-.65,.84,i%2==0)+select(0.,.53*(hash(vec2f(seed,1.))-.5),jupiter);
        var branch: vec2f = rot(a)*(p - joint)*(select(3.4,1.88,i==2));
        branch.y += boltPath(0.,seed);
        line += .53*dischargeBranch(branch,seed,select(.0025,.00167,jupiter));
        if(jupiter && branch.x>-.1 && branch.x<1. && abs(branch.y)<.46){
          let fork = .22+.35*hash(vec2f(seed,2.));
          let origin = vec2f(fork,boltPath(fork,seed));
          var twig = rot(-a*.94)*(branch-origin)*1.97;
          twig.y += boltPath(0.,seed+5.);
          line += .29*dischargeBranch(twig,seed+5.,.0021);
        }
      }
      radiance += vec3f(1.68,1.89,2.33)*line*penumbra*pulse*sqrt(boltTrans);
    }
  }
  var result: vec3f = mix(radiance + trans*distant,distant,farRay);
  if(jupiter){return result*fade*fade;}
  if(neptune){
    // Wind-driven layers below the ice shelf are visible between flashes.
    let band = ray.y*4.7+ray.z*7.2-.063*h;
    let wind = vec3f(ray.x*1.7+uFrame.time*1.61,band,.29*uFrame.time);
    let billow = noise(wind);
    let spray = noise(wind*vec3f(3.6,4.7,1.9)+vec3f(billow*2.9));
    let light = smoothstep(8.,52.,-h)*(1.-smoothstep(144.,213.,-h));
    let frontLight = smoothstep(.18,.85,billow*.68+.32*spray);
    result += vec3f(.105,.268,.535)*light*frontLight*(.46+.51*ray.z+.79*pulse);
    return blowingIce(result,ray,h,day,pulse);
  }
  return result;
}
