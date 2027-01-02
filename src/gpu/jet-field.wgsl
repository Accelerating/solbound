// Build the same seamless turbulent field at all viewing distances.
// Disjoint rotating cells advect adjacent bands without grid seams.
fn curlCell(uv: vec2f, count: f32, amount: f32) -> vec2f {
  let tile = uv*count;
  let seed = wrap2(floor(tile),vec2f(count));
  let rnd = textureLoad(randMap,vec2i(seed)+vec2i(17,32),0).rg;
  let local = fract(tile)-vec2f(.5);
  let q = local-.18*(rnd-vec2f(.5));
  let radial = dot(q,q);
  let strength = 1.-smoothstep(.0,.158,radial);
  let angle = amount*(rnd.x-.5)*strength*strength;
  return uv+(rot(angle)*q-q)/count;
}

// The noise texture repeats every 256 cells. Wrap all four neighbours
// to the chosen period before interpolating, even after advection.
fn jetNoise2D(uv: vec2f, cells: vec2i) -> vec2f {
  let p = fract(uv)*vec2f(cells);
  let f = fract(p);
  let a = vec2i(floor(p))%cells;
  let b = (a+vec2i(1))%cells;
  let row0 = mix(textureLoad(randMap,a,0).rg,textureLoad(randMap,vec2i(b.x,a.y),0).rg,f.x);
  let row1 = mix(textureLoad(randMap,vec2i(a.x,b.y),0).rg,textureLoad(randMap,b,0).rg,f.x);
  return mix(row0,row1,f.y);
}

// Integer frequencies keep the field periodic. Each channel represents
// a different cloud altitude, so raised filaments can shadow the belts.
fn main(){
  let uv = screen*.5+vec2f(.5);
  var p = uv;
  var billow = 0.;
  // Work from fine to coarse, so small eddies can break up a large
  // streamer without stretching the fine grain into painted lines.
  for(var i=4;i>=0;i--){
    let freq = f32(1u << u32(i));
    let warp = jetNoise2D(p+vec2f(.13,.43),vec2i(i32(freq)*16))-vec2f(.5);
    billow += warp.x*.28;
    p += warp*(.031/freq);
    p = curlCell(p+vec2f(.318,.57),10.*freq,5.-.5*f32(i));
  }
  let bands = jetNoise2D(p,vec2i(13,41));
  let folds = jetNoise2D(p,vec2i(51,123));
  let thin = jetNoise2D(uv,vec2i(114,236)).r;
  let deck = .53*bands.x+.26*folds.x+.21*thin+.29*billow;
  let crest = 1.-smoothstep(.0,.115,abs(deck-.61));
  let spindrift = smoothstep(.48,.83,.56*bands.y+.29*folds.y+.15*thin+.54*billow);
  pixel = vec4f(deck,crest,spindrift,.5+billow);
}
