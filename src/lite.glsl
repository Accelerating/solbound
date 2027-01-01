// One offscreen pass per map. Only the seeded randMap from sky.glsl is sampled.
// Evaluate weather and continents in unit sphere coordinates to close the seam.
uniform int layer;

float ridge(vec3 p){
  return 1.-abs(2.*fbm(p)-1.);
}
vec3 continents(vec3 n,bool night){
  vec3 q=n+.24*vec3(fbm(n*3.),fbm(n*5.+16.),fbm(n*4.+7.));
  float h=fbm(q*2.65+35.2)+.15*(fbm(n*31.)-.5);
  float latitude=abs(n.y);
  float land=smoothstep(.535,.55,h);
  float ice=smoothstep(.9,.96,latitude+.14*(fbm(n*19.)-.5));
  if(night){
    float settlement=smoothstep(.52,.76,fbm(n*28.+9.))*(1.-smoothstep(.55,.71,h));
    float streets=smoothstep(.54,.84,noise(n*267.)+.21*noise(n*85.));
    return vec3(land*(1.-ice)*settlement*streets);
  }
  float sand=smoothstep(.2,.37,latitude)*smoothstep(.0,.21,.62-latitude);
  float arid=smoothstep(.42,.74,fbm(q*10.)+.18*sand);
  vec3 soil=mix(vec3(.105,.215,.095),vec3(.74,.57,.36),arid);
  float mountain=smoothstep(.59,.76,h+.09*(ridge(n*54.)-.5));
  soil=mix(soil,vec3(.87,.85,.8),mountain)*(.68+.59*noise(n*121.));
  vec3 ocean=mix(vec3(.045,.126,.36),vec3(.105,.51,.66),smoothstep(.475,.548,h));
  return mix(mix(ocean,soil,land),vec3(.91,.94,.98),ice);
}

float clouds(vec3 n){
  vec3 q=n+.19*vec3(fbm(n*4.),fbm(n*5.+18.),fbm(n*7.+5.));
  q.xz=rot(.23*sin(10.*q.y)+.12*noise(n*8.))*q.xz;
  float fronts=fbm(q*vec3(9.,19.,9.));
  float billows=fbm(q*43.);
  return smoothstep(.42,.74,fronts+.52*(billows-.49))*(.35+.82*billows);
}

// Stratified craters. Return the signed rim profile and fresh ejecta.
vec2 basin(vec2 uv,float count,float seed){
  vec2 p=uv*vec2(count,count*.5)+seed;
  vec2 cell=floor(p);
  cell.x=mod(cell.x,count);
  vec2 local=fract(p)-.5;
  vec2 offset=vec2(hash(cell+seed),hash(cell+seed+7.))-.5;
  float radius=.07+.29*hash(cell+11.);
  float d=length(local-offset*(.77-1.8*radius))/radius;
  float rim=exp(-17.*abs(1.-d));
  float floorH=1.-smoothstep(.5,1.,d);
  float fresh=hash(cell+5.);
  return vec2(.41*rim-floorH,rim*.47+exp(-4.*abs(d-1.))*.47-floorH*.25)*fresh;
}
vec3 rock(vec3 n,vec2 uv){
  vec2 p=uv+(fbm(n*12.)-.5)*.006;
  vec2 scars=basin(p,21.,4.)+.58*basin(p,51.,5.)+.34*basin(p,129.,1.)+.19*basin(p,260.,21.);
  scars*=1.-smoothstep(.92,1.,abs(n.y));
  float base=fbm(n*4.+19.);
  float hills=fbm(n*34.);
  float grain=noise(n*297.);
  if(layer==11)return vec3(.52+.62*(base-.49)+.26*(hills-.49)+.016*(grain-.5)+scars.x*.21);
  float maria=(1.-smoothstep(.33,.54,base))*.082;
  float mineral=.49-maria+.44*(hills-.48)+.12*(grain-.5)+.31*scars.y;
  return vec3(1.015,1.,.97)*mineral;
}

