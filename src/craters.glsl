// Rocky terrain shared by Mercury, Mars and the Moon. Distances in km.
uniform sampler2D blockMap;
uniform int impactReady;
uniform vec3 impactEast,impactPole;
uniform vec4 impactTile[6];
// Gently bend the larger impact fields over several tile widths.
vec2 basinUV(vec2 uv){
  return uv+.045*sin(uv.yx*vec2(3.04,2.73)+vec2(4.89,25.95));
}
// Resolve individual smaller craters as soon as their rims cover a few
// pixels. The same projection and crater atlas drive surface displacement.
vec3 impactDetail(vec3 n,vec3 pole,float radius,float pixelKm,float roughness,inout vec3 slope){
  vec3 E=normalize(cross(vec3(0,1,0),pole)),N=cross(pole,E);
  float d=max(.8,1.+dot(n,pole));
  float k=max(.8,1.-dot(normalize(center[nearID]),pole))/d;
  vec2 z=impactTile[0].zw*k;
  vec2 uv=basinUV(mat2(z.x,z.y,-z.y,z.x)*vec2(dot(n,E),dot(n,N))*radius);
  float du=max(1./1536.,pixelKm*length(z)*.82);
  float lod=log2(du*1536.);
  vec2 a=vec2(du,0.);
  vec4 m=textureLod(terrainMap,uv,lod);
  float west=relief(textureLod(terrainMap,uv-a,lod));
  float east=relief(textureLod(terrainMap,uv+a,lod));
  float north=relief(textureLod(terrainMap,uv+a.yx,lod));
  float south=relief(textureLod(terrainMap,uv-a.yx,lod));
  float gain=(1.-smoothstep(.38,3.4,pixelKm))*roughness;
  vec2 delta=vec2(west-east,south-north)*gain*3.5/(256.*du);
  vec3 tangent=E-(n+pole)*dot(n,E)/d;
  slope+=delta.x*tangent+delta.y*cross(n,tangent);
  float ao=(4.*relief(m)-west-east-north-south)*gain/(256.*du);
  return vec3(clamp(1.+gain*((nearID==4?m.a:m.b)-.45)+1.25*ao,.6,1.35));
}
float rockHeight(int id,vec2 uv,float lod){
  return id==4?marsHeight(uv,lod):id==9?moonHeight(uv,lod):mercHeight(uv,lod);
}
vec3 craterOrbit(int id,vec3 n,vec3 rd,vec3 light,float rangeKm){
  bool lunar=id==9,mars=id==4;
  float radius=mars?marsRadius:lunar?moonRadius:mercuryRadius;
  vec3 q=mars?n*marsAxes:lunar?n*moonAxes:n*mercuryAxes;
  float mu=sat(dot(n,-rd)),sunUp=dot(n,light);
  vec2 uv=sphereUV(q);
  if(id==1&&impactReady==0)return mercLight(vec3(texture(map1,uv).r),n,rd,light,sunUp,1.,1.);
  float width=mars?float(textureSize(map4,0).x):lunar?float(textureSize(map9,0).x):float(textureSize(mercuryDEM,0).x);
  vec2 texel=vec2(1.,2.)/width;
  float dx=2.*PI*radius*texel.x;
  float footprint=2.*fov*max(.001,rangeKm)/size.y;
  float lod=max(0.,log2(footprint/dx)-.55);
  // At grazing angles a pixel covers a much larger patch of the surface.
  if(lunar||mars)lod=max(0.,log2(footprint/(max(.05,mu)*dx))-.42);
  float cosLat=max(.06,length(q.xz));
  vec2 offset=texel*exp2(lod)*vec2(1./cosLat,1.);
  vec2 u=vec2(offset.x,0),v=vec2(0,offset.y);
  float h=rockHeight(id,uv,lod);
  float west=rockHeight(id,uv-u,lod),east=rockHeight(id,uv+u,lod);
  float north=rockHeight(id,uv-v,lod),south=rockHeight(id,uv+v,lod);
  float span=dx*exp2(lod);
  vec3 E=normalize(vec3(q.z,0.,-q.x)+vec3(.000001,0,0));
  if(lunar)E=moonAxes*E;
  if(mars)E=marsAxes*E;
  if(id==1)E=mercuryAxes*E;
  vec3 N=cross(n,E);
  vec3 slope=(E*(west-east)+N*(south-north))*((lunar?1.31:1.75)/span);
  float concavity=(west+east+north+south-4.*h)/span;
  float ao=clamp(.96-.8*concavity,.35,1.);
  vec3 albedo=(mars?marsRock(uv,lod):lunar?moonRock(uv,lod):mercRock(uv,lod))*clamp(1.-.6*concavity,.7,1.28);
  float pixelKm=footprint*inversesqrt(max(mu,.14));
  if(nearID==id&&(mars||impactReady!=0)&&pixelKm<3.4&&(lunar||sunUp>-.08))
    albedo*=impactDetail(n,impactPole,radius,pixelKm,mars?.72:lunar?lunarRoughness(albedo.g):1.,slope);
  vec3 normal=normalize(n+slope);
  float visibility=1.;
  if(sunUp<.6&&sunUp>-.08){
    vec2 ds=vec2(dot(light,E),-dot(light,N))*offset;
    // Test increasingly distant ridges towards the sun, including curvature.
    for(int i=0;i<4;i++){
      float k=exp2(float(i));
      float dh=(rockHeight(id,uv+ds*k,lod+.55*float(i))-h)*(lunar?2.13:2.8);
      float d=span*k;
      visibility=min(visibility,smoothstep(-.08,.07,sunUp+.5*d/radius-dh/d));
    }
  }
  if(mars)return marsLight(albedo,normal,n,rd,light,visibility,ao);
  if(lunar)return moonLight(albedo,normal,rd,light,n,visibility,1.,ao);
  return mercLight(albedo,normal,rd,light,sunUp,visibility,ao);
}

