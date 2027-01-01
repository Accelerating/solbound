// Convective columns share a lower shelf but rise to different heights.
// Coarse light samples omit erosion, so the silvery sunlit edges stay soft.
float cloudDensity(vec3 p,float spacing){
  float h=p.z;
  if(h>=101.)return 0.;
  float shelf=0.;
  if(h>-12.){
    float tops=smoothstep(.37,.83,cloudBanks(p.xy));
    float top=12.+66.*tops;
    shelf=min(.68,(top-h)*.026);
    if(h>top+52.)return 0.;
  }
  vec3 q=vec3(p.xy*.041,h*.055);
  q.xy+=vec2(.45,-.26)*sin(h*.077+time*.13);
  if(nearID==6)q.xy+=vec2(.026*h,.66*sin(.087*h+q.x*.6));
  float mass=noise(q)*.56+noise(q.zxy*2.16+5.3)*.29+noise(q.yzx*4.7+7.1)*.15;
  float d=shelf*.32+mass-.54;
  d-=.183*(1.-smoothstep(7.,38.,h));
  if(h<12.){
    float lower=max(.66-abs(h-1.)/29.,1.-abs(h+34.)/25.);
    float banks=.5+.5*cos((h+76.)*.112);
    float profile=mix(.61+.37*banks,lower,smoothstep(-64.,-39.,h));
    d=mix(mass-.825+.382*profile,d,smoothstep(-12.,12.,h));
  }
  // Bound each positive erosion term at this step size. At long
  // strides most of the high-frequency contribution is filtered out.
  if(spacing>0.){
    float gain=.148*.34/(1.+spacing*.23)+.154*.21*(1.-smoothstep(.5,4.,spacing));
    if(detail>0)gain+=.0225*(1.-smoothstep(.4,2.,spacing));
    if(d+gain<0.)return 0.;
    // Suppress frequencies finer than the segment being integrated. The
    // close-up curls survive, isolated bright pixels on distant banks don't.
    float erosion=abs(noise(q*7.8)-.47);
    d+=(.148-erosion)*.34/(1.+spacing*.23);
    if(spacing<4.){
      d+=(.154-abs(noise(q.yzx*18.)-.51))*.21*(1.-smoothstep(.5,4.,spacing));
    }
    if(detail>0&&spacing<2.)d+=(noise(q.zxy*40.)-.5)*.045*(1.-smoothstep(.4,2.,spacing));
  }
  return max(d,0.)*smoothstep(-.03,.13,d)*(1.-smoothstep(84.,101.,h));
}

// Wind fields on the ice giants use all three coordinates at the poles.
float giantSample(vec3 field,float z,float spacing,float front){
  if(nearID==7)return polarDensity(field,z,spacing,front);
  if(nearID==8)return methaneDensity(field,z,spacing,front);
  return cloudDensity(vec3(field.xy,z),spacing);
}

float boltPath(float x0,float seed){
  float u=sat(x0);
  float wiggle=0.,gain=.17;
  for(int i=0;i<7;i++){
    float x=u*4.;
    wiggle+=gain*(mix(hash(vec2(floor(x),seed)),hash(vec2(floor(x)+1.,seed)),fract(x))-.5);
    gain*=.592;u*=2.;
  }
  return wiggle;
}
float dischargeBranch(vec2 p,float seed,float thickness){
  float d=abs(p.y-boltPath(p.x,seed));
  float w=thickness*(1.15-.63*sat(p.x));
  return (2.25*exp(-d/w)+.33*exp(-d*92.))*smoothstep(-.004,.005,p.x)*(1.-smoothstep(.82,1.,p.x));
}

