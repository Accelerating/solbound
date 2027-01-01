// Keep the current world and the destination sharp. A satellite uses its
// parent's photographic map in the sky. The Moon has a map of its own.
const layers=[[],[1,11],[2],[3,10,8],[4],[5],[6],[7],[],[9]]
const group=body=>body.primary||body.id

// Row-major order in the preview and in the shader's texture units.
export const maps=['stars_milky_way','mercury-mdis','venus','earth_daymap',
  'mars','jupiter','saturn','uranus','earth_nightmap','moon','clouds','mercury-dem']

export function mapFile(slot){
  return 'medium/'+maps[slot]+(slot===4||slot===9?'.jpg':'.webp')
}

// Only a direct low-altitude start needs a precise map before the first
// frame. Venus and the outer moons use locally generated height fields.
export function initialMap(f,mode){
  if(mode==='lite'||!f?.nearGround)return null
  return ({1:11,3:3,4:4,9:9})[f.body.id]??null
}

export class MapCache {
  constructor(){
    this.groups=[]
    this.resident=new Set()
    this.pending=new Set()
    this.wanted=[]
  }
  select(f,release){
    const here=group(f.body),there=group(f.target)
    if(here===this.here&&there===this.there)return false
    this.here=here
    this.there=there
    const active=[here,there]
    if(here===9)active.push(3)
    // Retain one recent neighbour when there is no separate target. The
    // Moon can require one extra slot for Earth during a transfer.
    const priority=[...new Set(active)].filter(id=>layers[id].length)
    this.groups=[...new Set([...priority,...this.groups])].slice(0,Math.max(2,priority.length))
    this.wanted=[0,...priority.flatMap(id=>layers[id])]
    const keep=new Set([0,...this.groups.flatMap(id=>layers[id])])
    for(const i of this.resident)if(!keep.has(i)){
      release(i)
      this.resident.delete(i)
    }
    return true
  }
  // Claim work just before decoding. Rapid changes replace the unstarted
  // jobs. In-flight bitmaps for an abandoned destination are closed unused.
  next(){
    const i=this.wanted.find(slot=>!this.resident.has(slot)&&!this.pending.has(slot))
    if(i!==undefined)this.pending.add(i)
    return i
  }
  finish(i){
    this.pending.delete(i)
    if(!this.wanted.includes(i))return false
    // A failed URL keeps its preview until eviction, without a retry loop.
    this.resident.add(i)
    return true
  }
}
