// Local Y is the spin pole. The equatorial rings and the boundary of the
// summer haze cap use this same frame, even during the bank into descent.
uniform mat3 uranusAxes;
const float uranusRadius=25362.;

// Gaussian approximation to a pixel integrating a narrow ringlet, in km.
// Preserve area at distance. The width floor favours visibility in flight.
float narrowRing(float d,float w,float footprint){
  float inv=inversesqrt(w*w+footprint*footprint);
  return exp(-d*d*inv*inv)*w*inv;
}
float uranusRingDepth(vec2 p,float r,float footprint){
  vec2 dir=p/r;
  float apsis=dot(dir,vec2(.89,-.456));
  float e=r-51149.+402.*apsis;
  float depth=.97*narrowRing(e,104.-56.*apsis,footprint);
  depth+=.26*narrowRing(r-50024.,42.,footprint);
  depth+=.32*narrowRing(r-48300.,71.,footprint);
  depth+=.41*narrowRing(r-47627.,53.,footprint);
  depth+=.18*narrowRing(r-47176.,51.,footprint);
  depth+=.53*narrowRing(r-45661.,67.,footprint);
  depth+=.55*narrowRing(r-44718.,74.,footprint);
  depth+=.28*narrowRing(r-42571.,54.,footprint);
  depth+=.21*narrowRing(r-42234.,57.,footprint);
  depth+=.3*narrowRing(r-41837.,62.,footprint);
  return depth;
}
vec3 uranusRings(vec3 col,vec3 rd,float closest){
  vec3 eye=-center[7]*uranusRadius*uranusAxes;
  vec3 ray=rd*uranusAxes;
  float pixelAngle=2.*fov/size.y;
  vec3 light=normalize(sun-center[7]*uranusRadius)*uranusAxes;
  float phase=pow(sat(dot(ray,light)),7.);
  vec3 tint=vec3(.628,.678,.704)*(.91+phase*.74);
  // A plane intersection alone loses the entire ring system on the frame
  // of the crossing. Resolve the nearest edge as a thin band in elevation.
  float edgeOn=1.-smoothstep(.001,.022,abs(ray.y));
  if(edgeOn>0.&&abs(eye.y)<80.){
    float r=length(eye.xz);
    if(r>45661.&&r<47176.){
      float a=dot(ray.xz,ray.xz),b=dot(eye.xz,ray.xz);
      float delta=b*b-a*(r*r-45661.*45661.);
      float k=(b<0.&&delta>=0.)?(-b-sqrt(delta))/a:
              (-b+sqrt(b*b+a*(47176.*47176.-r*r)))/a;
      if(k<closest){
        float line=narrowRing(eye.y+k*ray.y,1.8,k*pixelAngle*.8);
        col=mix(col,tint,line*.65*edgeOn*(1.-smoothstep(28.,80.,abs(eye.y))));
      }
    }
  }
  if(abs(ray.y)<.00001)return col;
  float k=-eye.y/ray.y;
  if(k<=0.||k>=closest)return col;
  vec2 p=eye.xz+k*ray.xz;
  float r=length(p);
  if(r<31500.||r>109000.)return col;
  float slope=dot(p/r,ray.xz)/ray.y;
  float px=k*pixelAngle*sqrt(1.+slope*slope);
  float width=min(5200.,px*.59);
  vec3 point=vec3(p.x,0.,p.y);
  float lit=dot(point,light)>0.?1.:smoothstep(.975,1.042,length(cross(point,light))/uranusRadius);
  float dense=r<57500.?uranusRingDepth(p,r,width):0.;
  float dust=.063*dustRing(r,39100.,1780.)+.034*dustRing(r,47600.,2600.);
  dust+=.019*dustRing(r,67300.,1850.)+.011*dustRing(r,97700.,4730.);
  if(px<36.&&dense>.002){
    float grain=noise(point*.039)*.65+noise(point*.218)*.35;
    dense*=1.+(grain-.5)*(1.-smoothstep(1.,36.,px));
  }
  float grazing=inversesqrt(.055+abs(ray.y));
  float tau=min(1.,(dense+.63*dust*(1.+phase*5.))*grazing);
  tau*=smoothstep(.6,25.,k)*(1.-smoothstep(4100.,25300.,px));
  // At close range resolve the dark core of a ring inside its dust halo.
  float core=smoothstep(.045,.75,dense)*(1.-smoothstep(26.,170.,px));
  vec3 stone=mix(tint,vec3(.107,.128,.153),core);
  tau=min(1.,tau*(1.+.79*smoothstep(38.,200.,px)));
  return mix(col,stone*(.07+.93*lit),tau);
}
float uranusTransmission(vec3 q,vec3 light){
  if(q.y*light.y>=0.)return 1.;
  vec2 p=(q.xz-q.y*light.xz/light.y)*uranusRadius;
  float r=length(p);
  if(r<38000.||r>54000.)return 1.;
  return 1.-.52*uranusRingDepth(p,r,257.);
}