vec3 giantClouds(vec3 backdrop,vec3 rd,vec3 sunlight){
  bool saturn=nearID==6,uranus=nearID==7,neptune=nearID==8;
  float radius=uranus?uranusRadius:neptune?neptuneRadius:saturn?58232.:69911.;
  vec3 axis=-normalize(center[nearID]);
  float h=alt-depthKm;
  vec3 vertical=saturn?saturnNormal(axis):axis;
  float down=-dot(rd,vertical);
  float day=.035+.965*smoothstep(-.12,.55,dot(vertical,sunlight));
  mat3 axes=uranus?uranusAxes:neptune?neptuneAxes:saturn?saturnAxes:jupiterAxes;
  vec3 q=axis*axes;
  if(uranus)day*=uranusTransmission(q,sunlight*axes);
  if(saturn)day*=mix(.39,1.,saturnTransmission(q,sunlight*axes,0.));
  float red=q.z>0.?1.-smoothstep(.66,1.14,length(spotPosition(q))):0.;
  vec3 sand=neptune?vec3(.212,.509,.805):saturn?vec3(1.,.789,.465):mix(vec3(1.,.887,.765),vec3(1.,.55,.307),red);
  if(uranus)sand=mix(vec3(.196,.554,.627),vec3(.55,.738,.725),smoothstep(.78,.97,q.y));
  // Optical thickness grows along slant paths first. Far terrain and stars
  // vanish in the same air mass, before crossing the reference sphere.
  float high=smoothstep(-44.,90.,h);
  float tangentCos=sqrt(max(0.,2.*h/radius));
  float slant=1./sqrt(.008+pow(abs(down-tangentCos),2.));
  float tau=.71*exp(clamp((125.-h)*.018,-12.,3.))*slant;
  tau+=3.5*exp(-abs(down-tangentCos)*21.)*(1.-smoothstep(120.,400.,h));
  float twilight=pow(sat(dot(rd,sunlight)*.5+.5),4.);
  vec3 veil=mix(sand*.46,vec3(1.08,.763,.544),high*.65+twilight*.32);
  if(neptune)veil=mix(vec3(.065,.252,.497),vec3(.654,.881,1.025),high*.61+twilight*.35);
  if(saturn)veil=mix(sand*.56,vec3(1.04,.86,.62),high*.58+twilight*.39);
  if(uranus)veil=mix(vec3(.036,.22,.242),vec3(.702,.944,.928),high*.63+twilight*.33);
  veil*=day*(.36+.64*exp(-abs(down-tangentCos)*3.));
  vec3 abyss=vec3(.014,.023,.046)+sand*day*.18*exp(min(0.,h*.037));
  if(neptune)abyss=vec3(.002,.008,.023)+vec3(.036,.194,.424)*day*exp(min(0.,h*.044));
  if(uranus)abyss=vec3(.003,.011,.014)+vec3(.047,.238,.245)*day*exp(min(0.,h*.037));
  vec3 air=mix(abyss,veil,smoothstep(-27.,42.,h));
  vec3 distant=mix(air,backdrop,exp(-tau)*smoothstep(45.,96.,h));
  // Intersect the actual top of the shell. Rationalise the root to avoid
  // subtracting two nearly equal distances just above the cloud tops.
  const float ceiling=103.;
  float enter=0.;
  if(h>ceiling){
    float tangent=(h-ceiling)/(radius+h);
    float discr=down*down-tangent*(2.-tangent);
    if(down<=0.||discr<=0.)return distant;
    enter=(h-ceiling)*(2.-tangent)/(down+sqrt(discr));
    if(enter>1250.)return distant;
  }
  vec3 pole=uranus?uranusAxes[1]:neptune?neptunePole:saturn?saturnAxes[1]:jupiterAxes*vec3(0.,.938,-.347);
  vec3 east=cross(pole,vertical);
  east=length(east)<.001?axes[0]:normalize(east);
  mat3 frame=mat3(east,cross(vertical,east),vertical);
  vec3 ray=rd*frame;
  vec3 weatherDir=rd*axes;
  vec3 sunRay=normalize(sunlight*frame+vec3(.55,-1.18,-.38));
  if(uranus)sunRay=sunlight*frame;
  float front=uranus?strip(q.y,.819,.959,.049):neptune?companionCloud(q):0.;
  vec3 shadowOffset=neptune?normalize(sunlight*axes+vec3(.12,-.6,.07)):vec3(sunRay.xy,0.);
  // Advection is a rotation about the pole. Rotate the ray once, keeping
  // both the march and the light probes in the same moving frame.
  if(uranus){
    shadowOffset=polarWeather(sunlight*axes-q*sunRay.z);
    weatherDir=polarWeather(weatherDir);
    q=polarWeather(q);
  }
  vec3 bolt=vec3(0.);
  float pulse=lightning.z*(uranus?.15:1.);
  float event=lightning.x;
  bool jupiter=nearID==5;
  if(pulse>0.){
    bolt=vec3(16.,5.,depthKm-lightning.y-28.);
    bolt.xy+=vec2(sin(event*3.7),cos(event*4.88))*11.;
    if(jupiter){
      // Sweep progressively deeper cells around the eye. In the clearing
      // the full span of the discharge can be seen between the cloud walls.
      bolt=vec3(38.+9.*sin(event*2.4),14.+19.*cos(event*2.8),
                depthKm-lightning.y-26.+21.*cos((event-2.)*1.74));
    }
    if(uranus)bolt.xy=vec2(0.,13.)+vec2(sin(event*4.18),cos(event*5.21))*11.;
    if(neptune)bolt.xy=vec2(-13.,16.)+vec2(sin(event*3.7),cos(event*4.88))*13.;
  }
  // Distant flashes, attenuated by foreground cloud, keep silhouettes
  // legible in the long pauses between the nearby strokes.
  vec3 distantCell=vec3(32.+32.*sin(time*.61),37.*cos(time*.946),-52.);
  if(neptune)distantCell=vec3(-31.+27.*cos(time*.94),35.*sin(time*1.02),-46.);
  float glimmer=.1+.31*pow(.5+.5*sin(time*3.7+cos(time*1.5)),4.);
  float cavity=jupiter?smoothstep(2.,28.,depthKm):0.;
  if(jupiter){
    distantCell=vec3(39.,-4.,38.+.42*depthKm);
    glimmer=mix(glimmer,.61*(1.-smoothstep(19.,133.,depthKm)),cavity);
    distant=mix(distant,vec3(.004,.006,.014)+vec3(.57,.34,.24)*smoothstep(-.29,.76,ray.z)*glimmer,cavity);
  }
  if(uranus)glimmer*=.25;
  float shear=saturn?smoothstep(-82.,3.,-h):0.;
  if(saturn){
    glimmer*=1.-.95*shear;
    distant=mix(distant,vec3(.605,.368,.162),shear);
  }
  float farRay=smoothstep(80.,1250.,enter);
  float lengthKm=mix(95.,145.,smoothstep(10.,102.,h));
  lengthKm+=smoothstep(48.,150.,h)*min(185.,68.*(1./max(.24,down)-1.));
  int steps=detail==0?27:48;
  float stride=lengthKm/float(steps);
  float jitter=.5+(fract(52.982*fract(dot(gl_FragCoord.xy,vec2(.06711056,.00583715))))-.5)
                    *mix(.22,.91,smoothstep(-15.,2.,h));
  float trans=1.,boltTrans=1.,boltRange=length(bolt);
  vec3 radiance=vec3(0);
  vec3 electric=neptune?vec3(.372,.697,1.26):saturn?vec3(.54,.72,1.):vec3(.45,.63,1.);
  if(uranus)electric=vec3(.493,.879,.914);
  if(saturn)electric=mix(electric,vec3(1.,.742,.436),shear);
  // Broad forward scattering by small droplets, narrower for ice crystals.
  float cosine=sat(dot(rd,sunlight));
  float forward=pow(cosine,uranus?17.:neptune?24.:9.);
  float halo=pow(cosine,3.);
  bool gas=jupiter||saturn;
  // Integrate the nearby shadow at the weighted centroid of the 1.4
  // and 4 km probes. The 14 km probe still sees separate cloud banks.
  float nearWeight=detail>0?8.8:6.;
  float nearKm=detail>0?(1.4*2.8+4.*6.)/8.8:4.;
  vec3 lightStep=vec3(shadowOffset.xy,sunRay.z);
  float t=enter;
  vec3 start=q*(radius+h);
  for(int i=0;i<48;i++){
    if(i>=steps||trans<.016)break;
    float stepKm=stride*mix(.45,1.55,(float(i)+.5)/float(steps));
    float distanceKm=t+stepKm*jitter;
    vec3 local=ray*distanceKm;
    float z=h+local.z+dot(local.xy,local.xy)/(2.*radius);
    vec3 km=(start+weatherDir*distanceKm)*(radius/(radius+z));
    t+=stepKm;
    if(z>ceiling){if(ray.z>0.)break;continue;}
    // A fully open shaft has no extinction or emission. Test the wall
    // before fetching cloud noise. Bound billow in [0,1] for the first test.
    float wallMask=1.,billow=0.;
    if(cavity>0.){
      vec2 offset=vec2(8.*sin(z*.051),6.*sin(z*.087));
      float wall=length((local.xy-offset)*vec2(.51,1.73));
      float rock=noise(vec3(local.xy*.054,z*.019));
      float rim=35.+24.*(rock-.5)+6.*sin(z*.131);
      if(cavity>=1.&&wall<=rim-10.5)continue;
      billow=noise(vec3(local.xy*.19,z*.082)+3.*rock);
      float threshold=rim+9.*(billow-.5);
      wallMask=smoothstep(threshold-6.,threshold+9.,wall);
      if(cavity>=1.&&wallMask==0.)continue;
    }
    vec3 field=uranus?km:neptune?methaneWeather(km):vec3(saturn?saturnWeather(km):jovianWeather(km),0.);
    float d=giantSample(field,z,stepKm,front);
    if(cavity>0.)d=mix(d,(d+.39*max(0.,billow-.41))*wallMask,cavity);
    if(d<=.001)continue;
    float extinction=1.-exp(-d*stepKm*.41);
    float solar=day*exp(min(0.,(z-34.)*.044));
    float shadow=0.;
    if(solar>.014){
      if(gas){
        vec3 column=vec3(field.xy,z);
        shadow=cloudDensity(column+lightStep*nearKm,0.)*nearWeight+
               cloudDensity(column+lightStep*14.,0.)*8.;
      }else{
        shadow=giantSample(field+shadowOffset*4.,z+sunRay.z*4.,0.,front)*6.+giantSample(field+shadowOffset*14.,z+sunRay.z*14.,0.,front)*8.;
        if(detail>0)shadow+=giantSample(field+shadowOffset*1.4,z+sunRay.z*1.4,0.,front)*2.8;
      }
    }
    vec3 ambient=mix(vec3(.018,.024,.041),vec3(.058,.075,.125),smoothstep(-205.,-44.,z));
    if(neptune)ambient=mix(vec3(.004,.011,.029),vec3(.061,.136,.237),smoothstep(-126.,72.,z));
    if(uranus)ambient=mix(vec3(.006,.017,.024),vec3(.073,.159,.176),smoothstep(-157.,58.,z));
    vec3 lit=ambient*(.51+.72*d);
    vec3 ice=mix(sand,saturn?vec3(1.,.948,.786):vec3(1.,.95,.87),smoothstep(24.,85.,z)*.88);
    if(uranus){
      ice=mix(vec3(.12,.412,.427),vec3(.897,.981,.951),smoothstep(0.,69.,z));
      lit+=solar*(sand*.21+ice*(.94*exp(-shadow)+.33*exp(-d*9.)));
    }else if(neptune){
      ice=mix(vec3(.19,.493,.83),vec3(.935,.989,1.),smoothstep(4.,72.,z));
      lit+=solar*(sand*.25+ice*(1.11*exp(-shadow)+.36*exp(-d*10.)));
    }else lit+=solar*(sand*.24+ice*1.37*exp(-shadow)+.31*exp(-d*11.));
    // Reuse the optical depth to the sun at each march point. Dense
    // cores receive diffuse light from the decks below the shaft.
    float thin=exp(-d*5.);
    float beam=exp(-1.41*shadow)*(.19*halo+1.27*forward);
    vec3 bounce=mix(sand,ice,.27)*(.21+.08*halo)*(1.-thin);
    lit+=solar*(ice*beam*(.42+.92*thin)+bounce);
    vec3 back=local-distantCell;
    lit+=electric*glimmer*1170./(450.+dot(back,back))*(1.-smoothstep(-17.,25.,z));
    if(pulse>0.){
      vec3 delta=local-bolt;
      float light=(uranus?640.:440.)/(127.+dot(delta,delta));
      lit+=electric*pulse*light*(.19+1.04*exp(-7.*d));
    }
    if(cavity>0.){
      float litSide=.18+.82*exp(-8.*d);
      vec3 fill=vec3(.59,.34,.214)*exp(min(0.,z*.027))*litSide;
      float arc=pulse>0.?exp(-.029*length(local-bolt)):0.;
      float rim=exp(-.057*abs(local.y+14.))*exp(-.27*abs(sin(.17*z)));
      fill+=electric*(.048+.29*glimmer+.14*rim+2.04*pulse*arc)*litSide;
      lit=mix(lit,lit*.64+fill,cavity);
    }
    if(shear>0.){
      // Gaps between two counter-moving banks admit oblique rays.
      float u=local.y+.41*local.z;
      float tier=sin(.25*z+.42*local.x);
      float gap=noise(vec3(u*.107,local.x*.12+tier*.26,time*.23));
      float streak=smoothstep(.28,.78,gap);
      vec3 scatter=mix(vec3(.12,.059,.036),vec3(1.12,.694,.299),
        (.13+.87*streak)*(.63+.37*tier));
      lit=mix(lit,scatter*(.62+.64*exp(-d*8.))+.55*lit,shear);
    }
    float alongPath=distanceKm-enter;
    float mist=exp(-alongPath*.004*smoothstep(-30.,80.,z));
    lit=mix(air,lit,mist);
    radiance+=lit*trans*extinction;
    trans*=1.-extinction;
    if(distanceKm<boltRange)boltTrans=trans;
  }
  // The flash is behind the near clouds. A filament is visible only through
  // gaps, but its scattered light reaches the cockpit through thicker vapour.
  // At Uranus only diffuse flashes reach the hull through the haze.
  if(pulse>.008&&!uranus&&!saturn){
    vec3 forward=normalize(bolt);
    vec3 across=normalize(cross(forward,vec3(0.,0.,1.)));
    float facing=dot(ray,forward);
    if(facing>.48){
      vec2 p=vec2(dot(ray,across),dot(ray,cross(across,forward)))/facing;
      p=rot(event*1.43)*p*(jupiter?.46:.74)+vec2(.5,0.);
      float penumbra=smoothstep(.48,.68,facing);
      if(jupiter)radiance+=electric*pulse*penumbra*boltTrans*.37*exp(-abs(p.y-boltPath(p.x,event))*14.);
      float line=dischargeBranch(p,event,.0025);
      for(int i=1;i<=4;i++){
        float u=float(i)*.163;
        vec2 joint=vec2(u,boltPath(u,event));
        float seed=event+float(i)*18.;
        float a=i%2==0?.84:-.65;
        vec2 branch=rot(a)*(p-joint)*(i==2?1.88:3.4);
        branch.y+=boltPath(0.,seed);
        line+=.53*dischargeBranch(branch,seed,.0025);
      }
      radiance+=vec3(1.68,1.89,2.33)*line*penumbra*pulse*sqrt(boltTrans);
    }
  }
  vec3 result=mix(radiance+trans*distant,distant,farRay);
  if(saturn&&shear>0.){
    float angle=ray.y+.41*ray.z;
    float haze=noise(vec3(angle*6.,ray.x*2.,time*.19));
    float shafts=noise(vec3(angle*29.,ray.x*1.3,time*.49));
    float shine=pow(sat(.52+.68*ray.y-.32*ray.z),6.);
    result+=vec3(1.,.717,.324)*shear*(.58*haze+.28*shafts)*shine;
    result*=1.-.86*smoothstep(.76,1.,fall);
  }
  return neptune?blowingIce(result,ray,h,day,pulse):result;
}
