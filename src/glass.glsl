// The exterior is rendered directly into the cloud resolve's sampler.
// Damage stays in glass coordinates while the world turns behind it.
uniform sampler2D sceneColor,bloomColor;
uniform bool bloomActive;
uniform vec4 incident; // overload, impact recoil, discharge, reserved
uniform vec4 optics;   // sun glint in camera coordinates and visibility
uniform vec4 instruments; // displayed, power, integrity, lamp
uniform vec3 seat;

float lineDistance(vec2 p,vec2 end){
  return length(p-end*clamp(dot(p,end)/dot(end,end),0.,1.));
}
// Six dendrites per nucleus. Branches are laid out in the local crystal
// frame so their tiny shadows never swim when the ship starts to roll.
float fern(vec2 pos){
  vec2 cell=floor(pos);
  float seed=hash(cell);
  vec2 delta=fract(pos)-.5;
  float angle=atan(delta.y,delta.x)+seed*5.;
  angle=mod(angle+PI/6.,PI/3.)-PI/6.;
  vec2 p=vec2(cos(angle),abs(sin(angle)))*length(delta);
  float vein=abs(p.y);
  float branch=p.x-.578*p.y;
  float ribs=abs(fract(branch*13.)-.5)/13.;
  float span=min(.43-p.x,.035+.46*branch);
  vein=min(vein,max(ribs,p.y-span));
  return exp(-vein*97.)*(1.-smoothstep(.18+.24*seed,.51,length(delta)));
}
// An out-of-focus reflection of the two illuminated instrument scales.
// The faint second image is offset by the thickness of the laminate.
vec3 gauges(vec2 p){
  float x=abs(p.x);
  float y=p.y+.84-.24*(x-.57)+.37*(x-.61)*(x-.61);
  float s=(x-.36)/.44;
  float mask=smoothstep(0.,.065,s)*(1.-smoothstep(.91,1.,s));
  float fill=p.x<0.?instruments.y:instruments.z;
  float lit=1.-smoothstep(fill-.02,fill+.025,s);
  float tick=.42+.58*smoothstep(.03,.32,abs(fract(s*21.)-.5));
  float bars=exp(-abs(y)*94.)*mask*tick*(.19+.81*lit);
  bars+=.31*exp(-abs(y-.018)*150.)*mask;
  bars+=.44*exp(-abs(y+.044)*79.)*mask*lit;
  vec3 led=p.x<0.?vec3(.99,.66,.29):vec3(.37,.82,1.);
  float lamp=exp(-length(vec2(p.x-.293,y-.064)*vec2(43.,108.)));
  return led*bars+vec3(1.,.76,.32)*instruments.w*lamp;
}
vec3 canopy(vec3 scene){
  float live=1.-smoothstep(.0,.32,fall);
  vec2 p=screen-seat.xy*.69+seat.z*screen*.55;
  float rim=max(abs(p.x),abs(p.y));
  if(live<=0.||rim<.42)return scene;
  vec2 q=p*vec2(size.x/size.y,1.);
  float edge=smoothstep(.42,1.,rim);
  vec3 sheen=vec3(0.);
  // Light from the far side of the curved window spills into the rim.
  // Use wide, defocused taps to avoid a second sharp planetary limb.
  vec2 r=.5-p*(.33-.073*dot(p,p));
  vec2 d=vec2(.037,.072);
  vec3 outside=textureLod(sceneColor,r+d,0.).rgb+textureLod(sceneColor,r-d,0.).rgb
              +textureLod(sceneColor,r+vec2(-d.y,d.x),0.).rgb
              +textureLod(sceneColor,r+vec2(d.y,-d.x),0.).rgb;
  // Half-float solar samples can exceed white. Keep their sharp image
  // faint and let the wide lens reflection carry the excess light.
  sheen+=min(outside,vec3(4.))*(.015*edge*edge);
  if(bloomActive){
    vec2 curved=r+.057*p*dot(p,p);
    vec3 reflected=textureLod(bloomColor,curved,0.).rgb;
    sheen+=vec3(.062,.078,.092)*edge*edge*reflected/(1.+reflected);
  }
  if(instruments.x>.5&&p.y<-.52){
    sheen+=(gauges(p)+.34*gauges(p+vec2(.006,.019)))*.124;
  }
  float glancing=max(0.,dot(normalize(vec3(q*fov,1.)),optics.xyz));
  float glare=optics.w*smoothstep(.56,.98,glancing)*edge;
  if(glare>.001){
    // Stationary wipe arcs, trapped grit and fine scratches catch
    // sunlight only from the corresponding side of the pane.
    vec2 arc=rot(.51)*q;
    arc.y+=.19*arc.x*arc.x;
    float grease=noise(vec3(arc*vec2(3.,74.),23.));
    float smudge=smoothstep(.48,.83,noise(vec3(q*6.,7.)));
    float hair=noise(vec3(arc*vec2(11.,620.),52.));
    float dust=noise(vec3(q*214.,63.));
    float scatter=smudge*(.016+.055*grease)+.24*smoothstep(.84,.97,hair)
                 +.34*smoothstep(.87,.984,dust);
    sheen+=vec3(1.,.91,.76)*glare*scatter;
  }
  if(nearID==0&&alt<82000.){
    float heat=(1.-smoothstep(0.,82000.,alt))*smoothstep(.62,1.,rim);
    float filament=noise(vec3(q*8.,time*.42));
    sheen+=vec3(.31,.076,.016)*heat*(.36+.64*filament);
  }
  if((nearID==7||nearID==8)&&alt<1850.&&rim>.64){
    float chill=(1.-smoothstep(0.,1850.,alt))*(1.-smoothstep(.075,.31,fall));
    float fog=noise(vec3(q*9.,31.));
    float coverage=smoothstep(.83,1.04,rim+.22*(fog-.5))*chill;
    if(coverage>0.){
      float ice=fern(rot(.24)*q*3.14+fog*.39)+.66*fern(rot(.92)*q*7.5+.23+fog*.63);
      sheen+=vec3(.48,.79,.92)*coverage*(.17+.55*ice);
    }
  }
  return scene+max(vec3(0.),1.-scene)*sheen*live;
}
vec3 frost(vec3 scene,vec2 q,float rim){
  float t=smoothstep(.06,.896,fall);
  if(t<=0.)return scene;
  float cloud=fbm(vec3(q*4.,31.));
  float clump=noise(vec3(q*21.,32.));
  float boundary=mix(rim,length(screen)*.93,.61)+.43*(cloud-.54)+.17*(clump-.5);
  float front=1.18-1.09*t;
  float film=smoothstep(front-.16,front+.18,boundary);
  float crystal=fern(rot(.24)*q*3.14+cloud*.39)+.66*fern(rot(.92)*q*7.5+.23);
  float grit=noise(vec3(q*127.,17.));
  float edge=exp(-abs(boundary-front)*9.);
  float fog=film*(.27+.52*clump+.38*grit);
  vec3 tint=vec3(.52,.806,.886)*(.34+.37*cloud+incident.z*.18);
  scene=mix(scene,tint,sat(fog)*.89);
  scene+=vec3(.49,.81,.9)*(.12+.58*crystal)*(.56*edge+.32*film);
  return scene*(1.-.68*smoothstep(.52,.989,fall))*(1.-smoothstep(.971,.998,fall));
}
vec3 breach(vec3 scene,vec2 q,float aspect){
  float p=fall;
  float blast=smoothstep(.703,.788,p);
  vec2 point=q-vec2(aspect*.65,.211);
  float angle=atan(point.y,point.x);
  float r=length(point);
  float zig=noise(vec3(q*37.,1.))*.012+noise(vec3(q*11.,3.))*.045;
  float edge=abs(sin(9.*angle+1.7*r+11.*zig))*r;
  float spokes=(1.-smoothstep(.001,.019,edge))*exp(-1.7*r);
  float band=abs(fract(r*6.41+.23*sin(6.*angle)+3.42*zig)-.5);
  float web=(1.-smoothstep(.001,.031,band))*exp(-4.*r);
  float crack=smoothstep(.488,.575,p)*(spokes+.74*web);
  // Each impact has its own start time. The pits precede the main fracture.
  vec2 grid=rot(.174)*q*vec2(4.,4.7);
  vec2 id=floor(grid);
  float seed=hash(id);
  vec2 pit=fract(grid)-.16-.68*vec2(hash(id+9.),hash(id-1.));
  float size=.28+.81*pow(hash(id+27.),3.);
  float dist=length(pit)/size;
  float split=abs(sin(atan(pit.y,pit.x)*(3.+floor(4.*seed))+31.*seed+dist*3.));
  float star=exp(-split*19.)*(1.-smoothstep(.031,.212,dist));
  float chip=exp(-dist*32.)+.68*exp(-abs(dist-.046)*92.);
  float age=p-.093-.69*seed;
  float damage=step(0.,age)*(chip+star)*(.69+1.31*exp(-abs(age)*63.));
  float ice=0.;
  for(int i=0;i<3;i++){
    float k=float(i);
    vec2 path=vec2(q.x+.16*q.y+time*(4.2+1.72*k),q.y+.21*q.x);
    path*=vec2(1.9,66.)*(1.+.61*k);
    vec2 ray=fract(path)-.5;
    ice+=step(.924,hash(floor(path)))*exp(-abs(ray.x)*6.-abs(ray.y)*12.);
  }
  float hole=smoothstep(0.,.04,blast)*(1.-smoothstep(.0,.092,r-blast*(1.45+.17*sin(7.*angle)+5.*zig)));
  scene+=vec3(.58,.836,1.)*(.26+incident.z)*ice;
  scene+=vec3(.72,.88,1.)*(.73+incident.z)*(crack+.54*damage)*(1.-hole);
  if(blast>0.){
    vec2 channel=vec2(point.x,point.y-.245*point.x);
    vec3 spray=vec3(channel*vec2(1.7,6.8)+vec2(9.*time,0.),time*1.62);
    float gas=fbm(spray);
    float mist=fbm(spray*2.76+gas*2.63);
    float trail=exp(-abs(channel.y)*1.41)*smoothstep(-.063,.81,blast);
    vec3 fog=vec3(.45,.736,.958)*(.14+.78*mist+.54*gas+incident.z);
    scene=mix(scene,fog,sat((.66*hole+trail+.49*smoothstep(.8,.978,p))*gas*1.89));
    scene+=vec3(.75,.895,1.)*ice*(.58+.84*mist)*blast;
    // Airborne shards pass closer than the fractured outer pane.
    float squall=noise(vec3(channel*vec2(.83,17.)+vec2(16.*time,1.8*time),time));
    scene+=blast*vec3(.147,.229,.311)*squall*(.46+gas);
    scene=mix(scene,vec3(.87,.952,1.)*(.53+.42*gas),smoothstep(.918,1.,p));
  }
  return scene;
}
vec3 windowLight(vec3 scene,vec2 uv){
  float load=incident.x;
  float aspect=size.x/size.y;
  vec2 q=screen*vec2(aspect,1.);
  float rim=max(abs(screen.x),abs(screen.y));
  float stress=fall*fall;
  // Off-axis laminations catch a little reflected light close to the rim.
  float scratch=noise(vec3(q*vec2(8.,336.),41.));
  scene+=vec3(.029,.049,.067)*smoothstep(.62,1.,rim)*scratch*load;
  if(nearID==5){
    vec2 arc=screen*(stress*.017+incident.y*.004)*rim*rim;
    vec3 bent=texture(sceneColor,uv+arc).rgb;
    bent.r=texture(sceneColor,uv+1.25*arc).r;
    scene=mix(scene,bent,stress);
    scene+=vec3(.41,.52,.68)*incident.y*stress*.18;
    return scene*(1.-smoothstep(.974,.981,fall));
  }
  if(nearID==0){
    float heat=load*.17+.83*fall;
    vec3 steam=vec3(q*5.6,time*2.1);
    float eddy=fbm(steam);
    float curl=fbm(steam*1.77+eddy*3.);
    vec2 warp=(vec2(eddy,curl)-.5)*heat*(.025+.14*rim);
    vec3 glass=texture(sceneColor,uv+warp).rgb;
    glass.b=texture(sceneColor,uv+1.48*warp).b;
    float hot=heat*(.28+rim*.71+.32*eddy);
    vec3 seam=vec3(1.,.28,.049)*exp(-78.*abs(curl-.62))*smoothstep(.4,1.,hot);
    scene=mix(scene,glass,load)+seam+.26*pow(hot,4.)*vec3(1.31,.846,.29);
    return mix(scene,vec3(1.),smoothstep(.773,.986,fall));
  }
  if(nearID==6){
    // Short lateral smear at the two structural breaks.
    float shock=incident.y;
    vec2 stepUV=vec2(.026,.008)*shock;
    scene=mix(scene,.48*texture(sceneColor,uv+stepUV).rgb+.52*texture(sceneColor,uv-stepUV).rgb,shock*.59);
    return scene+shock*vec3(.42,.24,.061)*exp(-length(q-vec2(-.64,.3))*.94);
  }
  if(nearID==7)return frost(scene,q,rim);
  if(nearID==8)return mix(scene,breach(scene,q,aspect),load);
  return scene;
}