// The two halves of map9 share the same basin masks, ridges and crater rims.
// Sketch the broad near-side plains with overlapping spherical caps.
float lunarField(vec3 n,vec2 uv,bool height){
  vec3 q=n+.085*(vec3(fbm(n*12.),fbm(n*9.+.4),fbm(n*14.+31.))-.5);
  float d=length(q-vec3(-.25,.55,.80))-.325;
  d=min(d,length((q-vec3(-.72,.23,.66))*vec3(1.,.66,1.))-.29);
  d=min(d,length(q-vec3(-.35,-.31,.89))-.24);
  d=min(d,length(q-vec3(.28,.46,.84))-.194);
  d=min(d,length(q-vec3(.49,.13,.86))-.235);
  d=min(d,length(q-vec3(.85,.30,.43))-.147);
  d=min(d,length(q-vec3(.77,-.13,.61))-.17);
  float mountains=fbm(n*24.)-.5;
  float mare=1.-smoothstep(-.055,.045,d+.21*mountains);
  float grain=fbm(n*103.)-.5;
  vec2 p=uv+vec2(mountains,grain)*.003;
  // Large basins are worn down and partly buried. Reserve the bright rims
  // for smaller, more recent impacts embedded in the highland relief.
  vec2 old=basin(p,23.,4.)+.69*basin(p,47.,5.);
  vec2 fresh=basin(p,95.,16.)+.61*basin(p,185.,2.)+.35*basin(p,370.,7.);
  vec2 scars=old*vec2(.49,.19)+fresh*vec2(.44,.76);
  scars*=(1.-smoothstep(.87,1.,abs(n.y)))*(1.-.72*mare);
  if(height){
    float km=1.2+4.*(fbm(n*4.+17.)-.5)+7.9*mountains+2.35*grain;
    return (10.+mix(km,-2.9+mountains,mare)+6.2*scars.x)/21.;
  }
  // A spray of radial ejecta across the southern highlands.
  vec3 delta=n-vec3(-.14,-.69,.71);
  float r=length(delta);
  float rays=pow(noise(delta/max(.001,r)*28.),4.)*exp(-r*4.);
  return .605-.238*mare+.23*mountains+.22*grain+.24*scars.y+.41*rays;
}

// Approximate the Tharsis rise and its shield volcanoes in map space.
// The procedural brightness and elevation share the calderas and rifts.
float shield(vec2 p,vec2 center,float radius){
  float d=length((p-center)*vec2(.96,1.))/radius;
  return pow(max(0.,1.-d),1.4)-.21*(1.-smoothstep(.055,.145,d));
}
float martianField(vec3 n,vec2 uv,bool height){
  vec2 p=(uv-.5)*vec2(360.,-180.);
  float grit=fbm(n*119.)-.5;
  float reliefNoise=fbm(n*12.)-.5;
  float rise=1.-smoothstep(8.,39.,distance(p,vec2(-108.,2.)));
  float lava=19.6*shield(p,vec2(-133.8,18.65),6.8)
            +12.6*shield(p,vec2(-104.,11.8),5.)
            +10.8*shield(p,vec2(-113.,.8),4.)
            +11.4*shield(p,vec2(-121.,-8.8),5.);
  float axis=p.y+10.+.153*(p.x+70.)+.73*sin(p.x*.44)+2.*grit;
  float gorge=min(abs(axis),abs(axis-3.+1.9*sin(.17*p.x)));
  float rift=(1.-smoothstep(.4,2.6,gorge))*(1.-smoothstep(16.,32.,abs(p.x+68.)));
  float upland=1.-smoothstep(-.1,.41,n.y+reliefNoise*.51);
  vec2 scars=basin(uv,41.,8.)+.69*basin(uv,96.,4.)+.32*basin(uv,208.,9.);
  scars*=upland*(1.-smoothstep(.88,1.,abs(n.y)));
  if(height){
    float h=-3.84+upland*5.1+reliefNoise*6.7+grit*1.5+scars.x*3.3;
    h+=rise*5.75+lava-rift*7.2;
    return min((h+8.5)/18.,.75+(h-5.)/66.);
  }
  float mineral=fbm(n*4.+.74*fbm(n*17.));
  float a=.14+.25*smoothstep(.33,.68,mineral)+.28*reliefNoise+.17*grit;
  return mix(a+.075*scars.y-.094*rift+.005*lava,.78,smoothstep(.965,.997,abs(n.y)+grit*.05));
}