// Flow follows latitude at low latitudes, then curves around the pole.
// Keep XYZ throughout so the fields remain continuous above the pole.
vec3 polarWeather(vec3 km){
  km.xz=rot(.000069*time)*km.xz;
  return km;
}
float polarBanks(vec3 km){
  vec3 p=km*vec3(.005,.027,.004);
  p.y+=.57*sin(p.x*.9+p.z*.72);
  return .58*noise(p)+.29*noise(p.zxy*2.32+11.)+.13*noise(p.yzx*5.07);
}
float polarDensity(vec3 km,float h,float spacing,float front){
  float shelf=1.;
  if(h>0.){
    float pile=polarBanks(km);
    float roll=smoothstep(.31,.76,pile);
    float cirrus=1.-abs(h-58.-22.*roll)/(6.+front*8.);
    float deck=(16.+36.*roll-h)*.069;
    shelf=max(min(cirrus,(pile-.44)*4.5),min(1.,deck));
    if(shelf<-.95)return 0.;
  }
  vec3 p=km*vec3(.031,.084,.036);
  p.xz+=vec2(.048,-.022)*h;
  p.y+=.093*h+.33*sin(.27*p.z+.12*h);
  float folds=noise(p)*.56+noise(p.zxy*2.21+7.)*.3+noise(p.yzx*4.6)*.14;
  float waves=.52+.43*cos(.138*h+.8*folds);
  float layer=mix(waves,shelf,smoothstep(-13.,13.,h));
  float d=folds-.737+.352*layer;
  if(d>-.12&&spacing>0.){
    d+=(.16-abs(.48-noise(p*8.32)))*.385/(1.+.25*spacing);
    if(spacing<3.&&detail>0)d+=(noise(p.yzx*22.)-.5)*.087*(1.-smoothstep(.45,3.,spacing));
  }
  return max(d,0.)*smoothstep(-.026,.123,d)*(1.-smoothstep(87.,102.,h));
}

