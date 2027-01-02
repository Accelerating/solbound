// Local p is in kilometres along the tangent plane. Keep the large-scale
// height and the small impact fields attached to the same point on the globe.
var<private> localRadius: f32;
var<private> roughness: f32;
var<private> datum: f32;
// Use the same double-precision projection as the landing gear.
var<private> impactJacobian: mat2x2f;
var<private> mapFrame: mat3x3f;
var<private> gridOrigin: vec2f;
var<private> basinPhase: vec2f;
var<private> gridFrame: mat3x3f;
var<private> gridD: f32;
var<private> impactBase: vec3f;
var<private> demSize: vec2f;
var<private> demFraction: vec2f;
var<private> demOrigin: vec2f;
var<private> demCorners: vec4f;
var<private> displacement: f32;
fn sag(p: vec2f) -> f32 {
  return sphereDrop(dot(p,p),localRadius);
}

// Difference of two stereographic projections, without subtracting two
// planet-sized coordinates. Also valid on the far side of the projection.
fn gridOffset(p: vec2f) -> vec2f {
  let delta: vec3f = gridFrame*vec3f(p,-sag(p));
  var d: f32 = max(.8,gridD);
  let change: f32 = max((.8 - d)*localRadius,delta.z + min(0.,gridD - .8)*localRadius);
  return (delta.xy - gridOrigin*(change/d))*(d/(d + change/localRadius));
}

fn tileUV(p: vec2f, tile: vec4f) -> vec2f {
  let delta: vec2f = mat2x2f(tile.z,tile.w,-tile.w,tile.z)*p;
  if(tile.w!=0.){
    return tile.xy + delta;
  }
  // Largest layer only. Start at the wrapped double-precision origin
  // and add the sine difference, preserving centimetres in cast shadows.
  let halfStep: vec2f = delta.yx*vec2f(1.52,1.365);
  return uFrame.basinOrigin + delta + .09*cos(basinPhase + halfStep)*sin(halfStep);
}

fn bilinearHeight(corners: vec4f, f: vec2f) -> f32 {
  return mix(mix(corners.x,corners.y,f.x),mix(corners.z,corners.w,f.x),f.y);
}

fn impact(p: vec2f, tile: vec4f, lod: f32) -> f32 {
  let uv: vec2f = tileUV(p,tile);
  // Hand back to hardware filtering as the pixel footprint approaches
  // a texel. Blend across one octave so no ring appears during descent.
  var h: f32;
  if(lod<=-2.){
    h = localHeight(uv);
  }else{
    h = relief(textureSampleLevel(terrainMap,tiled,uv,max(lod,0.)));
    if(lod<-1.){
      h = mix(localHeight(uv),h,smoothstep(-2.,-1.,lod));
    }
  }
  return (h*44. - 26.)/1536.;
}

fn blocks(p: vec2f, tile: vec4f, lod: f32) -> f32 {
  return (relief(textureSampleLevel(blockMap,tiled,tileUV(p,tile),lod))*32. - 4.)/1024.;
}

// The local ray needs four exact heights, not four filtered atlas
// lookups. Wrap longitude and clamp latitude inside the elevation layer.
fn demSamples(field: texture_2d<f32>, a: vec2i, b: vec2i) -> vec4f {
  return vec4f(textureLoad(field,a,0).r,textureLoad(field,vec2i(b.x,a.y),0).r,textureLoad(field,vec2i(a.x,b.y),0).r,textureLoad(field,b,0).r);
}

