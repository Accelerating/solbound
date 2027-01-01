// World-fixed local frame (right, along the feature, outward). Distances
// are km throughout. The giant, its moons and rings share the same rays.
mat3 landscape;
uniform vec4 satTile[5];
uniform float satGain[5];
uniform float satAltitude; // radial altitude, including signed relief

vec3 satWeights(vec3 axis){
  vec3 a=abs(axis);
  float edge=max(a.x,max(a.y,a.z));
  vec3 w=smoothstep(vec3(edge-.22),vec3(edge),a);
  return w/(w.x+w.y+w.z);
}

// Project onto scattered source points in 3D, without a lat/lon seam.
// The irregular depressions have a sun-facing wall and a raised lip.
// xyz = local tangent toward the centre, w = normalised distance.
vec4 satBasin(vec3 q,float scale,out float seed){
  vec3 grid=q*scale+7.32;
  vec3 origin=floor(grid+.5);
  vec3 side=step(origin,grid)*2.-1.;
  float best=4.;
  vec3 delta=vec3(0.);
  seed=0.;
  for(int i=0;i<8;i++){
    vec3 cell=origin+side*vec3(i&1,(i>>1)&1,(i>>2)&1);
    vec3 m=fract(cell*vec3(.1031,.11369,.13787));
    m+=dot(m,m.yzx+19.19);
    vec3 jitter=fract((m.xxy+m.yzz)*m.zyx);
    float age=fract(jitter.x*9.13+jitter.z*7.51);
    vec3 diff=(cell-grid+.68*(jitter-.5))/(.155+age*.33);
    float d=dot(diff,diff);
    if(d<best){best=d;delta=diff;seed=age;}
  }
  return vec4(delta-q*dot(delta,q),sqrt(best));
}
float satBand(float x){return exp(-x*x);}

float satDiffuse(float nl,float facing){
  return .72*sqrt(nl)+.46*nl/max(.19,nl+facing);
}
const vec3 satelliteNight=vec3(.023,.031,.048);
const vec3 europaDeposit=vec3(.516,.279,.176);
const vec2 ioVent=vec2(-3.,8.);
const float titanCeiling=94.;

// Signed distances in the tidal frame, measured from the landing site in
// km. Use these same curves for the orbital stains and the physical cuts,
// including their bends beyond the local tile. See europaRelief in terrain.js.
const vec3 europaWidths=vec3(1.,.82,.69);
vec3 europaFaults(vec3 p){
  vec3 along=vec3(p.y,p.x,.62*p.x+.79*p.y);
  vec3 across=vec3(p.x+.11*p.y+.29*p.z,p.y-.19*p.x-.54*p.z+6.,
                   .79*p.x-.62*p.y+.43*p.z-28.);
  vec3 period=vec3(543.,367.,231.);
  vec3 s=across+9.4*sin(.013*along)-1.3*sin(.088*along);
  vec3 d=s-period*round(s/period);
  return (d-.17*sin(.9*along)-.045*sin(3.1*along))/(1.+.19*sin(.36*along));
}
float europaRelief(vec3 p){
  float d;
  // Within 2.5 km of the landing site, only the first fracture can
  // reach the ice. The nearer of the other two starts 6 km away and
  // can shift by at most 2.5*(1.16+.237)+.215 km, leaving >2 ice widths.
  if(dot(p,p)<6.25){
    float s=p.x+.11*p.y+.29*p.z+9.4*sin(.013*p.y)-1.3*sin(.088*p.y);
    d=abs(s-.17*sin(.9*p.y)-.045*sin(3.1*p.y))/(1.+.19*sin(.36*p.y));
  }else{
    vec3 dist=abs(europaFaults(p))/europaWidths;
    d=min(dist.x,min(dist.y,dist.z));
  }
  if(d>=2.)return 0.;
  return .109*satBand((d-.82)*4.1)+.042*satBand((d-1.13)*7.)
        -.46*(1.-smoothstep(.146,.82,d));
}

// The distant sphere and the near trace share a filtered normal for the
// ice walls. Geometry can flatten in the distance without erasing shadows.
vec3 europaSlope(vec3 p,vec3 n,vec3 faults,float pixel){
  if(pixel>=2.4||all(greaterThan(faults,vec3(2.5+2.*pixel))))return vec3(0.);
  vec3 x=normalize(cross(abs(n.z)<.92?vec3(0,0,1):vec3(0,1,0),n));
  vec3 y=cross(n,x);
  float stepKm=max(.045,pixel);
  float a=europaRelief(p-x*stepKm)-europaRelief(p+x*stepKm);
  float b=europaRelief(p-y*stepKm)-europaRelief(p+y*stepKm);
  return .81*(x*a+y*b)*(.5/stepKm)*(1.-smoothstep(.48,2.4,pixel));
}
const vec3 europaWallLight=vec3(.095,.132,.179);
vec3 europaIce(vec3 color,float wall,float rift,out float exposed){
  float rust=smoothstep(.015,.255,color.r-color.b);
  exposed=sat(.79*wall+.28*rift)*(1.-.27*rust);
  return mix(color,vec3(.325,.507,.608),exposed);
}

