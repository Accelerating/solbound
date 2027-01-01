// Viking brightness and MOLA topography, both centred on 0 degrees east.
uniform mat3 marsAxes;
const float marsRadius=3390.;
float marsHeight(vec2 uv,float lod){
  if(!hasElevation(map4))return 0.;
  float h=atlasSample(map4,uv,lod,1.);
  return 18.*h-8.5+48.*max(0.,h-.75);
}
float marsIce(vec2 uv,float a){
  float latitude=abs(uv.y*2.-1.);
  float edge=smoothstep(.815,.93,latitude);
  return max(smoothstep(.43,.73,a)*edge,smoothstep(.925,.998,latitude));
}
vec3 marsRock(vec2 uv,float lod){
  float a=hasElevation(map4)?atlasSample(map4,uv,lod,0.):textureLod(map4,uv,lod).r*.51;
  float s=sat((a-.011)*2.10);
  // The Viking mosaic encodes brightness, not true colour. Dark basalt
  // emerges through a brighter ochre dust mantle, with frost at the poles.
  vec3 soil=mix(vec3(.224,.141,.116),vec3(.709,.335,.174),s);
  soil+=vec3(.108,.129,.112)*smoothstep(.58,1.,s);
  return mix(soil,vec3(.86,.884,.89)*(.86+.21*a),marsIce(uv,a));
}
vec3 marsLight(vec3 col,vec3 normal,vec3 radial,vec3 rd,vec3 light,float visibility,float ao){
  float up=dot(radial,light);
  float skyLight=smoothstep(-.229,.16,up);
  float direct=pow(sat(dot(normal,light)),.68)*visibility*smoothstep(-.04,.056,up);
  float wall=1.-sat(dot(normal,radial));
  vec3 sky=mix(vec3(.029,.045,.082),vec3(.214,.262,.336),skyLight);
  vec3 bounce=vec3(.332,.145,.069)*skyLight*(wall+.33*sat(up-dot(normal,light)));
  float frost=smoothstep(.39,.71,col.b);
  float sheen=min(.65,mineralGlint(normal,rd,light,mix(.86,.36,frost)));
  vec3 reflected=vec3(.24,.186,.156)*sheen+vec3(.47,.57,.7)*sheen*frost;
  return (col*(sky*(1.-.52*wall)+bounce)*ao+(col*vec3(.866,.848,.827)+reflected)*direct)*(.57+.43*ao);
}

// Fine wind ripples and fragments. Coordinates arrive reduced to tile
// space on the CPU, so the sediment stays in place in low flight.
void marsDust(inout vec3 col,inout vec2 slope,vec3 rock,vec3 grit,vec3 fines,vec2 uv,float t,float footprint,float frost){
  float block=smoothstep(.153,.283,relief(vec4(rock,1.)));
  float grains=(grit.b-.45)*.63+(fines.b-.45)*.85;
  float wind=dot(uv,vec2(17.,39.))+1.27*sin(dot(uv,vec2(4.,3.))*2.*PI);
  float phase=2.*PI*(wind+.25*sin(2.*PI*dot(uv,vec2(7.,-1.)))+.19*grit.b);
  float ripple=(1.-smoothstep(.00004,.00014,footprint))*(1.-block);
  float wave=sin(phase)+.24*sin(2.*phase);
  vec3 dust=mix(col*vec3(.962,1.046,1.15),vec3(.83,.875,.92),frost);
  vec3 basalt=mix(vec3(.184,.134,.121),vec3(.61,.405,.292),sat(rock.b*1.24));
  basalt=mix(basalt,vec3(.718,.737,.78),frost*.73);
  float close=1.-smoothstep(.12,.48,t);
  col=mix(col,mix(dust,basalt,block)*clamp(.967+grains+.048*wave*ripple,.53,1.44),close);
  slope+=close*(vec2(fines.b-.45,grit.b-.45)*.48+.085*vec2(.4,.91)*cos(phase)*ripple);
}

