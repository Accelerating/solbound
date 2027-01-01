import {dot,len,sub} from './vector.js'
import {localVector} from './ephemeris.js'

// Quantized budgets keep the sky, scene and history buffers at the same
// size through short spikes. A slow landing should not soften the next orbit.
const pixels=[320000,430000,580000,760000,970000,1152000,1550000,2150000,2700000,3200000]

// Cap the amount of flight and instrument time advanced without a picture.
// History rejection and adaptive resolution still need the raw interval.
export const flightDelta=elapsed=>Math.max(0,Math.min(.1,elapsed))

// A compositor callback can arrive while the GPU is still drawing several
// older views. Allow one in flight and one queued, never block JS waiting.
export class FrameScheduler {
  constructor(host=globalThis){
    this.host=host
    this.skipped=0
    this.rescues=0
    this.resumeAfter=0
    this.onFrame=now=>{
      this.scheduled=false
      this.dispatch(now,false)
    }
    this.retry=()=>this.dispatch(host.performance.now(),true)
  }
  // Some compositors stop delivering animation callbacks for a second
  // after an empty frame. Keep exactly one callback outstanding and a
  // foreground-only fallback. Never wait synchronously on a GPU marker.
  next(callback){
    this.callback=callback
    // During a callback outage keep sampling at most 30 Hz, subject to
    // the same two-frame cap. Normal RAF immediately takes over again.
    this.schedule(this.resumeAfter?34:100)
  }
  schedule(delay){
    if(!this.scheduled){
      this.scheduled=true
      this.host.requestAnimationFrame(this.onFrame)
    }
    this.host.clearTimeout(this.timer)
    if(!this.host.document.hidden)this.timer=this.host.setTimeout(this.retry,delay)
  }
  dispatch(now,timeout){
    if(!this.callback||timeout&&this.host.document.hidden)return
    if(now<this.resumeAfter){
      this.schedule(34)
      return
    }
    if(!this.ready(now)){
      if(!timeout)this.skipped++
      this.schedule(8)
      return
    }
    this.host.clearTimeout(this.timer)
    const callback=this.callback
    this.callback=null
    // A recovered RAF may carry a timestamp older than the fallback.
    if(timeout)this.rescues++
    this.resumeAfter=timeout?now+5:0
    callback(now)
  }
}

export class FrameQueue extends FrameScheduler {
  constructor(gl,host){
    super(host)
    this.gl=gl
    this.pending=[]
    this.blockedSince=null
  }
  ready(now){
    const gl=this.gl
    while(this.pending.length){
      const sync=this.pending[0]
      const status=gl.clientWaitSync(sync,0,0)
      if(status===gl.WAIT_FAILED){
        // Broken sync support must not leave the player stuck forever.
        this.disable()
        break
      }
      if(status===gl.TIMEOUT_EXPIRED)break
      gl.deleteSync(sync)
      this.pending.shift()
    }
    // First use of a shader can delay the very first poll for seconds.
    // Time only a full queue that is actively blocking new draws.
    if(this.pending.length<2)this.blockedSince=null
    else{
      this.blockedSince??=now
      if(now-this.blockedSince>2000)this.disable()
    }
    return this.pending.length<2
  }
  submitted(){
    if(this.disabled)return
    const gl=this.gl
    const sync=gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE,0)
    if(sync)this.pending.push(sync)
    else this.disable()
  }
  disable(){
    for(const sync of this.pending)this.gl.deleteSync(sync)
    this.pending.length=0
    this.disabled=true
  }
}