// The third column of each frame points at the scripted landing site.
// All markings rotate with their moon, including the landmark fissures.
// The same regional pigments and broad shading supply every solid-surface
// hit. The orbital model has no camera-local UVs or landing-site switch.
vec3 satGeology(int id,vec3 n,vec3 light,float km,float facing,
                out float reliefLight,out float emission,out vec3 iceSlope){
  float px=km*2.*fov/size.y/radius[id];
  float footprint=px*inversesqrt(max(.12,facing));
  mat3 frame=satelliteFrames[id-10];
  vec3 q=n*frame,localSun=light*frame;
  float large=fbm(3.7*q+float(id));
  float detail1=fbm(q*31.+large*.73);
  float fleck=fbm(q*158.+detail1*.88)-.5;
  float dust=(noise(q*742.+detail1)-.5)*(1.-smoothstep(.001,.005,footprint));
  float grit=fleck+.38*dust;
  vec3 pigment;
  reliefLight=0.;
  emission=0.;
  iceSlope=vec3(0.);
  vec3 site=(q-vec3(0,0,1))*radius[id];
  if(id==11){
    // Paterae with dark floors, asymmetric sulfur fans and old red halos.
    float region=.57*large+.32*detail1+.14*grit;
    float frost=smoothstep(.36,.62,region+.13*noise(q*7.2));
    vec3 ochre=mix(vec3(.52,.214,.081),vec3(.94,.688,.25),smoothstep(.22,.52,region));
    pigment=mix(ochre,vec3(.936,.878,.676),frost*.91);
    float dVent=length(site-vec3(ioVent,0.));
    float oldFields=smoothstep(54.,150.,dVent);
    for(int i=0;i<2;i++){
      if(oldFields<=0.)break;
      float seed;
      vec4 basin=satBasin(q,i==0?8.:24.,seed);
      vec3 p=basin.xyz;
      float d=basin.w+.41*fleck+.078*dust+.39*(detail1-.5)+.23*p.y*p.x;
      float fade=oldFields*(1.-smoothstep(.003,.013,footprint*float(i+1)));
      float plume=smoothstep(.22,.86,noise(4.*p+seed)+.68*grit-.4*p.x);
      float ring=satBand((d-.74)*5.3)*plume*smoothstep(.82,.98,seed);
      float fan=satBand(d*1.58)*plume;
      pigment=mix(pigment,vec3(.78,.204,.067),fade*sat(.63*ring+.77*fan));
      float dark=1.-smoothstep(.21,.51,d+.136*noise(p*8.));
      float tongue=satBand((p.x+(.66-seed)*p.y+grit*.53)*11.)*(1.-smoothstep(.19,.8,d));
      float floorMask=sat(dark+tongue*.91)*fade;
      pigment=mix(pigment,vec3(.13,.095,.08),floorMask);
      reliefLight+=.22*dot(p,localSun)*satBand((d-.37)*9.)*fade;
      emission+=floorMask*smoothstep(.89,.99,seed)*satBand((d-.16)*23.);
    }
    // The only active shield here is centred on the physical caldera.
    float apron=satBand(dVent/(11.+6.*grit));
    pigment=mix(pigment,vec3(.73,.237,.07),apron*.74);
    pigment=mix(pigment,vec3(.155,.103,.081),satBand(dVent/3.8));
    float core=.76+footprint*radius[id];
    emission+=satBand(dVent/core)*.76/core;
    pigment*=.97+.39*grit+.34*(detail1-.5);
  }else if(id==10){
    // Rust is a property of the ice. Keep it in the material at every
    // distance, filtering each seam by its projected width. No painted
    // step shadow to disappear when the ray starts hitting actual walls.
    vec3 faults=abs(europaFaults(site));
    float pixel=footprint*radius[id];
    iceSlope=europaSlope(site,q,faults,pixel);
    float veins=(fbm(site*.71)-.5)*(1.-smoothstep(.42,2.1,pixel));
    float brine=noise(site*.217+detail1*2.)-.5;
    vec3 width=europaWidths*(1.38+.98*detail1+.83*grit+.92*veins+.49*brine);
    vec3 blur=sqrt(width*width+vec3(.3*pixel*pixel));
    vec3 core=exp(-faults*faults/(blur*blur))*width/blur;
    vec3 rim=(faults-1.12*europaWidths)/(.38*blur);
    vec3 salt=exp(-rim*rim)*width/blur;
    vec3 halo=exp(-faults*faults/(19.*blur*blur))*width/blur;
    float chaos=smoothstep(.465,.655,.49*large+.51*detail1+.32*grit);
    float oxide=dot(.88*core+(.28+.27*brine)*halo,vec3(1.,.85,.79));
    float ridge=dot(salt,vec3(.65));
    // Fainter traces of older, buried fractures enrich the plains.
    vec3 a=q;
    mat3 twist=mat3(.36,.48,-.8,-.8,.6,0.,.48,.64,.6);
    for(int i=1;i<6;i++){
      a=twist*a;
      float k=float(i),rate=2.45+k*1.67;
      float warp=noise(a*4.3+7.6*k);
      float stretch=a.x+.11*a.y+.077*a.z*a.y+.08*(warp-.5)
                   +.013*(detail1-.5)+.0032*grit;
      float d=(fract(stretch*rate+.351*k+.5)-.5)/rate;
      float age=smoothstep(.24,.68,noise(a*4.4+3.*k)+.16*grit);
      float w=(.0014+.0031*warp)/(1.+.22*k);
      float span=w+.47*footprint;
      oxide+=age*(.59*satBand(d/span)*w/span+.11*satBand(d/(.012+.012*warp)));
      ridge+=.51*satBand((abs(d)-w*1.65)/(.61*span))*age*w/span;
    }
    vec3 snow=mix(vec3(.573,.672,.765),vec3(.957,.946,.878),
                  sat(.5+1.45*(large-.5)+.71*(detail1-.5)));
    pigment=mix(snow,vec3(.618,.35,.216),chaos*.78);
    pigment=mix(pigment,vec3(.413,.207,.128),sat(oxide*(.84+.37*grit+.38*veins+.24*brine)));
    pigment+=vec3(.137,.122,.109)*sat(ridge);
    pigment*=.985+.35*grit+.28*veins;
  }else{
    // Old crater fields give way to younger, fluted ice
    // around the vent system. Grooves are compressed into long bundles.
    float young=smoothstep(.38,.91,q.z+.71*(large-.5));
    float stripe=q.x+.11*q.y+.31*q.x*q.y+.067*q.y*q.y+.074*(large-.5)+.016*(detail1-.5)+.0026*grit;
    float vents=1.-smoothstep(15.,59.,length(site));
    float phase=stripe*8.6-.02+.061*sin(8.*q.y+stripe*15.);
    phase=mix(phase,(site.x+.11*site.y+.87)*8.6/radius[id],vents);
    float bands=fract(phase+.5)-.5;
    float zone=young*(1.-smoothstep(.157,.306,abs(stripe)))*smoothstep(.17,.61,detail1+.31*grit);
    float groove=(satBand(bands*17.)+.29*satBand((bands-.24)*24.))*zone;
    float banks=satBand((abs(bands)-.126)*13.)*zone;
    float fold=sin(277.*stripe+7.*detail1+2.*grit)*(.2+.8*young)*smoothstep(.38,.71,large)
              *(1.-smoothstep(.002,.009,footprint));
    pigment=mix(vec3(.665,.763,.844),vec3(.97,.98,.991),sat(.68+.65*(large-.5)+.4*grit));
    pigment=mix(pigment,vec3(.206,.505,.638),.88*groove+.17*banks);
    reliefLight+=localSun.x*(.32*sign(bands)*(banks-groove)+.109*fold);
    for(int i=0;i<3;i++){
      if(young>=1.)break;
      float seed;
      vec4 crater=satBasin(q,i==0?8.:i==1?21.:52.,seed);
      float d=crater.w+.083*grit;
      float fresh=(1.-young)*(.52+.48*seed)*(.53+.47*smoothstep(.29,.56,large+.21*grit))*(1.-smoothstep(.005,.023,footprint*exp2(float(i))));
      float bowl=1.-smoothstep(.42,.79,d);
      float lip=satBand((d-.82)*9.);
      pigment*=1.+fresh*(.093*lip-.074*bowl);
      reliefLight+=fresh*dot(crater.xyz,localSun)*(.56*bowl-.39*lip);
    }
    pigment*=.98+.31*grit+.26*(detail1-.5);
  }
  return pigment;
}