// Dust column between the eye and the first solid surface. Limit the
// integral to the shell so that orbit, limb and ground share one sky.
vec3 marsAir(vec3 bg,vec3 rd,vec3 light,float groundKm,float closest){
  // The first few dozen metres of air are effectively transparent.
  if(groundKm>=0.&&groundKm<.065)return bg;
  vec3 up=-normalize(center[4]);
  float height=nearID==4?alt:(length(center[4])-1.)*marsRadius;
  float radius=marsRadius+height;
  float y=dot(rd,up),mid=-radius*y;
  if(height>85.&&(mid<=0.||mid>closest+3500.))return bg;
  float tangent=length(cross(up,rd))*radius;
  if(tangent>marsRadius+85.)return bg;
  float halfChord=sqrt(max(0.,(marsRadius+85.-tangent)*(marsRadius+85.+tangent)));
  float a=max(0.,mid-halfChord);
  bool ground=groundKm>=0.;
  float b=ground?groundKm:min(closest,mid+halfChord);
  if(a>=b)return bg;
  float span=b-a;
  float column=0.;
  float count=span<2.?1.:detail==0?4.:7.;
  for(int i=0;i<7;i++){
    if(float(i)>=count)break;
    float d=a+(float(i)+.5)*span/count;
    float h=length(up*radius+rd*d)-marsRadius;
    column+=exp(-max(0.,h)*.096);
  }
  column*=span/count;
  vec3 shell=normalize(up*radius+rd*mix(a,b,ground?.87:.5));
  float inside=1.-smoothstep(0.,42.,height);
  float solar=mix(dot(shell,light),dot(up,light),inside);
  float daylight=smoothstep(-.198,.16,solar);
  float alignment=dot(rd,light);
  float sunset=exp(-abs(solar)*6.15);
  float twilight=smoothstep(-.264,.06,solar);
  vec3 dust=mix(vec3(.021,.024,.042),vec3(.847,.564,.359),twilight);
  dust+=vec3(.128,.186,.215)*daylight;
  dust*=.94+.12*sat(alignment);
  // Broad wind fronts seen from orbit. Thin ice clouds at high altitude
  // have a cooler colour and drift at a different rate.
  vec3 q=shell*marsAxes;
  vec3 wind=vec3(.67,.18,-.39)*time;
  float front=fbm(q*13.+wind*.006);
  float storm=smoothstep(.50,.766,front+.05*(1.-abs(q.y)));
  float optical=column*(.0085+.024*storm);
  if(inside>0.&&nearID==4){
    // A moving near-ground dust layer. World-space noise cross-fades
    // into the planetary column without dragging across the windscreen.
    float reach=min(17.,b);
    vec3 eye=groundX*.5-wind*.019;
    float local=0.;
    // Denser sheets of blowing sand near the ground. Fade them out above
    // the dust layer and use fewer samples in performance mode.
    float taps=detail==0?2.:4.;
    for(int i=0;i<4;i++){
      if(float(i)>=taps)break;
      float d=reach*(float(i)+.5)/taps;
      vec3 p=eye+rd*d*.5;
      float grains=noise(p)+.42*noise(p*4.-wind*.016);
      float z=max(0.,height+y*d);
      local+=smoothstep(.42,1.11,grains)*exp(-z*.68);
    }
    optical+=reach*(.017+.185*storm)*inside*local/taps;
    if(detail!=0&&height<1.2&&storm>.10){
      // Short, wind-stretched sheets of suspended fines. Use a shorter
      // integration path than the high dust, with a different drift speed.
      float path=min(1.45,b);
      vec3 advected=groundX*4.-wind*.16;
      float sand=0.;
      for(int j=0;j<3;j++){
        float d=path*(float(j)+.4)/3.;
        vec3 p=advected+rd*(d*4.)+up*(y*d*26.);
        float density=noise(p)+.32*noise(p*4.+wind*.17);
        sand+=smoothstep(.56,1.15,density)*exp(-abs(height+y*d)*5.);
      }
      optical+=.26*sand*path*smoothstep(.1,.72,storm)*(1.-smoothstep(.46,1.2,height));
    }
  }
  optical*=smoothstep(.065,.235,span);
  vec3 haze=mix(dust,vec3(.905,.53,.27)*(.06+.94*daylight),storm*.32);
  float trans=exp(-min(11.,optical));
  float viewSky=ground?0.:inside;
  // Fine airborne dust scatters blue light close to the setting sun.
  float angle=length(rd-light);
  // Coarser dust scatters blue light into a narrow forward cone. The
  // diffuse ochre component persists much further from the setting sun.
  float pathLight=smoothstep(-.192,.012,solar+sqrt(max(0.,2.*height/marsRadius)));
  float blue=exp(-abs(solar)*3.9-angle*3.68)*twilight;
  blue*=.36+.64*pathLight;
  haze=mix(haze,vec3(.54,.707,.879),sat(blue*1.49));
  // Dust brightens sunward, leaving cool, less saturated distant ridges.
  haze*=mix(vec3(.81,.91,1.03),vec3(1.16,1.04,.91),pow(sat(alignment),4.)*pathLight);
  vec3 col=mix(haze,bg,trans);
  if(viewSky>0.){
    vec3 zenith=mix(vec3(.253,.191,.16),vec3(.606,.40,.301),daylight);
    vec3 skyDust=mix(zenith,haze,exp(-max(y,0.)*3.25));
    skyDust=mix(skyDust,vec3(.35,.557,.813),sat(blue*1.71));
    if(detail!=0&&y>.015){
      vec3 wisps=rd*(3.7/(y+.18))+wind*.007;
      float highCloud=fbm(wisps+up*(12.*dot(wisps,up))+noise(wisps*.47));
      skyDust+=vec3(.08,.082,.1)*smoothstep(.5,.787,highCloud)*smoothstep(.015,.22,y);
    }
    vec3 clearSky=mix(bg*.63,skyDust,twilight);
    float disc=1.-smoothstep(.014,.017,angle);
    vec3 glow=mix(vec3(1.,.742,.45),vec3(.644,.82,1.),sunset);
    clearSky+=glow*twilight*pathLight*(.754*exp(-angle*8.2)+.92*exp(-angle*46.)+disc*2.75);
    clearSky+=vec3(.115,.247,.49)*blue*exp(-angle*1.9)*sunset;
    col=mix(col,mix(haze,clearSky,trans),viewSky);
  }
  if(height>7.&&daylight>.01){
    float streak=fbm(q*vec3(29.,110.,29.)+wind*.019+front*3.);
    float cirrus=smoothstep(.594,.80,streak)*smoothstep(7.,38.,height);
    col+=vec3(.125,.128,.14)*cirrus*daylight*sat(column*.094)*trans;
  }
  return col;
}