fn demCell(cell: vec2f) -> vec4f {
  let dim: vec2i = vec2i(demSize);
  var a: vec2i = vec2i(cell);
  var b: vec2i = a + vec2i(1);
  a.x = (a.x + dim.x)%dim.x;
  b.x = select(a.x + 1,0,a.x + 1==dim.x);
  a.y = clamp(a.y,0,dim.y - 1);
  b.y = clamp(b.y,0,dim.y - 1);
  if(uFrame.nearID==1){
    return demSamples(mercuryDEM,a,b)*10.2 - vec4f(5.44);
  }
  a.y += dim.y;
  b.y += dim.y;
  if(uFrame.nearID==9){
    return select(vec4f(0),demSamples(map9,a,b)*21. - vec4f(10.),hasElevation(map9));
  }
  if(!hasElevation(map4)){
    return vec4f(0);
  }
  var h: vec4f = demSamples(map4,a,b);
  return 18.*h - vec4f(8.5) + 48.*max(vec4f(0),h - vec4f(.75));
}

fn impactFrame(axis: vec3f, north: vec3f) {
  let lunar: bool = uFrame.nearID==9;
  let mars: bool = uFrame.nearID==4;
  localRadius = select(select(mercuryRadius,moonRadius,lunar),marsRadius,mars);
  let axes: mat3x3f = chooseAxes(chooseAxes(mat3x3f(1.,0.,0.,0.,1.,0.,0.,0.,1.),uFrame.moonAxes,lunar),uFrame.marsAxes,mars);
  let q: vec3f = axis*axes;
  mapFrame = mat3x3f(uFrame.impactEast*axes,north*axes,q);
  let e: vec3f = axes*normalize(vec3f(q.z,0.,-q.x) + vec3f(.000001,0,0));
  let s: vec3f = cross(e,axis);
  let fac: vec2f = vec2f(.5/max(.025,length(q.xz)),1.)/vec2f((PI*localRadius));
  impactJacobian = mat2x2f(vec2f(dot(uFrame.impactEast,e),dot(uFrame.impactEast,s))*fac,vec2f(dot(north,e),dot(north,s))*fac);
  let E: vec3f = normalize(cross(vec3f(0,1,0),uFrame.impactPole));
  let projection: mat3x3f = mat3x3f(E,cross(uFrame.impactPole,E),uFrame.impactPole);
  gridFrame = transpose(projection)*mat3x3f(uFrame.impactEast,north,axis);
  gridOrigin = gridFrame[2].xy;
  gridD = 1. + gridFrame[2].z;
  // Interpolate the actual four samples of the current DEM cell in local
  // texel space. A plane fitted around the moving eye tilted whole ridges.
  let width: f32 = f32(select(select(vec2i(textureDimensions(mercuryDEM,0)).x,vec2i(textureDimensions(map9,0)).x,lunar),vec2i(textureDimensions(map4,0)).x,mars));
  demSize = vec2f(width,.5*width);
  let uv: vec2f = uFrame.impactUV*demSize - vec2f(.5);
  demFraction = fract(uv);
  demOrigin = floor(uv);
  demCorners = demCell(demOrigin);
  datum = bilinearHeight(demCorners,demFraction);
  roughness = select(select(1.,lunarRoughness(moonRock(uFrame.impactUV,2.).g),lunar),mix(.61,1.16,smoothstep(-4.,3.,datum)),mars);
  basinPhase = uFrame.impactTile[0].yx*vec2f(3.04,2.73) + vec2f(4.89,25.95);
  for(var i=0; i<3; i++){
    impactBase[i] = impact(vec2f(0),uFrame.impactTile[i],-2.);
  }
}

fn elevationDelta(p: vec2f) -> f32 {
  var f: vec2f = demFraction + demSize*(impactJacobian*p);
  if((abs(mapFrame[2].y)>.90 || dot(p,p)>16.)){
    let uv: vec2f = sphereUV(mapFrame*vec3f(p/vec2f(localRadius),1. - sag(p)/localRadius));
    f = uv*demSize - vec2f(.5) - demOrigin;
  }
  // Keep the same interpolation on both sides of every cell boundary.
  // The cell below the ship is already cached for the whole ray.
  let cell: vec2f = floor(f);
  var corners: vec4f = demCorners;
  if(any(cell!=vec2f(0))){
    corners = demCell(demOrigin + cell);
  }
  var z: f32 = bilinearHeight(corners,f - cell);
  return (select(select(1.6,1.36,uFrame.nearID==9),1.26,uFrame.nearID==4))*(z - datum);
}