// Local p is in kilometres along the tangent plane. Keep the large-scale
// height and the small impact fields attached to the same point on the globe.
float localRadius,roughness,datum;
// Use the same double-precision projection as the landing gear.
uniform vec2 impactUV,basinOrigin;
mat2 impactJacobian;
mat3 mapFrame;
vec2 gridOrigin,basinPhase;
mat3 gridFrame;
float gridD;
vec3 impactBase;
vec2 demSize,demFraction,demOrigin;
vec4 demCorners;
float displacement;
float sag(vec2 p){return sphereDrop(dot(p,p),localRadius);}
// Difference of two stereographic projections, without subtracting two
// planet-sized coordinates. Also valid on the far side of the projection.
vec2 gridOffset(vec2 p){
  vec3 delta=gridFrame*vec3(p,-sag(p));
  float d=max(.8,gridD);
  float change=max((.8-d)*localRadius,delta.z+min(0.,gridD-.8)*localRadius);
  return (delta.xy-gridOrigin*(change/d))*(d/(d+change/localRadius));
}
vec2 tileUV(vec2 p,vec4 tile){
  vec2 delta=mat2(tile.z,tile.w,-tile.w,tile.z)*p;
  if(tile.w!=0.)return tile.xy+delta;
  // Largest layer only. Start at the wrapped double-precision origin
  // and add the sine difference, preserving centimetres in cast shadows.
  vec2 halfStep=delta.yx*vec2(1.52,1.365);
  return basinOrigin+delta+.09*cos(basinPhase+halfStep)*sin(halfStep);
}
float bilinearHeight(vec4 corners,vec2 f){
  return mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
}
// On some GPUs filtering a packed height quantizes the result. A small
// step on the 256 km tile casts long false shadows. Interpolate decoded
// heights in high precision, explicitly wrapping the four texels at seams.
vec4 localTexel(vec2 uv){
  ivec2 dim=textureSize(terrainMap,0);
  vec2 q=fract(uv)*vec2(dim)-.5;
  vec2 f=fract(q);
  ivec2 a=ivec2(floor(q)),b=a+1;
  a+=ivec2(lessThan(a,ivec2(0)))*dim;
  b-=ivec2(greaterThanEqual(b,dim))*dim;
  vec4 top=mix(texelFetch(terrainMap,a,0),texelFetch(terrainMap,ivec2(b.x,a.y),0),f.x);
  vec4 bottom=mix(texelFetch(terrainMap,ivec2(a.x,b.y),0),texelFetch(terrainMap,b,0),f.x);
  return mix(top,bottom,f.y);
}
float localHeight(vec2 uv){return relief(localTexel(uv));}
float impact(vec2 p,vec4 tile,float lod){
  vec2 uv=tileUV(p,tile);
  // Hand back to hardware filtering as the pixel footprint approaches
  // a texel. Blend across one octave so no ring appears during descent.
  float h;
  if(lod<=-2.)h=localHeight(uv);
  else{
    h=relief(textureLod(terrainMap,uv,max(lod,0.)));
    if(lod< -1.)h=mix(localHeight(uv),h,smoothstep(-2.,-1.,lod));
  }
  return (h*44.-26.)/1536.;
}
float blocks(vec2 p,vec4 tile,float lod){
  return (relief(textureLod(blockMap,tileUV(p,tile),lod))*32.-4.)/1024.;
}
// The local ray needs four exact heights, not four filtered atlas
// lookups. Wrap longitude and clamp latitude inside the elevation layer.
vec4 demSamples(sampler2D field,ivec2 a,ivec2 b){
  return vec4(texelFetch(field,a,0).r,texelFetch(field,ivec2(b.x,a.y),0).r,
              texelFetch(field,ivec2(a.x,b.y),0).r,texelFetch(field,b,0).r);
}
vec4 demCell(vec2 cell){
  ivec2 dim=ivec2(demSize);
  ivec2 a=ivec2(cell),b=a+1;
  a.x=(a.x+dim.x)%dim.x;
  b.x=a.x+1==dim.x?0:a.x+1;
  a.y=clamp(a.y,0,dim.y-1);
  b.y=clamp(b.y,0,dim.y-1);
  if(nearID==1)return demSamples(mercuryDEM,a,b)*10.2-5.44;
  a.y+=dim.y;
  b.y+=dim.y;
  if(nearID==9)return hasElevation(map9)?demSamples(map9,a,b)*21.-10.:vec4(0);
  if(!hasElevation(map4))return vec4(0);
  vec4 h=demSamples(map4,a,b);
  return 18.*h-8.5+48.*max(vec4(0),h-.75);
}
void impactFrame(vec3 axis,vec3 north){
  bool lunar=nearID==9;
  bool mars=nearID==4;
  localRadius=mars?marsRadius:lunar?moonRadius:mercuryRadius;
  mat3 axes=mars?marsAxes:lunar?moonAxes:mat3(1.);
  vec3 q=axis*axes;
  mapFrame=mat3(impactEast*axes,north*axes,q);
  vec3 e=axes*normalize(vec3(q.z,0.,-q.x)+vec3(.000001,0,0));
  vec3 s=cross(e,axis);
  vec2 fac=vec2(.5/max(.025,length(q.xz)),1.)/(PI*localRadius);
  impactJacobian=mat2(vec2(dot(impactEast,e),dot(impactEast,s))*fac,vec2(dot(north,e),dot(north,s))*fac);
  vec3 E=normalize(cross(vec3(0,1,0),impactPole));
  mat3 projection=mat3(E,cross(impactPole,E),impactPole);
  gridFrame=transpose(projection)*mat3(impactEast,north,axis);
  gridOrigin=gridFrame[2].xy;
  gridD=1.+gridFrame[2].z;
  // Interpolate the actual four samples of the current DEM cell in local
  // texel space. A plane fitted around the moving eye tilted whole ridges.
  float width=float(mars?textureSize(map4,0).x:lunar?textureSize(map9,0).x:textureSize(mercuryDEM,0).x);
  demSize=vec2(width,.5*width);
  vec2 uv=impactUV*demSize-.5;
  demFraction=fract(uv);
  demOrigin=floor(uv);
  demCorners=demCell(demOrigin);
  datum=bilinearHeight(demCorners,demFraction);
  roughness=mars?mix(.61,1.16,smoothstep(-4.,3.,datum)):lunar?lunarRoughness(moonRock(impactUV,2.).g):1.;
  basinPhase=impactTile[0].yx*vec2(3.04,2.73)+vec2(4.89,25.95);
  for(int i=0;i<3;i++)impactBase[i]=impact(vec2(0),impactTile[i],-2.);
}
float elevationDelta(vec2 p){
  vec2 f=demFraction+demSize*(impactJacobian*p);
  if(abs(mapFrame[2].y)>.90||dot(p,p)>16.){
    vec2 uv=sphereUV(mapFrame*vec3(p/localRadius,1.-sag(p)/localRadius));
    f=uv*demSize-.5-demOrigin;
  }
  // Keep the same interpolation on both sides of every cell boundary.
  // The cell below the ship is already cached for the whole ray.
  vec2 cell=floor(f);
  vec4 corners=demCorners;
  if(any(notEqual(cell,vec2(0))))corners=demCell(demOrigin+cell);
  float z=bilinearHeight(corners,f-cell);
  return (nearID==4?1.26:nearID==9?1.36:1.6)*(z-datum);
}
// Use a wider baseline for normals from the two broad relief fields.
// Their UVs span entire basins and cannot resolve a centimetre offset.
float hillsHeight(vec2 p,float rangeKm,float l){
  float h=(impact(p,impactTile[0],l+2.55)-impactBase.x)*163.;
  if(rangeKm<85.)
    h+=(impact(p,impactTile[1],l+6.5)-impactBase.y)*8.3*(1.-smoothstep(40.,85.,rangeKm))*(nearID==4?1.46:1.);
  return h*roughness;
}
float smallRelief(vec2 p,float rangeKm,float l){
  bool lunar=nearID==9;
  float reliefKm=0.;
  if(rangeKm<6.)
    reliefKm+=(impact(p,impactTile[2],l+10.6)-impactBase.z)*.37*(1.-smoothstep(2.,6.,rangeKm));
  float h=reliefKm*roughness;
  if(nearID==4&&rangeKm<7.){
    float dune=textureLod(terrainMap,tileUV(p,impactTile[2]),max(0.,l+10.6)).b;
    h+=.0056*dune*(1.-smoothstep(2.,7.,rangeKm));
  }
  // Mars has its own erosion and dune field even before the shared
  // background worker has delivered its optional small boulders.
  if(impactReady==0)return h;
  if(rangeKm<.34)
    h+=blocks(p,impactTile[3],max(0.,l+13.1))*(nearID==4?.064:lunar?.044:.062)*(1.-smoothstep(.16,.34,rangeKm));
  if(rangeKm<.055)
    h+=blocks(p,impactTile[4],max(0.,l+16.5))*(nearID==4?.0032:lunar?.0027:.0053)*(1.-smoothstep(.018,.055,rangeKm));
  return h;
}
float fineRelief(vec2 p,float rangeKm,float pixelKm){
  vec2 projected=gridOffset(p);
  float l=log2(max(.00000001,pixelKm));
  float h=smallRelief(projected,rangeKm,l);
  h+=hillsHeight(projected,rangeKm,l);
  return h;
}
float fineRelief(vec2 p,float rangeKm){
  return fineRelief(p,rangeKm,rangeKm*2.*fov/size.y);
}
float impactDatum(){
  return fineRelief(vec2(0),0.);
}
float impactTerrain(vec2 p,float rangeKm){
  return (elevationDelta(p)+fineRelief(p,rangeKm))*displacement-sag(p);
}
// A single DEM sample spans kilometres. Estimate its derivative
// across that scale, then add the small-scale slopes at screen resolution.
// Using the pixel spacing for both leaves a visible grid on the crater walls.
vec2 reliefDelta(vec2 p,vec2 offset,float t,float span,vec3 heights){
  float coarse=elevationDelta(p+offset*span)-heights.x;
  float l=log2(max(.00000001,t*2.*fov/size.y));
  float fine=smallRelief(gridOffset(p+offset),t,l)-heights.y;
  float large=coarse/span;
  float width=max(1.,.002/length(offset));
  float broad=hillsHeight(gridOffset(p+offset*width),t,l);
  large+=(broad-heights.z)/width;
  return vec2(large+fine,large);
}
// Intersect the terrain along the viewing ray, then refine the first crossing.
float impactTrace(vec3 ray,float h){
  float t=.00015,prev=0.,above=alt+.003;
  float bound=nearID==4?24.:9.;
  if(alt>bound){
    if(ray.y>=0.)return -1.;
    t=(alt-bound)/(-ray.y);
  }
  // At low altitude the height under the camera is already known. Take
  // the same first clearance step without evaluating six layers at 15 cm.
  if(alt>.008&&alt<1.&&displacement==1.){
    float slope=(detail==0?.68:.86)+(nearID==4?.34:0.);
    t=above/max(.35,slope-ray.y);
  }
  for(int i=0;i<132;i++){
    vec2 p=ray.xz*t;
    vec2 projected=gridOffset(p);
    float l=log2(max(1.e-8,t*2.*fov/size.y));
    float base=elevationDelta(p)+hillsHeight(projected,t,l);
    float gap=h+ray.y*t+sag(p)-base*displacement;
    // 12-bit small relief spans at most 12.3 m, dunes 5.6 m and
    // both block layers together 2.2 m. Reject only definitely empty air.
    if(gap>.045)gap-=.021;
    else gap-=smallRelief(projected,t,l)*displacement;
    if(gap<=0.){
      // The final interpolation resolves the crossing once the bracket
      // projects to a fraction of a pixel. More samples only add GPU work.
      float tolerance=max(.000001,t*fov/size.y*.55);
      for(int j=0;j<7;j++){
        if(t-prev<tolerance||(detail==0&&j==4))break;
        // Intersect the chord first. Most rays finish in one or two
        // samples on a facet. Keep a shrinking bracket at a sharp rim.
        float ratio=above/max(above-gap,1.e-9);
        float limit=j==0?.01:.22;
        float m=mix(prev,t,clamp(ratio,limit,1.-limit));
        float dh=h+ray.y*m-impactTerrain(ray.xz*m,m);
        if(abs(dh)<tolerance*max(.06,-ray.y)*.42)return m;
        if(dh>0.){prev=m;above=dh;}
        else{t=m;gap=dh;}
      }
      return surfaceHit(prev,t,above,gap);
    }
    if(t>350.||gap>12.&&ray.y>=0.)break;
    prev=t;above=gap;
    float growth=detail==0?.041:.018;
    // Grazing approaches need closer samples to resolve successive ridges.
    if(nearID!=1)growth*=1.-.74*smoothstep(3.,20.,t);
    if(gap<.03&&abs(ray.y)<.25)growth*=.56;
    growth+=(nearID==4?.066:.12)*smoothstep(59.,120.,float(i));
    float safety=detail==0?.68:.86;
    if(nearID==4)safety+=.34;
    // Keep small steps among nearby rocks and at grazing crests. When
    // the ray is clear of the ridges allow a longer stride across air.
    float clear=smoothstep(.012,.065,gap);
    float steep=smoothstep(.08,.38,-ray.y);
    safety*=1.-(.32+.22*steep)*clear;
    float stepSize=max(t*growth+.000045,gap/max(.35,safety-ray.y));
    if(nearID==4&&t>.18&&abs(ray.y)<.27&&gap<1.4){
      // A coarse jump over one crest produces isolated pixels of sky
      // along the skyline. Limit the stride while crossing a valley.
      stepSize=min(stepSize,t*(detail==0?.11:.072)+.065);
    }
    t+=stepSize;
  }
  return -1.;
}
// Trace sunlight back over the actual rim. Use the angular height of the
// blocker instead of a fixed bias so rocks and mountain ridges both cast.
float impactShade(vec2 point,float h,vec3 sunDir,float rangeKm,float e,vec2 macroSlope,float detailHeight){
  if(sunDir.y<-.065)return 0.;
  // At the zenith only near-vertical walls can block the sun. Retain
  // local normal lighting and cavity occlusion as cast shadows shorten.
  float overhead=smoothstep(.90,.97,sunDir.y);
  if(overhead>=1.)return 1.;
  float visibility=1.;
  float d=e*1.7;
  for(int i=0;i<16;i++){
    if(d>65.||d*sunDir.y>8.||visibility<.005||(detail==0&&i==10))break;
    // Within the two-metre normal footprint use its tangent plane for
    // the broad slopes and still trace individual grains and boulders.
    vec2 p=point+sunDir.xz*d;
    float z;
    if(d<.002){
      float l=log2(max(.00000001,(rangeKm+d)*2.*fov/size.y));
      float fine=smallRelief(gridOffset(p),rangeKm+d,l);
      z=h+(fine-detailHeight-dot(macroSlope,sunDir.xz)*d)*displacement;
    }else z=impactTerrain(p,rangeKm+d);
    float clearance=sunDir.y+(h-z+.25*e)/d;
    visibility=min(visibility,smoothstep(-.055,.065,clearance));
    float spacing=detail==0?2.58:1.95;
    if(nearID!=1)spacing=mix(spacing,detail==0?2.01:1.56,smoothstep(2.,32.,rangeKm));
    d*=spacing;
  }
  return mix(visibility,1.,overhead);
}
vec3 impactSurface(vec3 rd,vec3 axis,vec3 light,vec3 skyCol,float weight,out float rangeKm){
  rangeKm=-1.;
  vec3 north=cross(axis,impactEast);
  mat3 localToWorld=mat3(impactEast,axis,north);
  vec3 ray=rd*localToWorld;
  if(ray.y>.76)return skyCol;
  impactFrame(axis,north);
  displacement=weight;
  float h=alt+weight*(.003+impactDatum());
  float t=impactTrace(ray,h);
  rangeKm=t;
  if(t<0.)return skyCol;
  groundRange=t*1000.;
  vec2 p=ray.xz*t;
  // The two material scales share the exact depth, radial and map location.
  // Only orbital shading remains by the time displacement starts fading.
  vec3 radial=normalize(axis*(localRadius+h)+rd*t);
  float distant=smoothstep(42.,110.,t);
  vec3 orbitColor=vec3(0);
  if(distant>0.)orbitColor=craterOrbit(nearID,radial,rd,light,t);
  if(distant>=1.)return orbitColor;
  float footprint=2.*t*fov/size.y;
  float e=max(.000014,footprint*.89);
  vec2 x=vec2(e,0.);
  bool lunar=nearID==9;
  bool mars=nearID==4;
  float texelKm=2.*PI*localRadius/demSize.x;
  float span=max(1.,.62*texelKm/e);
  vec2 projected=gridOffset(p);
  float l=log2(max(.00000001,footprint));
  float broad=hillsHeight(projected,t,l);
  vec3 heights=vec3(elevationDelta(p),smallRelief(projected,t,l),broad);
  float z=(heights.x+heights.y+heights.z)*displacement-sag(p);
  vec2 left=reliefDelta(p,-x,t,span,heights),right=reliefDelta(p,x,t,span,heights);
  vec2 top=reliefDelta(p,x.yx,t,span,heights),bottom=reliefDelta(p,-x.yx,t,span,heights);
  vec2 gradient=vec2(left.x-right.x,bottom.x-top.x)/e*.5;
  vec2 macroSlope=vec2(left.y-right.y,bottom.y-top.y)/e*.5;
  float cavity=(left.x+right.x+top.x+bottom.x)/e;
  float ao=clamp(.98-.39*cavity,.3,1.);
  vec3 localLight=light*localToWorld;
  float elevation=localLight.y+dot(localLight.xz,p)/localRadius;
  bool night=lunar&&elevation<-.065;
  // Only trace the dominant light. On the night side favour the blue
  // reflected light from Earth, including occlusion by nearby boulders.
  vec3 source=night?moonAxes[2]*localToWorld:localLight;
  float visibility=impactShade(p,z,source,t,e,macroSlope,heights.y)*shipShadow(rd,night?moonAxes[2]:light,t);
  vec2 uv=sphereUV(mars?radial*marsAxes:lunar?radial*moonAxes:radial);
  vec3 col=mars?marsRock(uv,0.):lunar?moonRock(uv,0.):mercRock(uv,0.);
  vec4 large=textureLod(terrainMap,tileUV(projected,impactTile[0]),max(0.,l+2.55));
  vec4 hills=textureLod(terrainMap,tileUV(projected,impactTile[1]),max(0.,l+6.5));
  vec4 small=textureLod(terrainMap,tileUV(projected,impactTile[2]),max(0.,l+10.6));
  float mask=mars?large.a+hills.a+small.a:large.b+hills.b+small.b;
  float frost=mars?smoothstep(.41,.71,col.b):0.;
  if(mars||impactReady!=0)col*=clamp(1.+(mars?.49:.92)*(mask-1.35)*roughness,.58,1.45);
  if(mars){
    float rock=smoothstep(.13,.72,length(gradient));
    vec3 sand=mix(col,vec3(.685,.383,.228),.22+.39*small.b);
    // Exposed benches follow the local elevation and eroded rock face.
    float bed=large.r*46.+hills.r*18.+small.r*3.6+.27*small.b;
    float bedding=sin(bed*6.28318)+.38*sin(bed*17.8);
    float seams=smoothstep(.9,1.28,bedding)*(1.-smoothstep(.2,1.7,footprint));
    vec3 strata=col*(.576+.43*hills.a+.14*small.a-.18*seams);
    col=mix(mix(sand,strata,rock),col,frost);
  }
  if(t<.55&&impactReady!=0){
    vec3 rock=textureLod(blockMap,tileUV(projected,impactTile[3]),max(0.,l+13.1)).rgb;
    vec3 grit=textureLod(blockMap,tileUV(projected,impactTile[4]),max(0.,l+16.5)).rgb;
    vec3 fines=textureLod(blockMap,tileUV(projected,impactTile[5]),max(0.,l+19.6)).rgb;
    // Darker fragments mixed into the finer, slightly warmer ejecta.
    float close=1.-smoothstep(.23,.55,t);
    float outcrop=smoothstep(.158,.31,relief(vec4(rock,1.)));
    float face=sat(length(gradient)*1.17);
    // Pale chips at the shoulders and dark contact rubble at the foot.
    col*=1.+close*(outcrop*(.32*(rock.b-.4)+.115*face)
      -.19*face*(1.-outcrop)*smoothstep(.123,.16,relief(vec4(rock,1.))));
    if(mars)marsDust(col,gradient,rock,grit,fines,tileUV(projected,impactTile[4]),t,footprint,frost);
    else if(lunar)lunarDust(col,gradient,rock,grit,fines,close);
    else{
      float mineral=rock.b-.45;
      col*=vec3(1.)+mineral*vec3(.24,.075,-.19)*close;
      col*=mix(1.,clamp(.98+mineral*.91+(grit.b-.45)*.79+(fines.b-.45)*1.12,.43,1.61),close);
      gradient+=vec2(fines.b-.45,grit.b-.45)*(.57*close);
    }
  }
  vec3 n=normalize(radial+localToWorld*vec3(gradient.x,0.,gradient.y));
  col*=.93+.07*ao;
  float earthVisibility=mix(mix(.32,1.,visibility),1.,smoothstep(-.135,-.065,elevation));
  vec3 lit=mars?marsLight(col,n,radial,rd,light,visibility,ao):lunar?moonLight(col,n,rd,light,radial,visibility,earthVisibility,ao)
                :mercLight(col,n,rd,light,elevation,visibility,ao);
  lit+=localLamps(rd,n,t,col*ao);
  return mix(lit,orbitColor,distant);
}