const vec3 sulfurGlow=vec3(2.12,.412,.047);

// Use the same phase, direction and horizon on both sides of the
// orbital/terrain transition. All three vectors are in the same frame.
vec3 parentBounce(int id,vec3 normal,vec3 giant,vec3 light){
  vec3 tint=id<12?vec3(.243,.166,.122):vec3(.194,.175,.137);
  float facing=sat((dot(normal,giant)+.14)/1.14);
  return tint*sqrt(facing)*diffusePhase(giant,light);
}
vec3 iceTransmission(float wall,float exposed,float nl,float back){
  return vec3(.055,.198,.267)*wall*exposed*(1.-.79*nl)*(.58+1.53*back);
}
vec3 titanDeck(vec3 n,vec3 rd,vec3 light,float facing,float s,float sunlit){
  vec3 q=n*satelliteFrames[2];
  float large=fbm(3.7*q+12.);
  float detail1=fbm(q*31.+large*.73);
  float fleck=fbm(q*158.+detail1*.88)-.5;
  // A detached, cool aerosol veil over banded amber cloud decks.
  float lat=dot(n,saturnAxes[1]);
  float curl=lat+.055*(large-.5)+.009*(detail1-.5);
  float wind=noise(vec3(32.*curl,large*3.,q.z*2.))
            +.32*noise(vec3(116.*curl,large*5.,q.y*3.))-.66;
  float cap=smoothstep(.66,.98,abs(curl));
  float vapor=smoothstep(.53,.78,detail1+.32*fleck+.25*cap);
  float sea=smoothstep(.49,.67,large+.23*(detail1-.5));
  vec3 amber=mix(vec3(.58,.276,.078),vec3(1.04,.785,.392),
    sat(.56-.24*lat+.17*wind+.42*(large-.5)-.22*sea+.12*vapor));
  amber=mix(amber,vec3(.58,.453,.31),cap*.57);
  float path=1.-smoothstep(.02,.52,facing);
  vec3 haze=mix(amber,vec3(.78,.624,.416),path*.62);
  haze=mix(haze,vec3(.354,.569,.74),.8*exp(-facing*11.));
  float glow=pow(sat(dot(rd,light)),6.);
  float diffuse=smoothstep(-.34,.46,s);
  return haze*(.033+sunlit*(.82*sqrt(sat(s+.025))+.29*diffuse))
       +vec3(1.,.57,.22)*sunlit*(.095+.44*glow)*exp(-7.*facing)*smoothstep(-.44,.18,s);
}

vec3 satelliteOrbit(int id,vec3 n,vec3 rd,vec3 light,float km){
  float facing=sat(dot(-rd,n)),s=dot(n,light);
  float sunlit=parentLight(id,rd*km);
  if(id==12)return titanDeck(n,rd,light,facing,s,sunlit);
  float reliefLight,emission;
  vec3 iceSlope;
  vec3 pigment=satGeology(id,n,light,km,facing,reliefLight,emission,iceSlope);
  float nl=sat(s+reliefLight);
  vec3 fill=vec3(0.),normal=n;
  if(id==10){
    normal=normalize(n+satelliteFrames[0]*iceSlope);
    nl=sat(dot(normal,light));
    facing=sat(-dot(normal,rd));
    float exposed,wall=smoothstep(.18,.83,length(iceSlope));
    pigment=europaIce(pigment,wall,0.,exposed);
    fill=europaWallLight*wall+iceTransmission(wall,exposed,nl,pow(sat(dot(rd,light)),4.));
  }
  float day=smoothstep(-.105,.105,s)*sunlit;
  int parent=id<12?5:6;
  vec3 giant=normalize(center[parent]*radius[parent]-km*rd);
  vec3 bounce=parentBounce(id,normal,giant,light);
  return pigment*(satelliteNight+bounce+(satDiffuse(nl,facing)+fill)*day)+sulfurGlow*emission;
}