// Use a wider baseline for normals from the two broad relief fields.
// Their UVs span entire basins and cannot resolve a centimetre offset.
fn hillsHeight(p: vec2f, rangeKm: f32, l: f32) -> f32 {
  var h: f32 = (impact(p,uFrame.impactTile[0],l + 2.55) - impactBase.x)*163.;
  if(rangeKm<85.){
    h += (impact(p,uFrame.impactTile[1],l + 6.5) - impactBase.y)*8.3*(1. - smoothstep(40.,85.,rangeKm))*(select(1.,1.46,uFrame.nearID==4));
  }
  return h*roughness;
}

fn smallRelief(p: vec2f, rangeKm: f32, l: f32) -> f32 {
  let lunar: bool = uFrame.nearID==9;
  var reliefKm: f32 = 0.;
  if(rangeKm<6.){
    reliefKm += (impact(p,uFrame.impactTile[2],l + 10.6) - impactBase.z)*.37*(1. - smoothstep(2.,6.,rangeKm));
  }
  var h: f32 = reliefKm*roughness;
  if((uFrame.nearID==4 && rangeKm<7.)){
    let dune: f32 = textureSampleLevel(terrainMap,tiled,tileUV(p,uFrame.impactTile[2]),max(0.,l + 10.6)).b;
    h += .0056*dune*(1. - smoothstep(2.,7.,rangeKm));
  }
  // Mars has its own erosion and dune field even before the shared
  // background worker has delivered its optional small boulders.
  if(uFrame.impactReady==0){
    return h;
  }
  if(rangeKm<.34){
    h += blocks(p,uFrame.impactTile[3],max(0.,l + 13.1))*(select(select(.062,.044,lunar),.064,uFrame.nearID==4))*(1. - smoothstep(.16,.34,rangeKm));
  }
  if(rangeKm<.055){
    h += blocks(p,uFrame.impactTile[4],max(0.,l + 16.5))*(select(select(.0053,.0027,lunar),.0032,uFrame.nearID==4))*(1. - smoothstep(.018,.055,rangeKm));
  }
  return h;
}

fn filteredRelief(p: vec2f, rangeKm: f32, pixelKm: f32) -> f32 {
  let projected: vec2f = gridOffset(p);
  let l: f32 = log2(max(.00000001,pixelKm));
  var h: f32 = smallRelief(projected,rangeKm,l);
  h += hillsHeight(projected,rangeKm,l);
  return h;
}

fn fineRelief(p: vec2f, rangeKm: f32) -> f32 {
  return filteredRelief(p,rangeKm,rangeKm*2.*uFrame.fov/uFrame.size.y);
}

fn impactDatum() -> f32 {
  return fineRelief(vec2f(0),0.);
}

fn impactTerrain(p: vec2f, rangeKm: f32) -> f32 {
  return (elevationDelta(p) + fineRelief(p,rangeKm))*displacement - sag(p);
}

// A single DEM sample spans kilometres. Estimate its derivative
// across that scale, then add the small-scale slopes at screen resolution.
// Using the pixel spacing for both leaves a visible grid on the crater walls.
fn reliefDelta(p: vec2f, offset: vec2f, t: f32, span: f32, heights: vec3f) -> vec2f {
  let coarse: f32 = elevationDelta(p + offset*span) - heights.x;
  let l: f32 = log2(max(.00000001,t*2.*uFrame.fov/uFrame.size.y));
  let fine: f32 = smallRelief(gridOffset(p + offset),t,l) - heights.y;
  var large: f32 = coarse/span;
  let width: f32 = max(1.,.002/length(offset));
  let broad: f32 = hillsHeight(gridOffset(p + offset*width),t,l);
  large += (broad - heights.z)/width;
  return vec2f(large + fine,large);
}

