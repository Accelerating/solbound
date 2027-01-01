// East, north and outward at the centre of the Voyager-era dark spot.
uniform mat3 neptuneAxes;
uniform vec3 neptunePole;
const float neptuneRadius=24622.;

// Low optical depth dust. Integrate the narrow rings over the pixel cone,
// with localised brighter arcs only on the outermost Adams ring.
float dustRing(float r,float centre,float width){
  float x=(r-centre)/width;
  return exp(-x*x);
}
vec3 neptuneRings(vec3 col,vec3 rd,float closest){
  vec3 eye=-center[8]*neptuneRadius;
  float tilt=dot(rd,neptunePole);
  if(abs(tilt)<.0001)return col;
  float d=-dot(eye,neptunePole)/tilt;
  if(d<=0.||d>=closest)return col;
  vec3 p=eye+rd*d;
  float r=length(p);
  if(r<37000.||r>67000.)return col;
  float px=2.*d*fov/size.y;
  float slope=dot(p,rd)/(r*tilt);
  float w=min(1600.,max(55.,px*sqrt(1.+slope*slope)));
  vec3 light=normalize(sun-center[8]*neptuneRadius);
  float umbra=dot(p,light)<0.?smoothstep(.97,1.045,length(cross(p,light))/neptuneRadius):1.;
  float angle=atan(dot(p,neptuneAxes[0]),dot(p,neptuneAxes[2]));
  float arc=dustRing(angle,-.66,.09)+dustRing(angle,-.42,.066)
           +dustRing(angle,-.25,.051)+dustRing(angle,-.116,.045);
  float thin=.032*dustRing(r,41900.,w)+.083*dustRing(r,53200.,w)
            +.043*dustRing(r,57600.,w)+(.097+.29*arc)*dustRing(r,62930.,w);
  float dust=.017*dustRing(r,55400.,2370.)+thin*min(1.,135./w);
  float phase=.81+2.9*pow(sat(dot(light,rd)),9.);
  return mix(col,vec3(.55,.64,.7)*phase*(.11+.89*umbra),dust*smoothstep(15.,1100.,d));
}

// The jet bends around a broad anticyclone. Its core is an opening in
// deeper haze. The white clouds are carried on a separate, higher shell.
vec2 vortexCoord(vec3 q){
  vec2 p=q.xy*vec2(neptuneRadius/6500.,neptuneRadius/3300.);
  p.y+=.073*p.x+.052*sin(3.*p.x);
  return p;
}
float companionCloud(vec3 q){
  if(q.z<.78)return 0.;
  vec2 p=vortexCoord(q);
  float r=length(p);
  float edge=1.-smoothstep(.023,.21,abs(r-1.043));
  float crest=smoothstep(-.65,.81,p.y);
  float tail=1.-smoothstep(.04,.32,abs(p.y-.79+.51*p.x));
  return max(edge*(.12+.88*crest),tail*strip(p.x,.39,1.73,.25)*.77);
}
// Break the bright cap into ragged arcs and wisps. Both their thickness
// and their displacement from the oval grow with the pixel footprint.
float methaneIce(vec3 q,float curls,float fray,float px){
  if(q.z<.7)return 0.;
  vec2 p=vortexCoord(q);
  float w=min(.11,px/3440.);
  float edge=length(p)+.057*curls+.039*fray;
  float cap=strip(edge,.973,1.087,.043+w)*smoothstep(.26,.91,p.y);
  float filaments=strip(edge,1.111,1.176,.032+w)*smoothstep(.38,1.16,p.y);
  float x=p.x+.04*fray;
  float trail=p.y+.47*x+.051*curls+.045*fray;
  float east=strip(trail,.973,1.085,.061+w)*strip(x,.55,1.83,.44);
  float west=strip(edge,.91,1.,.05+w)*strip(p.y,-.81,.25,.25)*smoothstep(.1,.7,-p.x);
  return (.65*cap+.56*filaments+.63*east+.32*west)*smoothstep(-.29,.23,curls+fray*.66+.15*x);
}