export class Resolution {
  constructor(){
    this.levels=new Map()
  }
  // Fade the extra samples, not a second copy of the frame. Long stalls
  // should not make an entire layer of ice disappear in one update.
  detail(pixels,dt){
    const goal=pixels<850000?0:1
    if(this.weight===undefined||this.group===null)this.weight=goal
    const delta=Math.min(.14,Math.max(0,dt)*2.8)
    this.weight+=Math.max(-delta,Math.min(delta,goal-this.weight))
    return this.weight
  }
  budget(f,quality,dt,ice,display){
    const dense=ice||f.deepAtmosphere&&f.alt<1100
    if(quality!=='auto'){
      this.group=null
      return quality==='low'?(dense?580000:760000):(dense?2080000:4200000)
    }
    const id=f.body.id
    const local=!f.body.fatal&&f.alt<(this.group===id?44:36)
    const key=dense?'cloud':local?id:'space'
    if(key!==this.group){
      // Crossing into relief or ring ice adds work. Never resize upwards
      // just because the incoming region has no samples (or old fast ones).
      // Leave the orbital budget alone so it can recover on departure.
      if(key!=='space'&&this.group!=null){
        this.levels.set(key,Math.min(this.levels.get(key)??7,this.lastLevel))
      }
      this.group=key
      this.count=this.time=this.slowest=this.fast=this.slow=0
      this.near=2
    }
    let ceiling=dense?5:9
    if(local){
      this.near=f.alt<2||this.near===0&&f.alt<3?0:f.alt<10||this.near<=1&&f.alt<13?1:2
      ceiling=(id===9||id===1||f.body.primary?[2,5,7]:[4,5,7])[this.near]
    }
    let level=this.levels.get(key)??7
    if(dt>0&&dt<2){
      this.count++
      const capped=Math.min(.25,dt)
      this.time+=capped
      this.slowest=Math.max(this.slowest,capped)
      // Three consecutive expensive draws are already a sustained
      // slowdown. Do not spend the rest of a window at 6–12 fps.
      this.slow=dt>=.08?this.slow+1:0
      const overloaded=this.slow>=3
      if(overloaded||this.time>=.6&&this.count>=5){
        // Discount one isolated hitch, but keep repeated slow frames and
        // require the full window to be fast before increasing resolution.
        const fps=(this.count-1)/(this.time-this.slowest)
        const limit=pixels.findIndex(n=>n>=display)
        const actual=Math.min(level,ceiling,limit<0?9:limit)
        if(overloaded||fps<20)level=Math.max(0,actual-2)
        else if(fps<31)level=Math.max(0,actual-1)
        this.fast=!overloaded&&this.count/this.time>53?this.fast+1:0
        if(this.fast>=3&&level<9){
          level++
          this.fast=0
        }
        this.levels.set(key,level)
        this.time=this.count=this.slowest=this.slow=0
      }
    }
    this.lastLevel=Math.min(ceiling,level)
    return pixels[this.lastLevel]
  }
}

// Two complementary subpixel samples. The history is the previous *raw*
// exterior view, never the HUD, cockpit reflections or another accumulated
// frame. Positions are differenced in double precision before going to GL.
export class History {
  sample(f,view,fov,w,h,dt,enabled,revision){
    const id=f.body.id
    const rings=id===6&&f.alt>1200&&f.alt<1100000
    const terrain=!f.body.fatal&&f.alt<45
    if(!enabled||f.locked||!rings&&!terrain){
      this.last=null
      return null
    }
    const local=v=>rings?v:localVector(f.body,v)
    const basis=view.map(local)
    const pos=local(sub(f.pos,f.body.pos))
    const old=this.last
    const now=this.last={f,id,basis,pos,fov,w,h,revision,time:f.clock?.seconds||0,shift:0}
    if(!old||old.f!==f||old.id!==id||old.w!==w||old.h!==h||old.revision!==revision||
      dt>.24||Math.abs(old.fov/fov-1)>.025||Math.abs(now.time-old.time)>60)return now
    const delta=sub(pos,old.pos)
    const rotation=basis.flatMap(v=>old.basis.map(u=>dot(v,u)))
    const turn=Math.max(0,3-rotation[0]-rotation[4]-rotation[8])
    if(turn>.0016||len(delta)>(rings?60:Math.max(.00025,(f.alt+.003)*.044)))return now
    now.rotation=rotation
    now.translation=old.basis.map(u=>dot(u,delta)*1000)
    now.previousFov=old.fov
    // Fade the jitter before the resolve stops trusting a fast-moving
    // sample. Wide displays can move many pixels even on a modest turn.
    const shift=Math.min(.25,Math.max(0,(10-Math.sqrt(turn)*h/(2*fov))/24))
    now.shift=old.shift>0?-shift:shift
    return now
  }
}

// A driver may compile a pipeline on its first draw, long after linking.
// Keep the loading UI responsive without advancing flight behind it.
export async function firstFrameReady(gl,timeout=15000){
  const fence=gl.fenceSync(gl.SYNC_GPU_COMMANDS_COMPLETE,0)
  if(!fence)return false
  try{
    gl.flush()
    const deadline=performance.now()+timeout
    while(performance.now()<deadline){
      const state=gl.clientWaitSync(fence,0,0)
      if(state!==gl.TIMEOUT_EXPIRED)
        return state===gl.ALREADY_SIGNALED||state===gl.CONDITION_SATISFIED
      await new Promise(resolve=>setTimeout(resolve,8))
    }
    return false
  }finally{gl.deleteSync(fence)}
}