// Intersect the terrain along the viewing ray, then refine the first crossing.
fn impactTrace(ray: vec3f, h: f32) -> f32 {
  var t: f32 = .00015;
  var prev: f32 = 0.;
  var above: f32 = uFrame.alt + .003;
  let bound: f32 = select(9.,24.,uFrame.nearID==4);
  if(uFrame.alt>bound){
    if(ray.y>=0.){
      return -1.;
    }
    t = (uFrame.alt - bound)/(-ray.y);
  }
  // At low altitude the height under the camera is already known. Take
  // the same first clearance step without evaluating six layers at 15 cm.
  if(((uFrame.alt>.008 && uFrame.alt<1.) && displacement==1.)){
    let slope: f32 = (select(.86,.68,uFrame.detail==0)) + (select(0.,.34,uFrame.nearID==4));
    t = above/max(.35,slope - ray.y);
  }
  for(var i=0; i<132; i++){
    let p: vec2f = ray.xz*t;
    let projected: vec2f = gridOffset(p);
    let l: f32 = log2(max(1.e-8,t*2.*uFrame.fov/uFrame.size.y));
    let base: f32 = elevationDelta(p) + hillsHeight(projected,t,l);
    var gap: f32 = h + ray.y*t + sag(p) - base*displacement;
    // 12-bit small relief spans at most 12.3 m, dunes 5.6 m and
    // both block layers together 2.2 m. Reject only definitely empty air.
    if(gap>.045){
      gap -= .021;
    }else{
      gap -= smallRelief(projected,t,l)*displacement;
    }
    if(gap<=0.){
      // The final interpolation resolves the crossing once the bracket
      // projects to a fraction of a pixel. More samples only add GPU work.
      let tolerance: f32 = max(.000001,t*uFrame.fov/uFrame.size.y*.55);
      for(var j=0; j<7; j++){
        if((t - prev<tolerance || ((uFrame.detail==0 && j==4)))){
          break;
        }
        // Intersect the chord first. Most rays finish in one or two
        // samples on a facet. Keep a shrinking bracket at a sharp rim.
        let ratio: f32 = above/max(above - gap,1.e-9);
        let limit: f32 = select(.22,.01,j==0);
        let m: f32 = mix(prev,t,clamp(ratio,limit,1. - limit));
        let dh: f32 = h + ray.y*m - impactTerrain(ray.xz*m,m);
        if(abs(dh)<tolerance*max(.06,-ray.y)*.42){
          return m;
        }
        if(dh>0.){
          prev = m;
          above = dh;
        }else{
          t = m;
          gap = dh;
        }
      }
      return surfaceHit(prev,t,above,gap);
    }
    if((t>350. || (gap>12. && ray.y>=0.))){
      break;
    }
    prev = t;
    above = gap;
    var growth: f32 = select(.018,.041,uFrame.detail==0);
    // Grazing approaches need closer samples to resolve successive ridges.
    if(uFrame.nearID!=1){
      growth *= 1. - .74*smoothstep(3.,20.,t);
    }
    if((gap<.03 && abs(ray.y)<.25)){
      growth *= .56;
    }
    growth += (select(.12,.066,uFrame.nearID==4))*smoothstep(59.,120.,f32(i));
    var safety: f32 = select(.86,.68,uFrame.detail==0);
    if(uFrame.nearID==4){
      safety += .34;
    }
    // Keep small steps among nearby rocks and at grazing crests. When
    // the ray is clear of the ridges allow a longer stride across air.
    let clear: f32 = smoothstep(.012,.065,gap);
    let steep: f32 = smoothstep(.08,.38,-ray.y);
    safety *= 1. - (.32 + .22*steep)*clear;
    var stepSize: f32 = max(t*growth + .000045,gap/max(.35,safety - ray.y));
    if((((uFrame.nearID==4 && t>.18) && abs(ray.y)<.27) && gap<1.4)){
      // A coarse jump over one crest produces isolated pixels of sky
      // along the skyline. Limit the stride while crossing a valley.
      stepSize = min(stepSize,t*(select(.072,.11,uFrame.detail==0)) + .065);
    }
    t += stepSize;
  }
  return -1.;
}