vec3 satAxis,satWeight;
float satRadius,satEye,satPixel;
// Offset is relative to the sub-spacecraft point, with the turn of the
// surface included. Keep the CPU's double precision origins per octave.
float satRead(vec2 uv,int i,float lod){
  if(i!=0)return lod<-.8?localTexel(uv).b:textureLod(terrainMap,uv,max(0.,lod)).b;
  if(lod<.01)return localHeight(uv);
  return relief(textureLod(terrainMap,uv,lod));
}
float satLayer(vec3 delta,vec3 w,int i,float t){
  vec4 tile=satTile[i];
  vec3 p=tile.xyz+delta*tile.w;
  float lod=log2(max(.0001,t*satPixel*tile.w));
  float h=0.;
  if(w.x>0.)h+=w.x*satRead(p.zy,i,lod);
  if(w.y>0.)h+=w.y*satRead(p.xz,i,lod);
  if(w.z>0.)h+=w.z*satRead(p.xy,i,lod);
  h=(h-(i==0?.25:.5))*satGain[i];
  // The only active shield is under the plume. Match satelliteTerrain
  // in terrain.js, including the central bowl and its raised rim.
  if(i==0&&nearID==11&&satAxis.z>.99){
    float d=length((satAxis.xy*satRadius-ioVent)+delta.xy);
    if(d<7.8)h+=1.87*pow(1.-smoothstep(.52,7.8,d),1.8)
      -.45*(1.-smoothstep(.52,.83,d))+.18*satBand((d-.8)*4.);
  }
  return h;
}
vec4 satSample(vec3 p,vec3 w,float lod){
  vec4 v=vec4(0.);
  if(w.x>0.)v+=w.x*textureLod(terrainMap,p.zy,lod);
  if(w.y>0.)v+=w.y*textureLod(terrainMap,p.xz,lod);
  if(w.z>0.)v+=w.z*textureLod(terrainMap,p.xy,lod);
  return v;
}
// At the outer edge both height and its gradient reach zero, so a
// grazing ray can continue on the analytic sphere with no second image.
const float satRange=158.;
const float cutoffs[5]=float[5](satRange,32.,3.4,.34,.032);
// Outside projection seams each layer needs just one lookup. Static
// indices let the compiler specialise the packed crust and finer tiles.
float iceLayer(vec3 delta,vec3 w,int i,float t){
  vec4 tile=satTile[i];
  vec3 p=tile.xyz+delta*tile.w;
  vec2 uv=w.z>.5?p.xy:w.x>.5?p.zy:p.xz;
  float h=satRead(uv,i,log2(max(.0001,t*satPixel*tile.w)));
  float end=cutoffs[i];
  return (h-(i==0?.25:.5))*satGain[i]*(1.-smoothstep(.48*end,end,t));
}
float iceCut(vec3 delta,float t){
  vec3 site=(satAxis-vec3(0,0,1))*satRadius+delta;
  return europaRelief(site)*(1.-smoothstep(.48*satRange,satRange,t));
}
float satGround(vec3 delta,vec3 w,float t){
  float h=0.;
  if(nearID==10){
    h=iceCut(delta,t);
    if(all(equal(w,step(.5,w)))){
      h+=iceLayer(delta,w,0,t);
      if(t<cutoffs[1])h+=iceLayer(delta,w,1,t);
      if(t<cutoffs[2])h+=iceLayer(delta,w,2,t);
      if(t<cutoffs[3])h+=iceLayer(delta,w,3,t);
      if(t<cutoffs[4])h+=iceLayer(delta,w,4,t);
      return h;
    }
  }
  for(int i=0;i<5;i++){
    float end=cutoffs[i];
    if(t>=end)break;
    h+=satLayer(delta,w,i,t)*(1.-smoothstep(.48*end,end,t));
  }
  return h;
}
float satPoint(vec3 ray,float y,float t,out vec3 p){
  float dz=satEye+y*t;
  float d2=t*t*max(0.,1.-y*y);
  float u=satRadius+dz;
  float z=dz+d2/(u+sqrt(u*u+d2));
  p=(ray*t+satAxis*(satEye-z))*(satRadius/(satRadius+z));
  return z;
}
float satGap(vec3 ray,float y,float t,out vec3 p){
  float z=satPoint(ray,y,t,p);
  vec3 w=t<.3?satWeight:satWeights(satAxis+p/satRadius);
  float h=satGround(p,w,t);
  return z-(nearID==12?max(0.,h):h);
}
// Europa's baked crust tops out below .394 km, its three fault
// profiles add at most .151 km, and the finer layers add < .107 km.
// Use the same conservative envelope for camera rays and long shadows.
const float europaCeiling=.70;
float satTrace(vec3 ray,float y,out vec3 point){
  if(y>.85||y>=0.&&satEye>3.)return -1.;
  float previous=0.,above=alt+.003;
  float t=satEye>3.?(satEye-3.)/max(.0001,-y):.0001;
  float limit=satRange;
  if(nearID==10){
    float toward=-(satRadius+satEye)*y;
    float c=(satEye-europaCeiling)*(2.*satRadius+satEye+europaCeiling);
    float disc=toward*toward-c;
    if(disc<0.)return -1.;
    // Even from inside the shell, upward rays can stop once they
    // clear the highest possible ridge.
    float exitKm=toward+sqrt(disc);
    if(exitKm<=0.)return -1.;
    if(satEye>europaCeiling)t=c/exitKm;
    limit=min(limit,exitKm);
  }
  for(int i=0;i<105;i++){
    if(t>limit||satEye+y*t>3.5)break;
    float gap=satGap(ray,y,t,point);
    if(gap<=0.){
      for(int j=0;j<9;j++){
        if(t-previous<t*fov/size.y*.57||detail==0&&j==6)break;
        float mid=.5*(t+previous);
        float dh=satGap(ray,y,mid,point);
        if(dh>0.){previous=mid;above=dh;}
        else{t=mid;gap=dh;}
      }
      t=surfaceHit(previous,t,above,gap);
      satPoint(ray,y,t,point);
      return t;
    }
    if(t>=satRange||gap>4.&&y+t/(satRadius+satEye)>0.)break;
    previous=t;above=gap;
    float stepSize=(detail==0?.035:.018)+.092*smoothstep(57.,103.,float(i));
    float slope=nearID==10||nearID==13?1.18:.81;
    // Steep downward rays converge quickly on the same bracket.
    slope*=1.-.53*smoothstep(.21,.96,-y);
    // Test the last partial step too. Overshooting the analytic sphere
    // by even a fraction of a step would open a line of sky through it.
    t=min(satRange,t+max(t*stepSize+.000058,gap/max(.32,slope-y)));
  }
  return -1.;
}

