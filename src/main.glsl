#ifndef VENUS_SURFACE
uniform float skySun;
vec3 spaceView(vec3 rd,vec3 sunlight){
  vec3 col=texelFetch(map0,ivec2(gl_FragCoord.xy),0).rgb*(photometry.y/.58);
  float closest=1.e12;
  int hit=-1;
  vec3 normal=vec3(0);
  bool satelliteTerrain=nearID>=10&&alt<(nearID==12?titanCeiling:satRange);
  for(int i=0;i<worldCount;i++){
    if(satelliteTerrain&&i==nearID)continue;
    vec3 v=center[i];
    if(i==2)v*=venusRadius/venusShell;
    vec3 dir=rd;
    float unit=i==2?venusShell:radius[i];
    if(i==0)unit=length(sun)/max(1.,length(v));
    if(i==6){
      float ratio=saturnSize.x/saturnSize.y;
      v=polarStretch(v,ratio)*(saturnRadius/saturnSize.x);
      dir=polarStretch(rd,ratio);
      unit=saturnSize.x/length(dir);
      dir=normalize(dir);
    }
    float t=dot(dir,v);
    if(t<0.)continue;
    vec3 delta=dir*t-v;
    float d2=dot(delta,delta);
    if(d2>2.1)continue;
    float h=sqrt(max(0.,1.-d2));
    float depth=(t-h)*unit;
    if(depth>=closest)continue;
    if(d2<=1.){
      hit=i;closest=depth;
      normal=delta-dir*h;
      if(i==6)normal=polarStretch(normal,saturnSize.y/saturnSize.x);
      normal=normalize(normal);
    }else if(i!=0&&i!=3&&i!=4){
      vec3 l=normalize(sun-center[i]*radius[i]);
      col+=atmosphere(i,sqrt(d2)-1.,normalize(delta),l,rd)*smoothstep(0.,.22,t);
    }
  }
  // At grazing angles the far surface is still visible. Choose the
  // intersection model before shading, never composite two ground images.
  bool cratered=nearID==1||nearID==4||nearID==9;
  float marsDistance=hit==4?closest:-1.;
  float localImpact=0.;
  vec3 spaceCol=col;
  if(cratered&&alt<275.){
    float distanceKm=hit==nearID?closest:sqrt(alt*(2.*radius[nearID]+alt));
    localImpact=1.-smoothstep(118.,275.,distanceKm);
    // The rim of a Martian canyon can be kilometres above the observer.
    // Nearby walls must be able to occlude the sky above the reference sphere.
    if(nearID==4)localImpact=max(localImpact,1.-smoothstep(9.,25.,alt));
  }
  float sunRadius=1./length(center[0]);
  // Below a few pixels, integrate a smooth limb instead of undersampling
  // the solar atlas and individual prominences.
  float resolved=smoothstep(.006,.018,sunRadius);
  if(hit==0){
    if(resolved>0.&&skySun<1.)col=photosphere(normal,rd,sat(dot(-rd,normal)));
  }else if(hit>0&&hit!=3&&(hit!=nearID||localImpact<=0.)){
    vec3 light=normalize(sun-center[hit]*radius[hit]);
    col=planet(hit,rd,normal,light,closest);
    vec3 point=closest*rd;
    if(hit==5||hit==6){
      int moon=hit==5?10:12;
      vec3 direct=normalize(sun-point);
      float shadow=max(occlusion(point,direct,moon),occlusion(point,direct,moon+1));
      col*=1.-.91*shadow*smoothstep(-.08,.16,dot(normal,direct));
    }
  }
  if(hit<=0&&resolved>0.&&skySun<1.)col=solarAtmosphere(col,rd,closest/solarRadius,hit==0);
  float exposure=photometry.z;
  float nearSun=length(rd-crescent.xyz);
  vec3 beam=vec3(0);
  if(hit<=0&&(resolved<1.||skySun>0.)){
    float d=length(rd-sunlight);
    float pixel=fov/size.y;
    // Keep a subpixel star visible as the sample grid moves across it.
    float apparent=max(sunRadius,pixel);
    float disc=1.-smoothstep(apparent-pixel,apparent+pixel,d);
    float halo=length(rd-crescent.xyz);
    float unresolved=1.-smoothstep(pixel,3.*pixel,sunRadius);
    float r=d/apparent;
    float mu=sqrt(max(0.,1.-r*r));
    vec3 surface=mix(vec3(.94,.32,.055),vec3(1.38,.89,.32),mu);
    float corona=exp(-3.6*max(0.,r-1.));
    vec3 compact=mix(spaceCol,surface,disc)+vec3(.32,.14,.038)*corona*exposure;
    // A distant point source spreads over adjacent samples in the optics.
    compact+=vec3(1.,.88,.64)*unresolved*exposure*exp(-.38*r*r);
    col=mix(compact,col,resolved);
    col=mix(col,spaceCol,skySun);
    // Keep the white core and scattering behind clouds and terrain.
    float glow=2.8*exp(-halo/mix(.008,.018,skySun))+.48*exp(-halo/.073);
    beam=vec3(1.,.968,.89)*(disc*(1.5+7.5*skySun)+glow*exposure)*skySun;
  }
  if(nearID!=0&&exposure>0.){
    // The last light is concentrated on the visible side of the disc.
    // The lens veil follows that point even when the planet is not nearest.
    float gap=crescent.w;
    float sunset=1.-smoothstep(.14,.52,abs(gap));
    float bloom=exp(-nearSun/(.053+.82*sunRadius))*sqrt(exposure);
    float streak=exp(-abs(dot(rd-crescent.xyz,view[1]))*310.-nearSun*4.);
    vec3 tint=mix(vec3(1.,.39,.13),vec3(1.,.84,.61),exposure);
    col+=tint*sunset*((hdrScene?1.04:1.42)*bloom+.29*streak*exposure)*(hit==0?.19:1.)*(hit<=0?1.-skySun:1.);
    if(hit==nearID&&!cratered&&nearID!=2&&nearID!=3){
      float path=exp(-6.*sat(dot(-rd,normal)));
      col+=sunset*path*exp(-nearSun*2.2)*tint*exposure*.78;
    }
  }
  if(hit<=0&&skySun<1.){
    float filterStrength=smoothstep(.04,.39,sunRadius);
    float strength=hit==0?mix(.56,.055,filterStrength):1.-.73*filterStrength;
    col+=glare(rd,crescent.xyz,sunRadius)*exposure*mix(.23,strength,resolved)*(1.-skySun);
  }
  col=saturnRings(col,rd,closest);
  if(length(center[7])<32.)col=uranusRings(col,rd,closest);
  if(length(center[8])<28.)col=neptuneRings(col,rd,closest);
  col=earthView(col,rd,sunlight,hit==3,closest,normal,beam);
  if(localImpact>0.){
    vec3 axis=-normalize(center[nearID]);
    vec3 light=normalize(sun-center[nearID]*radius[nearID]);
    float day=smoothstep(-.13,.16,dot(axis,light));
    vec3 background=hit==nearID?spaceCol:col;
    if(hit!=0&&(nearID==1||hit<0||hit==nearID))background*=mix(1.,.18,day*localImpact);
    float terrainDistance;
    col=impactSurface(rd,axis,light,background,localImpact,terrainDistance);
    if(nearID==4)marsDistance=terrainDistance;
  }
  if(nearID>=10)col=satelliteView(col,rd,sunlight,satelliteTerrain,hit==nearID?closest:-1.);
  if(nearID==2&&alt<270.)col=venusAir(col,rd,-normalize(center[2]),sunlight);
  if(hit==4||nearID==4||length(center[4])<320.)
    col=marsAir(col,rd,sunlight,marsDistance,hit==4?1.e12:closest);
  // A narrow glint in the optics follows the last exposed crescent across
  // the limb. Its energy reaches zero at both totality and full sunlight.
  if(nearID!=0&&exposure>0.&&exposure<1.&&alt>120.){
    float contact=smoothstep(0.,.022,exposure)*(1.-smoothstep(.04,.32,exposure));
    float ray=abs(dot(rd-crescent.xyz,view[1]));
    float flare=exp(-nearSun*33.)+.28*exp(-ray*410.-nearSun*5.);
    col+=vec3(1.,.658,.338)*flare*contact*smoothstep(120.,480.,alt);
  }
  return col;
}
#endif
void main(){
  bool giant=nearID>=5&&nearID<=8;
  vec2 plane=(screen*size+vec2(subpixel,-subpixel)*2.)*(fov/size.y);
  vec3 rd=normalize(view*vec3(plane,1));
  vec3 sunlight=normalize(sun);
#ifdef VENUS_SURFACE
  vec3 col=venusAir(vec3(0),rd,venusUp,sunlight);
#else
  vec3 col=vec3(0);
  if((nearID!=0||alt>100.)&&(!giant||alt>45.))col=spaceView(rd,sunlight);
  if(giant&&alt<1450.)col=giantClouds(col,rd,sunlight);
  if(nearID==0&&alt<3100.)col=solarPlunge(col,rd);
  if(nearID==0&&alt>448.&&alt<16700.)col=solarFilament(col,rd);
#endif
  if(!giant&&nearID!=0)col=wake(col,rd,sunlight);
  // Adapt the world before drawing damage, instruments and cabin lights.
  // Preserve over-range highlights until the lens pass.
  if(photometry.w>0.){
    vec3 eye=max(col,vec3(0.))*photometry.x;
    float lum=dot(eye,vec3(.2126,.7152,.0722));
    float dark=(1.-smoothstep(.006,.125,lum))*(1.-photometry.z);
    eye=mix(eye,vec3(lum)*vec3(.86,.94,1.06),dark*.43);
    eye*=1.-.32*dark;
    col=mix(col,eye,photometry.w);
  }
  if(warp>.01){
    vec2 q=vec2(atan(plane.y,plane.x)*112.,length(plane)*4.-time*8.);
    float v=hash(floor(q));
    col+=vec3(.56,.7,1.)*smoothstep(.96,1.,v)*warp*length(plane);
  }
  float edge=dot(screen,screen);
  float damage=max(fall,flash);
  if(!giant&&nearID!=0&&(damage>0.||heat>.02)){
    float burn=fbm(vec3(plane*5.,time*4.));
    col+=vec3(1.,.2,.04)*pow(edge*.61,2.)*burn*(heat+damage*2.)*(nearID==0?.54:1.);
    // Fractures propagate inward from the canopy rim as pressure rises.
    if(damage>.31){
      vec2 p=screen-vec2(-.91,.68);
      float a=atan(p.y,p.x);
      float r=length(p);
      float jitter=noise(vec3(p*22.,7.))*.16+noise(vec3(p*80.,7.))*.04;
      float line=abs(sin(a*9.+r*1.8+jitter*4.))*r;
      float wave=fract(r*6.+jitter+sin(5.*a)*.37);
      float crack=max(1.-smoothstep(.001,.019,line),(1.-smoothstep(.0,.018,wave))*.56);
      col+=crack*(1.-smoothstep(.0,(damage-.31)*3.6,r))*.78;
      col+=step(.92,damage)*hash(vec2(floor(screen.y*155.),time))*.15;
    }
    col+=vec3(1.,.76,.56)*(smoothstep(.82,.95,damage)*2.+step(.001,flash)*exp(-flash*16.));
    col*=1.-smoothstep(.95,1.,damage);
  }
  col*=1.-.17*edge;
  col+=(hash(gl_FragCoord.xy)-.5)*.012;
  // Compress metres into the otherwise unused alpha channel. A value
  // of one marks the sky. The ring distance never enters the dust model.
  float rangeM=groundRange<1.e9?groundRange:1.e12;
#ifndef VENUS_SURFACE
  if(nearID==6)rangeM=ringRange;
#endif
  col=clamp(col,0.,12.);
  pixel=vec4(hdrScene?col:film(col),min(1.,log2(1.+rangeM)/32.));
}