// Trace sunlight back over the actual rim. Use the angular height of the
// blocker instead of a fixed bias so rocks and mountain ridges both cast.
fn impactShade(point: vec2f, h: f32, sunDir: vec3f, rangeKm: f32, e: f32, macroSlope: vec2f, detailHeight: f32) -> f32 {
  if(sunDir.y<-.065){
    return 0.;
  }
  // At the zenith only near-vertical walls can block the sun. Retain
  // local normal lighting and cavity occlusion as cast shadows shorten.
  let overhead: f32 = smoothstep(.90,.97,sunDir.y);
  if(overhead>=1.){
    return 1.;
  }
  var visibility: f32 = 1.;
  var d: f32 = e*1.7;
  for(var i=0; i<16; i++){
    if((((d>65. || d*sunDir.y>8.) || visibility<.005) || ((uFrame.detail==0 && i==10)))){
      break;
    }
    // Within the two-metre normal footprint use its tangent plane for
    // the broad slopes and still trace individual grains and boulders.
    let p: vec2f = point + sunDir.xz*d;
    var z: f32;
    if(d<.002){
      let l: f32 = log2(max(.00000001,(rangeKm + d)*2.*uFrame.fov/uFrame.size.y));
      let fine: f32 = smallRelief(gridOffset(p),rangeKm + d,l);
      z = h + (fine - detailHeight - dot(macroSlope,sunDir.xz)*d)*displacement;
    }else{
      z = impactTerrain(p,rangeKm + d);
    }
    let clearance: f32 = sunDir.y + (h - z + .25*e)/d;
    visibility = min(visibility,smoothstep(-.055,.065,clearance));
    var spacing: f32 = select(1.95,2.58,uFrame.detail==0);
    if(uFrame.nearID!=1){
      spacing = mix(spacing,select(1.56,2.01,uFrame.detail==0),smoothstep(2.,32.,rangeKm));
    }
    d *= spacing;
  }
  return mix(visibility,1.,overhead);
}

// Use the same wrapped origin as the large stones. Rotate the slope back
// to the local tangent plane before lighting it. Filter grazing rays over
// a wider footprint so distant fragments merge into the dust.
fn regolithLayer(p: vec2f, tile: vec4f, lod: f32) -> vec4f {
  let v = textureSampleLevel(regolithMap,tiled,tileUV(p,tile),max(0.,lod));
  let axis = normalize(tile.zw);
  let slope = mat2x2f(axis.x,-axis.y,axis.y,axis.x)*(v.xy*2.-vec2f(1.));
  return vec4f(slope,v.z-.5,v.w);
}

