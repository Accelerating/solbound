// Rocky terrain shared by Mercury, Mars and the Moon. Distances in km.
// Gently bend the larger impact fields over several tile widths.
fn basinUV(uv: vec2f) -> vec2f {
  return uv + .045*sin(uv.yx*vec2f(3.04,2.73) + vec2f(4.89,25.95));
}

// Resolve individual smaller craters as soon as their rims cover a few
// pixels. The same projection and crater atlas drive surface displacement.
fn impactDetail(n: vec3f, pole: vec3f, radius: f32, pixelKm: f32, roughness: f32, slope: ptr<function,vec3f>) -> vec3f {
  var E: vec3f = normalize(cross(vec3f(0,1,0),pole));
  let N: vec3f = cross(pole,E);
  let d: f32 = max(.8,1. + dot(n,pole));
  let k: f32 = max(.8,1. - dot(normalize(uFrame.center[uFrame.nearID]),pole))/d;
  let z: vec2f = uFrame.impactTile[0].zw*k;
  let uv: vec2f = basinUV(mat2x2f(z.x,z.y,-z.y,z.x)*vec2f(dot(n,E),dot(n,N))*radius);
  let du: f32 = max(1./1536.,pixelKm*length(z)*.82);
  var lod: f32 = log2(du*1536.);
  let a: vec2f = vec2f(du,0.);
  let m: vec4f = textureSampleLevel(terrainMap,tiled,uv,lod);
  let west: f32 = relief(textureSampleLevel(terrainMap,tiled,uv - a,lod));
  let east: f32 = relief(textureSampleLevel(terrainMap,tiled,uv + a,lod));
  let north: f32 = relief(textureSampleLevel(terrainMap,tiled,uv + a.yx,lod));
  let south: f32 = relief(textureSampleLevel(terrainMap,tiled,uv - a.yx,lod));
  let gain: f32 = (1. - smoothstep(.38,3.4,pixelKm))*roughness;
  let delta: vec2f = vec2f(west - east,south - north)*gain*3.5/vec2f((256.*du));
  let tangent: vec3f = E - (n + pole)*dot(n,E)/vec3f(d);
  (*slope) += delta.x*tangent + delta.y*cross(n,tangent);
  let ao: f32 = (4.*relief(m) - west - east - north - south)*gain/(256.*du);
  return vec3f(clamp(1. + gain*((select(m.b,m.a,uFrame.nearID==4)) - .45) + 1.25*ao,.6,1.35));
}

fn rockHeight(id: i32, uv: vec2f, lod: f32) -> f32 {
  return select(select(mercHeight(uv,lod),moonHeight(uv,lod),id==9),marsHeight(uv,lod),id==4);
}

fn craterOrbit(in_id: i32, in_n: vec3f, in_rd: vec3f, in_light: vec3f, in_rangeKm: f32) -> vec3f {
  let id = in_id;
  let n = in_n;
  let rd = in_rd;
  let light = in_light;
  let rangeKm = in_rangeKm;
  let lunar: bool = id==9;
  let mars: bool = id==4;
  let radius: f32 = select(select(mercuryRadius,moonRadius,lunar),marsRadius,mars);
  let q: vec3f = select(select(n*uFrame.mercuryAxes,n*uFrame.moonAxes,lunar),n*uFrame.marsAxes,mars);
  let mu: f32 = sat(dot(n,-rd));
  let sunUp: f32 = dot(n,light);
  let uv: vec2f = sphereUV(q);
  if((id==1 && uFrame.impactReady==0)){
    return mercLight(vec3f(textureSampleLevel(map1,globe,uv,0.).r),n,rd,light,sunUp,1.,1.);
  }
  let width: f32 = select(select(f32(vec2i(textureDimensions(mercuryDEM,0)).x),f32(vec2i(textureDimensions(map9,0)).x),lunar),f32(vec2i(textureDimensions(map4,0)).x),mars);
  let texel: vec2f = vec2f(1.,2.)/vec2f(width);
  let dx: f32 = 2.*PI*radius*texel.x;
  let footprint: f32 = 2.*uFrame.fov*max(.001,rangeKm)/uFrame.size.y;
  var lod: f32 = max(0.,log2(footprint/dx) - .55);
  // At grazing angles a pixel covers a much larger patch of the surface.
  if((lunar || mars)){
    lod = max(0.,log2(footprint/(max(.05,mu)*dx)) - .42);
  }
  let cosLat: f32 = max(.06,length(q.xz));
  let offset: vec2f = texel*exp2(lod)*vec2f(1./cosLat,1.);
  let u: vec2f = vec2f(offset.x,0);
  let v: vec2f = vec2f(0,offset.y);
  let h: f32 = rockHeight(id,uv,lod);
  let west: f32 = rockHeight(id,uv - u,lod);
  let east: f32 = rockHeight(id,uv + u,lod);
  let north: f32 = rockHeight(id,uv - v,lod);
  let south: f32 = rockHeight(id,uv + v,lod);
  let span: f32 = dx*exp2(lod);
  var E: vec3f = normalize(vec3f(q.z,0.,-q.x) + vec3f(.000001,0,0));
  if(lunar){
    E = uFrame.moonAxes*E;
  }
  if(mars){
    E = uFrame.marsAxes*E;
  }
  if(id==1){
    E = uFrame.mercuryAxes*E;
  }
  let N: vec3f = cross(n,E);
  var slope: vec3f = (E*(west - east) + N*(south - north))*((select(1.75,1.31,lunar))/span);
  let concavity: f32 = (west + east + north + south - 4.*h)/span;
  let ao: f32 = clamp(.96 - .8*concavity,.35,1.);
  var albedo: vec3f = (select(select(mercRock(uv,lod),moonRock(uv,lod),lunar),marsRock(uv,lod),mars))*clamp(1. - .6*concavity,.7,1.28);
  let pixelKm: f32 = footprint*inverseSqrt(max(mu,.14));
  if((((uFrame.nearID==id && ((mars || uFrame.impactReady!=0))) && pixelKm<3.4) && ((lunar || sunUp>-.08)))){
    albedo *= impactDetail(n,uFrame.impactPole,radius,pixelKm,select(select(1.,lunarRoughness(albedo.g),lunar),.72,mars),&slope);
  }
  let normal: vec3f = normalize(n + slope);
  var visibility: f32 = 1.;
  if((sunUp<.6 && sunUp>-.08)){
    let ds: vec2f = vec2f(dot(light,E),-dot(light,N))*offset;
    // Test increasingly distant ridges towards the sun, including curvature.
    for(var i=0; i<4; i++){
      let k: f32 = exp2(f32(i));
      let dh: f32 = (rockHeight(id,uv + ds*k,lod + .55*f32(i)) - h)*(select(2.8,2.13,lunar));
      let d: f32 = span*k;
      visibility = min(visibility,smoothstep(-.08,.07,sunUp + .5*d/radius - dh/d));
    }
  }
  if(mars){
    return marsLight(albedo,normal,n,rd,light,visibility,ao);
  }
  if(lunar){
    return moonLight(albedo,normal,rd,light,n,visibility,1.,ao);
  }
  return mercLight(albedo,normal,rd,light,sunUp,visibility,ao);
}