// Kilometre-scale columns and long sheared bands. Keep a third coordinate
// so the wind field remains textured at the poles and along both limbs.
vec3 methaneWeather(vec3 km){
  return km+vec3(1.39*time,-.095*time,.31*time);
}
float methaneBanks(vec3 p){
  vec3 q=p*vec3(.0068,.020,.012);
  q.y+=.49*sin(q.x*1.27+q.z*.56);
  return .57*noise(q)+.29*noise(q.yzx*2.19+9.)+.14*noise(q.zxy*4.81-5.);
}
float methaneDensity(vec3 p,float h,float spacing,float front){
  // Detached high cirrus with a clear slot above a denser rolling deck.
  float sheet=0.,deck=0.;
  if(h>13.){
    float column=methaneBanks(p);
    float peak=47.+36.*smoothstep(.33,.76,column);
    sheet=1.-abs(h-peak)/(7.+front*17.);
    sheet=min(sheet,(column-.48+.18*front)*3.5);
    deck=(16.+45.*smoothstep(.34,.73,column)-h)*.065;
    if(h>peak+28.)return 0.;
  }
  vec3 q=p*vec3(.027,.061,.041);
  q.x+=.061*h+.17*sin(time*.9+h*.21);
  q.y+=.024*h+.39*sin(.16*h+q.x*.21);
  q.z+=h*.076;
  float mass=.56*noise(q)+.295*noise(q.yzx*2.13+11.)+.145*noise(q.zxy*4.94-5.);
  float profile=max(.85*sheet,min(1.,deck)*.84);
  float lower=.55+.34*cos(h*.118+.38*sin(h*.065));
  float shape=mix(lower,profile,smoothstep(10.,24.,h));
  float d=mass-.712+.346*shape;
  if(spacing>0.&&d>-.12){
    float ridge=.165-abs(noise(q*7.32)-.5);
    d+=ridge*.36/(1.+spacing*.22);
    if(spacing<4.&&detail>0)d+=(noise(q.zxy*18.7)-.5)*.084*(1.-smoothstep(1.,4.,spacing));
  }
  return max(d,0.)*smoothstep(-.018,.09,d)*(1.-smoothstep(90.,102.,h));
}