fn impactSurface(in_rd: vec3f, in_axis: vec3f, in_light: vec3f, skyCol: vec3f, weight: f32, rangeKm: ptr<function,f32>) -> vec3f {
  let rd = in_rd;
  let axis = in_axis;
  let light = in_light;
  (*rangeKm) = -1.;
  let north: vec3f = cross(axis,uFrame.impactEast);
  let localToWorld: mat3x3f = mat3x3f(uFrame.impactEast,axis,north);
  let ray: vec3f = rd*localToWorld;
  if(ray.y>.76){
    return skyCol;
  }
  impactFrame(axis,north);
  displacement = weight;
  var h: f32 = uFrame.alt + weight*(.003 + impactDatum());
  var t: f32 = impactTrace(ray,h);
  (*rangeKm) = t;
  if(t<0.){
    return skyCol;
  }
  groundRange = t*1000.;
  let p: vec2f = ray.xz*t;
  // The two material scales share the exact depth, radial and map location.
  // Only orbital shading remains by the time displacement starts fading.
  let radial: vec3f = normalize(axis*(localRadius + h) + rd*t);
  let distant: f32 = smoothstep(42.,110.,t);
  var orbitColor: vec3f = vec3f(0);
  if(distant>0.){
    orbitColor = craterOrbit(uFrame.nearID,radial,rd,light,t);
  }
  if(distant>=1.){
    return orbitColor;
  }
  let footprint: f32 = 2.*t*uFrame.fov/uFrame.size.y;
  let e: f32 = max(.000014,footprint*.89);
  var x: vec2f = vec2f(e,0.);
  let lunar: bool = uFrame.nearID==9;
  let mars: bool = uFrame.nearID==4;
  let texelKm: f32 = 2.*PI*localRadius/demSize.x;
  let span: f32 = max(1.,.62*texelKm/e);
  let projected: vec2f = gridOffset(p);
  let l: f32 = log2(max(.00000001,footprint));
  let broad: f32 = hillsHeight(projected,t,l);
  let heights: vec3f = vec3f(elevationDelta(p),smallRelief(projected,t,l),broad);
  var z: f32 = (heights.x + heights.y + heights.z)*displacement - sag(p);
  let left: vec2f = reliefDelta(p,-x,t,span,heights);
  let right: vec2f = reliefDelta(p,x,t,span,heights);
  let top: vec2f = reliefDelta(p,x.yx,t,span,heights);
  let bottom: vec2f = reliefDelta(p,-x.yx,t,span,heights);
  var gradient: vec2f = vec2f(left.x - right.x,bottom.x - top.x)/vec2f(e)*.5;
  let macroSlope: vec2f = vec2f(left.y - right.y,bottom.y - top.y)/vec2f(e)*.5;
  let cavity: f32 = (left.x + right.x + top.x + bottom.x)/e;
  var ao: f32 = clamp(.98 - .39*cavity,.3,1.);
  let localLight: vec3f = light*localToWorld;
  let elevation: f32 = localLight.y + dot(localLight.xz,p)/localRadius;
  let night: bool = (lunar && elevation<-.065);
  // Only trace the dominant light. On the night side favour the blue
  // reflected light from Earth, including occlusion by nearby boulders.
  let source: vec3f = select(localLight,uFrame.moonAxes[2]*localToWorld,night);
  var visibility: f32 = impactShade(p,z,source,t,e,macroSlope,heights.y)*shipShadow(rd,select(light,uFrame.moonAxes[2],night),t);
  let uv: vec2f = sphereUV(select(select(radial,radial*uFrame.moonAxes,lunar),radial*uFrame.marsAxes,mars));
  var col: vec3f;
  if(mars){
    col = marsRock(uv,0.);
  }else if(lunar){
    col = moonRock(uv,0.);
  }else{
    col = mercRock(uv,0.);
  }
  var large: vec4f = textureSampleLevel(terrainMap,tiled,tileUV(projected,uFrame.impactTile[0]),max(0.,l + 2.55));
  let hills: vec4f = textureSampleLevel(terrainMap,tiled,tileUV(projected,uFrame.impactTile[1]),max(0.,l + 6.5));
  let small: vec4f = textureSampleLevel(terrainMap,tiled,tileUV(projected,uFrame.impactTile[2]),max(0.,l + 10.6));
  let mask: f32 = select(large.b + hills.b + small.b,large.a + hills.a + small.a,mars);
  let frost: f32 = select(0.,smoothstep(.41,.71,col.b),mars);
  if((mars || uFrame.impactReady!=0)){
    col *= clamp(1. + (select(.92,.49,mars))*(mask - 1.35)*roughness,.58,1.45);
  }
  if(mars){
    let rock: f32 = smoothstep(.13,.72,length(gradient));
    let sand: vec3f = mix(col,vec3f(.685,.383,.228),.22 + .39*small.b);
    // Exposed benches follow the local elevation and eroded rock face.
    let bed: f32 = large.r*46. + hills.r*18. + small.r*3.6 + .27*small.b;
    let bedding: f32 = sin(bed*6.28318) + .38*sin(bed*17.8);
    let seams: f32 = smoothstep(.9,1.28,bedding)*(1. - smoothstep(.2,1.7,footprint));
    let strata: vec3f = col*(.576 + .43*hills.a + .14*small.a - .18*seams);
    col = mix(mix(sand,strata,rock),col,frost);
  }
  if((t<.55 && uFrame.impactReady!=0)){
    let rock: vec3f = textureSampleLevel(blockMap,tiled,tileUV(projected,uFrame.impactTile[3]),max(0.,l + 13.1)).rgb;
    let grit: vec3f = textureSampleLevel(blockMap,tiled,tileUV(projected,uFrame.impactTile[4]),max(0.,l + 16.5)).rgb;
    let fines: vec3f = textureSampleLevel(blockMap,tiled,tileUV(projected,uFrame.impactTile[5]),max(0.,l + 19.6)).rgb;
    // Darker fragments mixed into the finer, slightly warmer ejecta.
    let close: f32 = 1. - smoothstep(.23,.55,t);
    let outcrop: f32 = smoothstep(.158,.31,relief(vec4f(rock,1.)));
    let face: f32 = sat(length(gradient)*1.17);
    // Pale chips at the shoulders and dark contact rubble at the foot.
    col *= 1. + close*(outcrop*(.32*(rock.b - .4) + .115*face) - .19*face*(1. - outcrop)*smoothstep(.123,.16,relief(vec4f(rock,1.))));
    if(mars){
      marsDust(&col,&gradient,rock,grit,fines,tileUV(projected,uFrame.impactTile[4]),t,footprint,frost);
    }else{
      if(lunar){
        lunarDust(&col,&gradient,rock,grit,fines,close);
      }else{
        let mineral: f32 = rock.b - .45;
        col *= vec3f(1.) + mineral*vec3f(.24,.075,-.19)*close;
        col *= mix(1.,clamp(.98 + mineral*.91 + (grit.b - .45)*.79 + (fines.b - .45)*1.12,.43,1.61),close);
        gradient += vec2f(fines.b - .45,grit.b - .45)*(.57*close);
      }
    }
    if(uFrame.regolithReady!=0){
      let grazing = max(.14,abs(ray.y+dot(gradient,ray.xz))*inverseSqrt(1.+dot(gradient,gradient)));
      let filterLod = l-.5*log2(min(grazing,1.));
      let flakes = regolithLayer(projected,uFrame.impactTile[3],filterLod+13.1);
      var chips = vec4f(0.);
      if(filterLod < -11. && uFrame.cloudDetail>0.){
        chips = regolithLayer(projected,uFrame.impactTile[4],filterLod+16.5)
          *(1.-smoothstep(-13.,-11.,filterLod))*uFrame.cloudDetail;
      }
      // The fine mantle covers loose fragments on flat ground. Exposed
      // basalt, bare minerals and lunar ejecta carry different contrasts.
      let bare = max(outcrop,face*.65);
      let dust = select(select(.56,.38,lunar),.32*(1.-small.b),mars);
      let strength = close*mix(dust,.86,bare)*(1.-.72*frost);
      let detail = flakes*(.45+.55*bare)+chips*.78;
      gradient += detail.xy*strength;
      ao *= 1.-.51*detail.w*strength;
      let tint = select(select(vec3f(.87,.66,.48),vec3f(.74,.78,.83),lunar),vec3f(.71,.84,.95),mars);
      col *= vec3f(1.-.38*detail.w*strength)+tint*(detail.z*strength);
    }
  }
  let n: vec3f = normalize(radial + localToWorld*vec3f(gradient.x,0.,gradient.y));
  col *= .93 + .07*ao;
  let earthVisibility: f32 = mix(mix(.32,1.,visibility),1.,smoothstep(-.135,-.065,elevation));
  var lit: vec3f;
  if(mars){
    lit = marsLight(col,n,radial,rd,light,visibility,ao);
  }else if(lunar){
    lit = moonLight(col,n,rd,light,radial,visibility,earthVisibility,ao);
  }else{
    lit = mercLight(col,n,rd,light,elevation,visibility,ao);
  }
  lit += localLamps(rd,n,t,col*ao);
  return mix(lit,orbitColor,distant);
}