vec3 uranusOrbit(vec3 n,vec3 rd,vec3 light){
  vec3 q=n*uranusAxes;
  float mu=sat(dot(n,-rd)),L=dot(n,light);
  float dist=length(center[7]+n)*uranusRadius;
  float px=dist*max(.00091,2.*fov/size.y)/sqrt(max(.095,mu));
  vec3 geo=polarWeather(q);
  vec2 uv=sphereUV(geo);
  float lod=log2(max(1.,px*float(textureSize(map7,0).x)/(2.*PI*uranusRadius)));
  vec3 albedo=textureLod(map7,uv,lod).rgb;
  // Long, low-contrast zones under a milky blue-green methane haze.
  vec3 jet=geo*vec3(9.,48.,9.);
  jet.xz=rot(.084*sin(geo.y*31.)+.47*smoothstep(.81,1.,geo.y))*jet.xz;
  float roll=jetNoise(jet,px/989.);
  float wake=jetNoise(jet.yzx*3.29+roll*2.48,px/290.);
  float lat=q.y+.013*roll+.006*wake;
  float belts=jetNoise(vec3(lat*18.,6.,1.1),px/1330.);
  float lines=jetNoise(vec3(lat*121.,12.,7.),px/306.);
  vec3 c=mix(vec3(.298,.623,.728),vec3(.511,.797,.81),smoothstep(-.85,.65,lat));
  c+=.49*(albedo-vec3(.65,.845,.89));
  c+=vec3(.176,.141,.098)*(belts+lines*.57+.43*roll+.19*wake);
  c+=vec3(.057,.058,.032)*dustRing(lat,.0,.134);
  c-=vec3(.066,.066,.029)*dustRing(abs(lat),.43,.093);
  // Broad summer hood, a darker annular lane and a pearl centre.
  float edge=smoothstep(.787,.875,lat);
  float cap=smoothstep(.885,.962,lat);
  float lane=dustRing(lat,.879,.026);
  c=mix(c,vec3(.742,.866,.84),.63*edge);
  c-=vec3(.214,.164,.125)*lane;
  c=mix(c,vec3(.873,.926,.875),cap*.86);
  c+=vec3(.072,.063,.056)*(dustRing(lat,.918,.009)+.51*dustRing(lat,.999,.004));
  c+=edge*(.17*roll+.13*wake+.088*lines);
  c+=vec3(.061,.049,.031)*dustRing(lat,.853,.006);

  // Detached ice wisps with parallax over the collar. The same footprint
  // filters their streamers and the underlying clouds at orbital range.
  vec3 upper=normalize(n-rd*(sqrt(mu*mu+.00528)-mu))*uranusAxes;
  vec3 km=polarWeather(upper*uranusRadius);
  vec3 veil=km*vec3(.00057,.00491,.00072);
  veil.y+=.77*roll+.28*sin(veil.z*1.37+veil.x*.73);
  float eddy=jetNoise(veil,px/390.);
  float thread=jetNoise(veil*3.76+eddy*2.35,px/176.);
  float band=upper.y+.009*eddy+.004*thread;
  float plume=dustRing(band,.768,.032)*smoothstep(-.18,.26,roll+.37*belts);
  float fronts=dustRing(band,.899,.024)+.62*dustRing(band,.813,.012);
  fronts+=.52*dustRing(band,-.579,.019)+.39*dustRing(band,.326,.012);
  float cover=(.141+.69*fronts+plume)*smoothstep(-.038,.36,eddy+.5*thread+.12*roll);
  // Sparse, long ice clouds at the edge of the polar hood. Resolve them
  // at the same rate as the haze so they never float above a blurry disk.
  float belt=dustRing(band,.828,.014)+.83*dustRing(band,.725,.009)+.66*dustRing(band,-.375,.015);
  float clumps=jetNoise(geo*vec3(5.,20.,5.)+4.1,px/1030.);
  float streak=smoothstep(-.075,.184,eddy+.59*thread+.28*roll);
  cover+=1.16*belt*streak*smoothstep(-.01,.226,clumps)*(1.-smoothstep(89.,322.,px));
  if(px<113.){
    vec3 fray=veil*vec3(5.6,7.8,5.6)+vec3(eddy,thread,wake)*2.36;
    float filaments=jetNoise(fray,px/98.);
    float drift=jetNoise(fray.zxy*.49+filaments*1.22,px/213.);
    float fine=(1.-smoothstep(46.,113.,px))*(.48*drift+.74*filaments+.36*thread);
    cover*=1.+1.26*fine;
    c+=fine*(.099+.058*edge);
  }
  if(px<55.){
    // Match the large clouds traced inside the upper atmosphere. Shading
    // across each ridge follows sunlight, independent of the camera.
    float closeView=1.-smoothstep(4.,55.,px);
    float bank=(polarBanks(km)-.5)*(1.-smoothstep(5.,24.,px));
    vec3 flow=km*vec3(.006,.014,.0053)+1.48*vec3(roll,wake,eddy);
    float fold=jetNoise(flow,px/78.);
    vec3 top=flow*4.73+fold*2.4;
    float ridge=jetNoise(top,px/15.);
    float shadow=jetNoise(top+(light*uranusAxes)*.57,px/15.);
    float curl=jetNoise(top*5.16+ridge*2.63,px/3.8);
    float peak=fold+.55*ridge+.69*bank;
    cover+=closeView*(.55*smoothstep(.066,.49,peak)+.19*curl);
    float sunward=ridge-shadow;
    c*=1.+closeView*(.33*peak+.31*ridge+.65*sunward+.28*curl);
    c-=vec3(.164,.111,.063)*closeView*smoothstep(-.1,.32,shadow-ridge-.24*peak);
  }
  c=mix(c,vec3(.961,1.001,.984),1.-exp(-1.62*max(0.,cover)));
  float dusk=smoothstep(-.151,.206,L);
  float day=pow(.5*(L+sqrt(L*L+.0064)),.54)*smoothstep(-.226,.081,L)*uranusTransmission(q,light*uranusAxes);
  c*=mix(vec3(.025,.037,.052),vec3(.091,.157,.189),dusk)+day*vec3(.881,.851,.83);
  float glow=smoothstep(-.19,.56,L);
  c=mix(c,vec3(.512,.849,.921)*(.025+.834*glow),exp(-mu*5.47)*.84);
  c+=vec3(.394,.775,.883)*exp(-mu*16.)*(.023+.432*glow);
  float polarMist=smoothstep(.62,.94,abs(q.y))*exp(-mu*3.8);
  c+=vec3(.34,.71,.72)*polarMist*glow*(.28+.67*pow(sat(dot(rd,light)),6.));
  return c;
}