vec3 neptuneOrbit(vec3 n,vec3 rd,vec3 light){
  vec3 q=n*neptuneAxes;
  float mu=sat(dot(n,-rd)),L=dot(n,light);
  float dist=length(center[8]+n)*neptuneRadius;
  float px=dist*max(.00108,2.*fov/size.y)/sqrt(max(.08,mu));
  vec3 geo=vec3(q.x,dot(n,neptunePole),dot(n,cross(neptuneAxes[0],neptunePole)));
  vec2 p=vortexCoord(q);
  float gate=q.z>0.?1.-smoothstep(1.03,1.76,length(p)):0.;
  float r=length(p);
  vec3 jet=geo*vec3(7.,33.,7.);
  jet.xz=rot(.082*sin(geo.y*27.)-.00071*time)*jet.xz;
  float shear=jetNoise(jet,px/1020.);
  float braid=jetNoise(jet.yzx*2.64+shear*3.,px/386.);
  float core=0.,spiral=0.;
  if(gate>0.){
    vec2 bend=vec2(shear,braid);
    vec2 v=p+.128*bend;
    r=length(v);
    vec2 whirl=rot(.68/(.34+r*r)+time*.0023)*v;
    spiral=jetNoise(vec3(whirl*vec2(5.,8.),5.)+braid,px/560.);
    core=(1.-smoothstep(.65,1.14,r+.09*spiral))*gate;
  }
  float flow=gate*p.y*(1.-.37*core);
  float lat=geo.y+.018*shear+.009*braid-.049*flow;
  float belt=jetNoise(vec3(lat*27.,.31,28.),px/980.);
  float line=jetNoise(vec3(lat*127.,11.,3.),px/213.);
  vec3 haze=mix(vec3(.465,.73,.838),vec3(.253,.502,.681),smoothstep(.3,.93,abs(lat)));
  haze+=vec3(.226,.177,.115)*(belt+.61*line+.37*shear);
  haze-=vec3(.061,.066,.017)*exp(-pow(abs(abs(lat)-.42)*8.,2.));
  float edgeWind=jetNoise(geo*vec3(24.,76.,24.)+vec3(shear,flow,-shear)*3.5,px/406.);
  core=sat(core+edgeWind*gate*.13);
  vec3 inner=mix(vec3(.11,.315,.55),haze,.203+.12*shear)
            +vec3(.11,.149,.18)*(spiral+.53*braid+.36*shear+.57*edgeWind);
  vec3 c=mix(haze,inner,core*.91);
  // Intersect the upper shell before evaluating the fast wisps. Shift
  // their shadows across the low deck according to the local sun angle.
  float rise=sqrt(mu*mu+.00537)-mu;
  vec3 upper=normalize(n-rd*rise)*neptuneAxes;
  float front=companionCloud(upper);
  float upperLat=dot(upper,neptunePole*neptuneAxes);
  float curl=jetNoise(upper*vec3(13.,49.,14.)+time*.002,px/608.);
  float wave=upperLat+curl*.014-.031*flow;
  float train=.74*strip(abs(wave),.647,.68,.031)+.39*strip(wave,-.061,-.022,.025);
  train+=.68*strip(wave,-.824,-.785,.025)*smoothstep(-.25,.45,q.x);
  vec3 wisps=upper*vec3(15.,114.,27.);
  wisps.y+=curl*1.1+.29*sin(upper.x*33.+wave*8.)-flow*4.33;
  wisps.x+=time*.009;
  float high=jetNoise(wisps,px/266.);
  float streak=jetNoise(wisps*3.18+high*1.9,px/82.);
  float cirrus=smoothstep(.015,.39,high+.51*streak+.16*curl+.092*front);
  // Long striations break the leading edge of the ice cap. Follow the
  // curvature of the jet; do not sharpen the spot independently of it.
  vec3 thread=wisps*vec3(3.,5.8,3.)+vec3(high,streak,curl)*1.66;
  float lace=jetNoise(thread,px/65.);
  float ridge=methaneIce(upper,curl+.52*high,streak+.78*high+lace,px);
  float cover=cirrus*(.087+.69*front+train)+.13*front+ridge*.88;
  cover*=1.+.87*lace+.27*edgeWind;
  float wake=strip(abs(wave),.642,.661,.009)*smoothstep(-.13,.18,high+.57*curl);
  cover+=.37*wake;
  float shadowOffset=sqrt(L*L+.00537)-L;
  if(L>0.){
    vec3 below=normalize(n+light*shadowOffset)*neptuneAxes;
    c*=1.-.142*companionCloud(below)-.19*methaneIce(below,curl,streak,px);
  }
  if(px<99.){
    // The same physical columns are sampled inside the volume at entry.
    vec3 km=methaneWeather(upper*neptuneRadius);
    float closeView=1.-smoothstep(2.,55.,px);
    float column=mix(.5,methaneBanks(km),1.-smoothstep(4.,21.,px));
    vec3 t=km*vec3(.0018,.0049,.0029);
    float roll=jetNoise(t,px/212.);
    vec3 flow=t*4.9+roll*2.53;
    float curls=jetNoise(flow,px/51.);
    float fine=jetNoise(flow*4.73+curls*3.1,px/11.);
    float relief=curls-jetNoise(flow+(light*neptuneAxes)*.39,px/51.);
    float curtain=smoothstep(.31,.73,column+.25*roll+.28*curls);
    float resolve=1.-smoothstep(1050.,4550.,dist);
    float granular=1.-smoothstep(7.,36.,px);
    c*=1.+closeView*(roll*.21+granular*(.32*curls+fine*.46+.39*relief));
    c+=vec3(.102,.128,.139)*closeView*curtain;
    cover=mix(cover,curtain*(.14+.67*front+.34*cirrus)+.18*ridge,resolve);
    cover+=closeView*granular*(.19+front*.38)*(curls+.72*fine+.51*relief);
    if(px<13.){
      vec3 crest=flow*9.6+vec3(roll,curls,fine)*2.46+vec3(.053*time,0.,0.);
      float spume=jetNoise(crest,px/7.2);
      float rim=spume-jetNoise(crest+(light*neptuneAxes)*.54,px/7.2);
      float mist=jetNoise(crest*3.74+spume*3.,px/2.32);
      float resolveIce=1.-smoothstep(1.4,12.,px);
      c*=1.+resolveIce*(.33*spume+.23*rim+.28*mist);
      cover+=resolveIce*(.15+front*.45)*(spume+.6*rim+.52*mist);
    }
  }
  cover=max(0.,cover);
  cover=1.-exp(-1.32*cover);
  c=mix(c,vec3(.962,1.,1.052),cover);
  float day=pow(sat(L),.51);
  float dusk=smoothstep(-.128,.165,L);
  c*=mix(vec3(.026,.036,.061),vec3(.082,.151,.204),dusk)+day*vec3(.89,.91,.935);
  c+=cover*vec3(.084,.065,.057)*day;
  float sunlight=smoothstep(-.18,.54,L);
  c=mix(c,vec3(.49,.778,.91)*(.027+.833*sunlight),exp(-mu*5.6)*.83);
  c+=vec3(.319,.691,.98)*exp(-mu*17.)*(.036+.46*sunlight);
  // High cirrus stays lit across the terminator above the methane deck.
  float highSun=smoothstep(-.143,.17,L);
  c+=vec3(.48,.734,1.08)*cover*highSun*(.17+.39*exp(-abs(L)*8.));
  return c;
}

// Trace nearby suspended ice in the east/north/up frame. Elongation is
// along the wind, so a pilot turning sideways sees it stream across the bow.
vec3 blowingIce(vec3 col,vec3 ray,float h,float day,float pulse){
  float layer=smoothstep(-82.,-9.,h)*(1.-smoothstep(51.,115.,h));
  if(layer<=0.)return col;
  vec3 wind=vec3(2.34*time,.25*sin(.82*time),-.7*time);
  float vapor=0.;
  for(int i=0;i<3;i++){
    vec3 p=ray*(3.6+float(i)*3.4);
    p=p*vec3(.96,5.35,8.1)+wind+float(i)*73.;
    float eddy=noise(p*.34);
    float ice=noise(p+eddy*1.34);
    vapor+=smoothstep(.51,.91,ice)*smoothstep(.42,.8,eddy);
    wind.x*=1.61;
  }
  vec3 tint=vec3(.51,.814,1.)*(day*.76*smoothstep(-74.,61.,h)+.055+pulse*.49);
  return mix(col,tint,layer*min(.19,.119*vapor));
}