// Evaluate each slope at its own texel scale to keep the ice from
// crawling as the view moves. Tilt on the ridges drives blue occlusion.
vec3 satGradient(vec3 p,vec3 w,vec3 x,vec3 y,float t,out float height){
  float pixel=t*2.*fov/size.y;
  // Reuse the centre samples as the shadow origin. The cut contributes
  // to height only, since satGeology already supplies its slope.
  height=nearID==10?iceCut(p,t):0.;
  vec3 sum=vec3(0.);
  for(int i=0;i<5;i++){
    float end=cutoffs[i];
    if(t>=end)break;
    float stepKm=max(pixel,.8/(satTile[i].w*float(textureSize(terrainMap,0).x)));
    float z=satLayer(p,w,i,t);
    float l=satLayer(p-x*stepKm,w,i,t),r=satLayer(p+x*stepKm,w,i,t);
    float a=satLayer(p-y*stepKm,w,i,t),b=satLayer(p+y*stepKm,w,i,t);
    float fade=1.-smoothstep(.48*end,end,t);
    height+=z*fade;
    sum+=vec3(.5*(l-r),.5*(a-b),l+r+a+b-4.*z)*fade/stepKm;
  }
  return sum;
}
float satShade(vec3 p,vec3 w,vec3 light,float h,float t,float cosine){
  if(cosine<-.03)return 0.;
  if(cosine>.9||t>46.)return 1.;
  float visibility=1.;
  float d=max(.00052,2.*fov*t/size.y)*2.;
  for(int i=0;i<12;i++){
    if(d>11.||visibility<.01)break;
    if(nearID==10&&cosine>.04&&h+d*(cosine-.04)>europaCeiling)break;
    float rise=satGround(p+light*d,w,t+d)-h;
    visibility=min(visibility,smoothstep(-.087,.065,cosine+.025+.5*d/satRadius-rise/d));
    d*=2.44;
  }
  return mix(visibility,1.,smoothstep(21.,46.,t));
}
// Read the material's tangent-space slopes in the same three projections
// as the physical surface. Do not derive normals from adjacent screen rays.
vec2 satWeather(vec3 p,vec3 w,float lod,float scale,inout vec3 slope){
  vec2 mask=vec2(0.);
  if(w.x>0.){
    vec4 m=textureLod(blockMap,p.zy,lod);
    slope.zy+=w.x*scale*(m.rg-.5);
    mask+=w.x*m.ba;
  }
  if(w.y>0.){
    vec4 m=textureLod(blockMap,p.xz,lod);
    slope.xz+=w.y*scale*(m.rg-.5);
    mask+=w.y*m.ba;
  }
  if(w.z>0.){
    vec4 m=textureLod(blockMap,p.xy,lod);
    slope.xy+=w.z*scale*(m.rg-.5);
    mask+=w.z*m.ba;
  }
  return mask;
}

// The sky and its reflection use the same horizon, cloud shadows and
// broad scattering lobe. Vary clouds slowly in the tidal frame.
vec3 hazeOpening(vec3 up,vec3 light){
  // A broad break in the cloud deck tracks the projected solar azimuth.
  return normalize(up+1.15*(light-up*dot(up,light)));
}
vec3 titanDome(vec3 r,vec3 up,vec3 light){
  float y=dot(r,up);
  vec3 p=(r-up*y)*.77+up*(.63+2.8*y);
  float haze=noise(p*5.+vec3(time*.002,0.,0.));
  float sheets=fbm(p*8.+haze*.72+vec3(0.,time*.006,0.));
  float vapor=.45*haze+.35*sheets+.2*noise(p*43.+sheets);
  float sunward=sat(dot(light,r));
  float rim=exp(-max(0.,y)*8.);
  float mist=exp(-abs(y-.054+.027*(vapor-.5))*26.);
  // A gap in the haze lets a band of diffuse light reach the sea.
  vec3 titanOpening=hazeOpening(up,light);
  float beam=pow(sat(dot(r,titanOpening)),21.);
  float stripe=pow(sat(dot(r,titanOpening)),109.);
  vec3 cloud=mix(vec3(.309,.12,.046),vec3(1.,.573,.26),exp(-max(0.,y)*3.7));
  cloud+=vec3(.43,.326,.165)*(beam+.77*stripe)*(.42+vapor);
  cloud+=vec3(.195,.129,.07)*mist+vec3(.585,.398,.205)*(vapor-.52)*(.97-.62*rim);
  return cloud+vec3(1.,.826,.485)*(.78*pow(sunward,6.)+1.3*pow(sunward,120.));
}
float lakeHorizon(vec3 p,vec3 w,vec3 r,vec3 up,float t){
  // Trace a handful of coarse elevations, ignoring nearby ripples.
  float rise=dot(r,up),bank=0.;
  if(rise>.42)return 1.;
  vec3 h=r-rise*up;
  float d=.097;
  for(int j=0;j<7;j++){
    float z=satLayer(p+h*d,w,0,t+d);
    bank=max(bank,z/d-.5*d/satRadius);
    d*=2.08;
  }
  float blur=.043+.068*smoothstep(.07,.64,t);
  return smoothstep(bank-blur,bank+blur,rise);
}