vec3 belts(vec3 n){
  if(layer==5){
    // Long waves steer the belts. Finer eddies vary their colour without
    // introducing jagged boundaries on the generated 1024-pixel map.
    vec3 jet=n*vec3(10.,18.,10.);
    float shear=.72*noise(jet)+.28*noise(jet.yzx*1.94+8.);
    jet.xz=rot(.23*(shear-.5))*jet.xz;
    vec3 flow=jet*1.76+shear*2.2;
    float folds=.66*noise(flow)+.34*noise(flow.zxy*2.14+6.7);
    float wisps=fbm(flow*vec3(1.9,4.8,1.9)+folds*3.7)-.5;
    vec3 local=n;
    local.xz=rot(spotCenter.x)*local.xz;
    local.yz=rot(spotCenter.y)*local.yz;
    vec2 xy=spotPosition(local);
    float r=local.z>0.?length(xy):10.;
    // Pull the sample toward the centre so adjacent belts bend outwards.
    float bend=1.-smoothstep(.48,2.45,r);
    float lat=n.y+.062*(shear-.5)+.042*(folds-.5);
    lat=mix(lat,sin(spotCenter.y),bend*.56);
    float bands=.69*noise(vec3(lat*41.,8.,3.))+.31*noise(vec3(lat*105.,7.,14.));
    float tint=.5+.87*(bands-.5)+.42*(folds-.5)+.27*wisps;
    float tropical=1.-smoothstep(.043,.108,abs(abs(lat)-.205));
    float temperate=1.-smoothstep(.015,.054,abs(abs(lat)-.439));
    float belt=smoothstep(.32,1.12,tint+.34*tropical+.21*temperate);
    vec3 c=mix(vec3(.78,.802,.804),vec3(.67,.549,.44),belt);
    c=mix(c,vec3(.647,.61,.56),smoothstep(.44,.67,abs(lat)));
    c=mix(c,vec3(.53,.558,.55),smoothstep(.73,.98,abs(lat)));
    if(r<1.8){
      vec2 swirl=rot(-3.2/(.75+r*r))*xy;
      float curl=fbm(vec3(swirl*3.2,6.3))-.5;
      float edge=r+curl*.28;
      vec3 patchColor=mix(vec3(.737,.616,.513),vec3(.784,.746,.688),smoothstep(.65,1.22,edge));
      c=mix(c,patchColor+curl*.115,1.-smoothstep(1.01,1.69,edge));
    }
    return c+.148*wisps+.09*(folds-.5);
  }
  float lat=n.y;
  vec3 q=n;
  q.xz=rot(.14*sin(23.*q.y)+.17*fbm(n*7.))*q.xz;
  float f=fbm(q*vec3(13.,45.,13.));
  float t=lat+(f-.5)*.022;
  float zones=.51*noise(vec3(t*15.,7.,.1))+.34*noise(vec3(t*43.,3.,9.))+.15*noise(vec3(t*208.,7.,8.));
  if(layer==7)return vec3(.65,.845,.89)*(.898+.072*zones+.079*f+.048*t);
  // Saturn's high haze mutes the belts, with a broad bright equatorial
  // zone, a honey-coloured mid-latitude belt and cooler polar caps.
  float tropics=1.-smoothstep(.075,.31,abs(t+.041));
  vec3 haze=mix(vec3(.808,.69,.55),vec3(.984,.88,.697),tropics);
  haze=mix(haze,vec3(.648,.628,.557),smoothstep(.49,.98,abs(t)));
  return haze+.174*(zones-.5)+.052*(f-.5);
}
void main(){
  vec2 uv=screen*.5+.5;
  bool height=uv.y>=.5;
  if(layer==4||layer==9)uv.y=fract(uv.y*2.);
  vec2 angle=vec2((uv.x-.5)*2.,.5-uv.y)*PI;
  vec3 n=vec3(sin(angle.x)*cos(angle.y),sin(angle.y),cos(angle.x)*cos(angle.y));
  vec3 c;
  if(layer==0)c=vec3(0); // No external survey in this edition.
  else if(layer==9)c=vec3(lunarField(n,uv,height));
  else if(layer==1||layer==11)c=rock(n,uv);
  else if(layer==3||layer==8)c=continents(n,layer==8);
  else if(layer==10)c=vec3(clouds(n));
  else if(layer==2){
    vec3 q=n;
    q.xz=rot(n.y*1.7+.38*fbm(n*7.))*q.xz;
    float m=fbm(q*vec3(6.,17.,6.))+.33*fbm(q*52.);
    // Leave headroom for the separate convective cells and high haze.
    c=mix(vec3(.735,.59,.32),vec3(1.,.848,.624),smoothstep(.245,.96,m));
  }else if(layer==4)c=vec3(martianField(n,uv,height));
  else c=belts(n);
  pixel=vec4(c,1.);
}