vec3 satSurface(vec3 rd,vec3 ray,vec3 p,vec3 sunDir,float t){
  vec3 radial=satAxis+p/satRadius;
  vec3 w=satWeights(radial);
  vec3 east=normalize(cross(abs(radial.z)<.92?vec3(0,0,1):vec3(0,1,0),radial));
  vec3 north=cross(radial,east);
  vec3 light=sunDir*landscape;
  vec3 giant=normalize(center[nearID<12?5:6])*landscape;
  float sunUp=dot(radial,light);
  float day=(nearID==12?smoothstep(-.16,.19,sunUp):smoothstep(-.105,.105,sunUp))*parentLight(nearID,t*rd);
  float resolved=1.-smoothstep(16.,satRange,t);
  float reliefLight=0.,emission=0.;
  vec3 regional=vec3(0.),iceSlope=vec3(0.);
  if(nearID!=12){
    regional=satGeology(nearID,landscape*radial,sunDir,t,sat(-dot(ray,radial)),reliefLight,emission,iceSlope);
  }
  float h=nearID==12?satGround(p,w,t):0.;
  bool lake=nearID==12&&h<0.;
  vec3 slope=lake?vec3(0.):satGradient(p,w,east,north,t,h);
  vec3 coord=satTile[0].xyz+p*satTile[0].w;
  vec4 terrain=satSample(coord,w,max(0.,log2(max(.001,t*satPixel*satTile[0].w))));
  float pigment=terrain.a;
  float close=1.-smoothstep(.04,.55,t);
  vec3 grit=(satTile[4].xyz+p*satTile[4].w)*128.;
  float grain=0.,crack=0.,weather=0.;
  vec3 micro=vec3(0.);
  if(lake){
    vec3 tide=coord*1472.;
    float wind=noise(tide+vec3(time*.26,0.,3.));
    float ripples=noise(tide*vec3(2.,11.,1.)+wind+time*.55);
    vec3 waves=satTile[3].xyz+p*satTile[3].w;
    float swell=noise(waves*vec3(8.,24.,8.)+time*.29);
    float wave=noise(waves*vec3(32.,88.,8.)+swell+time*.73);
    float cap=noise(grit*vec3(.25,.75,.25)+time*.77);
    float scale=1.-smoothstep(.034,.61,t);
    float chop=(swell-.5)*.084+(wave-.5)*.091*scale+(cap-.5)*.052*(1.-smoothstep(.012,.125,t));
    float gust=(.57+.82*noise(coord*144.+time*.031))*(.46+.54*scale);
    slope.xy=(vec2(wind-.5,ripples-.5)*vec2(.078,.084)+vec2(chop,chop*1.45))*gust;
  }else{
    float footprint=t*2.*fov/size.y*float(textureSize(blockMap,0).x);
    footprint*=inversesqrt(max(.14,abs(dot(ray,radial))));
    for(int i=1;i<5;i++){
      vec4 tile=satTile[i];
      float lod=log2(max(.0001,footprint*tile.w));
      if(lod>7.)break;
      vec3 q=tile.xyz+p*tile.w;
      float activeLayer=1.-smoothstep(3.4,7.,lod);
      float blend=activeLayer*(.18+.82*smoothstep(-4.,.4,lod));
      vec2 mark=satWeather(q+float(i)*.237,w,max(0.,lod),blend,micro);
      grain+=activeLayer*(satSample(q,w,max(0.,lod)).b-.5);
      weather+=blend*(mark.y-.5);
      crack=max(crack,mark.x*activeLayer*(.55+.45*smoothstep(-4.,-.3,lod)));
    }
    if(close>0.){
      vec3 cells=vec3(noise(grit),noise(grit*2.25),noise(grit*7.))-.5;
      slope.xy+=close*(cells.xy*.089+cells.z*.023);
      grain+=close*dot(cells,vec3(.11,.069,.043));
    }
    slope.xy*=nearID==11?.63:.81;
    if(nearID==10)slope.xy+=vec2(dot(east,iceSlope),dot(north,iceSlope));
    slope.z*=.75;
  }
  vec3 normal=normalize(radial+east*slope.x+north*slope.y+micro*resolved*(nearID==11?1.46:1.04));
  vec3 worldNormal=landscape*normal;
  float nl=sat(dot(normal,light)+reliefLight*(1.-resolved));
  float nv=sat(-dot(normal,ray));
  float ao=mix(1.,clamp(.979-.58*slope.z-.13*crack,.27,1.),resolved);
  float shadow=shipShadow(rd,sunDir,t);
  if(!lake&&t<46.&&day*shadow>0.)shadow*=satShade(p,w,light,h,t,sunUp);
  float diffuse=day*shadow*(nearID==12?pow(nl,.77):satDiffuse(nl,nv));
  float gloss=sat(dot(reflect(ray,normal),light));
  float spec=pow(gloss,92.)*day*shadow;
  float side=pow(1.-nv,3.);
  float bounce=sat(dot(normal,giant)+.16);
  vec3 planetLight=nearID<12?vec3(.229,.161,.113):vec3(.182,.18,.16);
  vec3 ambient=satelliteNight+parentBounce(nearID,normal,giant,light);
  float backlight=pow(sat(dot(ray,light)),4.);
  vec3 reflection=reflect(ray,normal);
  float parentDisc=smoothstep(.83,.995,dot(reflection,giant))*diffusePhase(giant,light);
  vec3 albedo,col;
  if(nearID==11){
    // The relief tile repeats but the active lava and plume do not.
    float ventDistance=length((radial-vec3(0,0,1))*satRadius-vec3(ioVent,0.));
    float activeVent=1.-smoothstep(8.,13.,ventDistance);
    float ash=.38*(1.-smoothstep(.33,.429,terrain.b));
    pigment=mix(ash,pigment,activeVent);
    float cinder=smoothstep(.067,.51,length(slope.xy)+.21*grain);
    float clinker=smoothstep(.17,.62,weather+.24*cinder+.31*grain+.9*pigment);
    float deposit=sat(.42+grain*1.32-weather*.85+.12*cinder);
    vec3 sulfur=mix(vec3(.412,.137,.055),vec3(.979,.793,.398),smoothstep(.04,.64,deposit));
    sulfur=mix(sulfur,vec3(.931,.88,.753),smoothstep(.51,.92,deposit));
    float charred=sat(.83*clinker+smoothstep(.054,.33,pigment)+.19*crack+.52*smoothstep(.13,.36,grain)*cinder);
    vec3 rock=mix(sulfur,vec3(.143,.106,.094),charred)*clamp(.85+grain+.35*weather,.5,1.39);
    albedo=mix(regional,rock,resolved*(.57+.43*charred));
    float flow=noise(coord*464.+time*.13);
    float crust=sat(.44+.75*weather+.41*grain+.55*(flow-.5)-.52*crack);
    float molten=smoothstep(.32,.86,pigment+.12*crack-.235*crust);
    float core=molten*smoothstep(.48,.93,pigment-.52*crust);
    col=albedo*(ambient+diffuse*mix(vec3(1.),vec3(1.14,1.01,.87),resolved))*ao;
    vec3 lava=vec3(1.62,.201,.019)*molten*(.52+.46*flow)+vec3(1.27,.662,.117)*core;
    lava+=vec3(.41,.076,.012)*pigment*pigment;
    // A coarse footprint gathers the neighbouring hot channels. Their
    // light reaches the cooler banks even on the night side.
    float pool=satSample(coord,w,4.).a;
    float spill=smoothstep(.07,.64,pool)*(1.-molten)*activeVent;
    lava+=vec3(1.28,.55,.092)*core;
    col+=mix(sulfurGlow*emission,lava*activeVent,resolved);
    col+=vec3(.95,.258,.041)*spill*resolved*(.41+.59*cinder)*ao;
  }else if(nearID==12){
    float wet=smoothstep(.06,.91,pigment-.19*weather);
    float sand=sat(.43+.66*grain+.75*weather);
    vec3 beach=mix(vec3(.28,.124,.043),vec3(.85,.514,.218),sand);
    beach=mix(beach,vec3(.136,.079,.058),sat(wet*.81+.6*crack));
    albedo=lake?vec3(.028,.027,.031):beach;
    col=albedo*(.049+day*(.31+.65*diffuse))*ao*(.58+.42*ao);
    if(lake){
      vec3 r=reflection;
      float sky=lakeHorizon(p,w,r,radial,t);
      float fresnel=.032+.94*pow(1.-nv,4.32);
      float wind=smoothstep(.02,.37,nv)*(1.-smoothstep(.45,.92,nv));
      vec3 reflected=mix(vec3(.184,.101,.058),titanDome(r,radial,light),sky);
      float glint=pow(sat(dot(r,hazeOpening(radial,light))),138.);
      reflected+=vec3(.86,.58,.31)*glint*sky;
      float highlight=min(2.5,mineralGlint(normal,ray,light,.24+.29*wind));
      // Low-angle rays pick up the bright haze just above the far bank.
      float horizon=exp(-abs(dot(r,radial))*6.);
      reflected+=vec3(.79,.483,.21)*sky*horizon*(.35+.65*sat(dot(r,light)));
      col+=day*(reflected*(.082+.97*fresnel)+vec3(1.42,.829,.41)*highlight*shadow*sky);
      col+=vec3(.193,.116,.063)*wind*day*sat(6.*length(slope.xy));
    }else{
      col+=wet*day*vec3(.31,.17,.067)*(.66*side+.38*spec);
    }
  }else if(nearID==10){
    // Keep the orbital albedo all the way to the ice. The tile contributes
    // small deviations around that colour, never a second set of bands.
    float wall=smoothstep(.18,.83,length(slope.xy));
    float rift=smoothstep(.28,.88,crack+.13*grain)*resolved;
    float rust=smoothstep(.015,.255,regional.r-regional.b);
    float powder=smoothstep(.19,.81,weather+.66*grain+.44*pigment)*resolved;
    vec3 ice=mix(regional,vec3(.872,.901,.918),.33*powder);
    ice=mix(ice,europaDeposit,rust*resolved*(.37*pigment+.20*rift));
    float exposed;
    ice=europaIce(ice,wall,rift,exposed);
    albedo=ice*clamp(1.+(.47*grain+.24*weather)*resolved-.159*rift,.52,1.26);
    vec3 fill=mix(vec3(.026,.031,.034)*resolved,europaWallLight,wall);
    fill+=iceTransmission(wall,exposed,nl,backlight);
    col=albedo*(ambient+diffuse+day*fill)*ao;
    float glassy=exposed*(1.-.7*powder);
    float glint=min(1.56,mineralGlint(normal,ray,light,.74-.46*glassy));
    col+=resolved*ao*(planetLight*parentDisc*(.19+side)*glassy+vec3(.47,.617,.74)*glint*day*shadow);
    col+=vec3(.049,.119,.168)*exposed*day*(1.-nl+.34*side)*ao*resolved;
    col+=vec3(.91,.966,1.)*(spec*(.12+.38*exposed)+side*bounce*.077)*ao*resolved;
  }else{
    float wall=smoothstep(.093,.67,length(slope.xy));
    float glacial=sat(.27+weather+.88*grain);
    float rift=smoothstep(.24,.87,crack+.14*grain);
    float deep=smoothstep(.18,.93,pigment+rift*.21-.41*weather);
    float frost=sat(.765+.25*glacial+.18*weather-.35*wall-.25*deep);
    vec3 clearIce=vec3(.134,.351,.482);
    vec3 snow=vec3(.883,.955,1.);
    vec3 ice=mix(clearIce,snow,frost);
    ice=mix(ice,clearIce,.72*deep);
    ice=mix(ice,clearIce,.43*rift);
    albedo=mix(regional,ice*clamp(.97+.42*grain+.28*weather-.16*rift,.49,1.29),.89*resolved);
    float back=backlight;
    float scatter=(.23+.57*wall+.17*side)*(1.-.57*nl);
    vec3 fill=mix(vec3(.128,.215,.287),vec3(.215,.322,.39),wall)*day;
    col=albedo*(ambient+fill*resolved+mix(vec3(1.),vec3(1.08,1.032,.986),resolved)*diffuse)*ao;
    float clear=sat(deep+rift*.33);
    float glint=min(1.8,mineralGlint(normal,ray,light,.77-.43*clear));
    col+=vec3(.036,.156,.206)*day*scatter*(.45+back+.28*rift)*ao*resolved;
    col+=(iceTransmission(wall,clear,nl,back)*day+planetLight*parentDisc*clear*side
          +vec3(.55,.69,.78)*glint*day*shadow)*resolved*ao;
    col+=vec3(.796,.931,1.)*(spec*(.17+.62*wall+.41*rift)+side*bounce*.109)*ao*resolved;
  }
  col+=localLamps(rd,worldNormal,t,albedo*ao);
  return col;
}

// A vertical vent anchored to a real position on the crust. Integrate a
// short chord across the expanding column, clipped by the terrain depth.
vec3 vent(vec3 bg,vec3 eye,vec3 ray,vec3 source,float limit,bool lava,float seed){
  vec3 v=eye-source;
  float planar=max(.00001,dot(ray.xy,ray.xy));
  float t=clamp(-dot(v.xy,ray.xy)/planar,0.,limit);
  vec3 q=v+ray*t;
  float extent=lava?8.4:11.;
  float width=lava?.37+.097*q.z+.048*q.z*q.z:.047+.072*q.z;
  if(q.z<-.6||q.z>extent+1.||length(q.xy)>width*3.+.16)return bg;
  float halfSpan=min(12.,2.4*max(.16,width)*inversesqrt(planar));
  float start=max(0.,t-halfSpan),stop=min(limit,t+halfSpan);
  float density=0.,fire=0.;
  float clock=mod(time,256.);
  for(int i=0;i<8;i++){
    vec3 s=v+ray*mix(start,stop,(float(i)+.5)/8.);
    float z=s.z;
    if(z<0.||z>extent)continue;
    float w=lava?.37+.097*z+.048*z*z:.047+.072*z;
    vec3 flow=vec3(s.xy/max(.12,w),z-clock*(lava?.93:2.6));
    float n=noise(flow*1.92+seed);
    float particles=noise(flow*6.1+n*2.);
    float r=length(s.xy+vec2(.052*z*(lava?1.15:-.34),0.))/w;
    float k=exp(-r*r*(lava?1.45:1.28))*(1.-smoothstep(.41*extent,extent,z));
    k*=smoothstep(.16,.84,n+.47*(particles-.5))*smoothstep(0.,.21,z);
    density+=k/max(.23,w);
    if(lava)fire+=k*exp(-z*.96)*particles;
  }
  float cover=1.-exp(-density*(stop-start)*(lava?.155:.203));
  vec3 tint=lava?vec3(.136,.084,.063):vec3(.748,.945,1.12);
  if(!lava){
    vec3 light=normalize(sun)*landscape;
    float phase=pow(sat(dot(ray,light)),8.);
    float lit=smoothstep(-.19,.12,dot(satAxis,light))*parentLight(nearID,vec3(0.));
    tint*=.077+lit*(.93+1.62*phase);
  }
  return mix(bg,tint,(lava?sqrt(cover):cover*.77))+vec3(1.41,.28,.035)*fire;
}

vec3 satelliteView(vec3 bg,vec3 rd,vec3 sunDir,bool local,float disc){
  landscape=satelliteFrames[nearID-10];
  satRadius=radius[nearID];
  satAxis=-normalize(center[nearID])*landscape;
  satWeight=satWeights(satAxis);
  vec3 ray=rd*landscape;
  float y=dot(ray,satAxis);
  satPixel=2.*fov*float(textureSize(terrainMap,0).x)/size.y;
  satEye=satAltitude+.003;
  float limit=disc<0.?1.e8:disc;
  vec3 col=bg;
  if(local){
    if(nearID==12)waterBelow=step(satAltitude-alt,.000001);
    vec3 point;
    float t=satTrace(ray,y,point);
    float radial=satRadius+satEye;
    float d2=satRadius*satRadius-radial*radial*(1.-y*y);
    float farHit=y<0.&&d2>=0.?-radial*y-sqrt(d2):-1.;
    if(t>0.){
      groundRange=t*1000.;
      limit=t;
      col=satSurface(rd,ray,point,sunDir,t);
    }else if(farHit>=satRange){
      limit=farHit;
      vec3 n=normalize(landscape*(satAxis*radial+ray*farHit));
      col=satelliteOrbit(nearID,n,rd,sunDir,farHit);
    }
  }
  if(nearID==12&&alt<210.){
    // Enter the haze above the terrain range. As the slant path shortens,
    // the nearest headlands emerge first, through the same moving banks.
    float layer=1.-smoothstep(titanCeiling,210.,alt);
    float s=dot(sunDir,landscape*satAxis);
    float day=smoothstep(-.22,.16,s)*parentLight(12,rd*min(30.,limit));
    vec3 bankPoint=satAxis*(satRadius+satEye)+ray*min(limit*.48,18.);
    float bank=fbm(bankPoint*.066+vec3(time*.009,0.,0.));
    float mist=noise(bankPoint*.29+bank*1.8);
    float density=.035+.034*bank+.012*mist;
    float path=1.-exp(-limit*density)*(1.-smoothstep(64.,titanCeiling,limit));
    vec3 haze=titanDome(ray,satAxis,sunDir*landscape);
    haze=mix(haze,vec3(.925,.598,.293)*(.71+.42*bank+.16*mist),smoothstep(3.,61.,alt));
    haze+=vec3(.092,.058,.028)*(bank-.5)*smoothstep(.7,5.,alt);
    col=mix(col,haze*(.028+day*.89),path*layer);
  }
  if(nearID==11||nearID==13){
    vec3 eye=(satAxis-vec3(0,0,1))*satRadius+satAxis*satEye;
    if(length(eye)<300.){
      vec3 v=col;
      if(nearID==11)v=vent(v,eye,ray,vec3(ioVent,1.83),limit,true,4.);
      else{
        v=vent(v,eye,ray,vec3(-1.52,5.,-.34),limit,false,7.);
        v=vent(v,eye,ray,vec3(-1.35,6.3,-.35),limit,false,14.);
        v=vent(v,eye,ray,vec3(-1.91,8.7,-.38),limit,false,41.);
      }
      col=mix(col,v,1.-smoothstep(155.,300.,length(eye)));
    }
  }
  return col;
}
