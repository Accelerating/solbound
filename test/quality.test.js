import test from 'node:test'
import assert from 'node:assert/strict'
import {MapCache} from '../src/resources.js'
import {Resolution,History,flightDelta,FrameQueue,firstFrameReady} from '../src/quality.js'
import {Flight,bodies} from '../src/flight.js'
import {previewRelief,terrainSampler} from '../src/terrain.js'
import {add,scale,norm} from '../src/vector.js'

const flight=(id,target=id)=>({body:bodies[id],target:bodies[target]})
const flush=cache=>{
  const jobs=[]
  for(let i=cache.next();i!==undefined;i=cache.next()){
    jobs.push(i)
    assert.equal(cache.finish(i),true)
  }
  return jobs
}

test('Only load visible map groups and keep the two most recent destinations',()=>{
  const cache=new MapCache(),released=[]
  const select=(id,target)=>cache.select(flight(id,target),slot=>released.push(slot))
  select(3)
  assert.deepEqual(flush(cache),[0,3,10,8])
  assert.equal(select(3),false)
  select(3,1)
  assert.deepEqual(flush(cache),[1,11])
  select(1)
  assert.deepEqual(flush(cache),[])
  select(1,4)
  assert.deepEqual(released,[3,10,8])
  assert.deepEqual(flush(cache),[4])
  select(4,3)
  assert.deepEqual(flush(cache),[3,10,8])
  assert.deepEqual(released,[3,10,8,1,11])
})

test('Rapid retargeting discards late bitmaps and prioritizes the latest route',()=>{
  const cache=new MapCache()
  cache.select(flight(4,1))
  assert.equal(cache.next(),0)
  assert.equal(cache.next(),4)
  assert.equal(cache.finish(0),true)
  assert.equal(cache.next(),1)
  cache.select(flight(4,5))
  assert.equal(cache.finish(1),false)
  assert.deepEqual(flush(cache),[5])
  assert.equal(cache.finish(4),true)
  cache.select(flight(4,1),()=>{})
  assert.deepEqual(flush(cache),[1,11])
})

test('Outer moons use the parent map, and lunar transfers retain Earth',()=>{
  for(const [id,map] of [[10,5],[11,5],[12,6],[13,6]]){
    const cache=new MapCache()
    cache.select(flight(id))
    assert.deepEqual(flush(cache),[0,map])
  }
  const cache=new MapCache()
  cache.select(flight(9,4))
  assert.deepEqual(flush(cache),[0,9,4,3,10,8])
})

test('Auto resolution adapts to sustained load, stays stable at altitude thresholds and recovers in orbit',()=>{
  const r=new Resolution(),f={body:bodies[9],alt:.006}
  const frame=(dt=1/60)=>r.budget(f,'auto',dt,false,2400000)
  assert.equal(frame(),580000)
  f.alt=2.7
  assert.equal(frame(),580000)
  f.alt=3.1
  assert.equal(frame(),1152000)
  f.alt=.01
  for(let i=0;i<10;i++)frame(.11)
  assert.equal(frame(),320000)
  f.alt=120
  assert.equal(frame(),2150000)
  f.alt=.01
  assert.equal(frame(),320000)
  for(let i=0;i<115;i++)frame()
  assert.equal(frame(),430000)
  assert.equal(r.budget(f,'high',.2,false,100000),4200000)
  assert.equal(r.budget(f,'low',.2,true,100000),580000)
})

test('History reprojects slow movement and resets on turns, jumps, resize, texture replacement and restart',()=>{
  const h=new History()
  let f=Flight.trial(bodies[9]).startClock()
  const sample=(rev=0,w=900,dt=.02)=>h.sample(f,[f.right,f.up,f.forward],.625,w,500,dt,true,rev)
  assert.equal(sample().shift,0)
  assert.equal(sample().shift,.25)
  f.pos=add(f.pos,scale(f.right,.0005))
  const next=sample()
  assert.ok(Math.abs(next.translation[0]-.5)<1e-6)
  assert.equal(next.shift,-.25)
  f.rotate(.11,0)
  assert.equal(sample().shift,0)
  f.pos=add(f.pos,scale(f.up,.2))
  assert.equal(sample().shift,0)
  assert.equal(sample(1).shift,0)
  assert.equal(sample(1,960).shift,0)
  assert.equal(sample(1,960,.8).shift,0)
  f=Flight.trial(bodies[9]).startClock()
  assert.equal(sample(1,960).shift,0)
  f.clock.at(1000)
  assert.equal(sample(1,960).shift,0)
  f.setPhase('impact')
  assert.equal(sample(),null)
})

test('Preview relief has continuous, deterministic wrapped elevations before the worker responds',()=>{
  const field=previewRelief()
  assert.deepEqual(field,previewRelief())
  const map={width:2,height:1,data:new Uint8Array([140,140]),stride:1}
  for(const id of [1,9]){
    const sample=terrainSampler(bodies[id],{map,field,albedo:map})
    const a=sample(norm([1e-9,.1,-1])),b=sample(norm([-1e-9,.1,-1]))
    assert.ok(Math.abs(a-b)<.00001)
    assert.notEqual(a,sample([1,0,0]))
  }
})

test('One stalled frame does not reduce resolution but sustained pressure still does',()=>{
  const r=new Resolution(),f={body:bodies[3],alt:800}
  const render=dt=>r.budget(f,'auto',dt,false,3000000)
  const initial=render(0)
  for(let i=0;i<15;i++)assert.equal(render(1/40),initial)
  assert.equal(render(1.01),initial)
  for(let i=0;i<13;i++)render(.05)
  assert.ok(render(0)<initial)
})

test('First entry into relief and ring ice cannot undo an orbital downgrade',()=>{
  const r=new Resolution(),f={body:bodies[10],alt:120}
  const draw=(dt=0,ice=false)=>r.budget(f,'auto',dt,ice,3000000)
  for(let i=0;i<48;i++)draw(.06)
  const orbit=draw()
  assert.ok(orbit<1152000)
  f.alt=35
  assert.equal(draw(),orbit)
  for(let i=0;i<120;i++)draw(1/60)
  assert.ok(draw()>orbit)
  f.alt=50
  assert.equal(draw(),orbit)
  f.alt=28
  assert.equal(draw(),orbit)
  f.body=bodies[6]
  f.alt=38132
  assert.equal(draw(),orbit)
  assert.equal(draw(.016,true),orbit)
})

test('Auto responds to three consecutive heavy draws but ignores isolated bursts and manual settings',()=>{
  for(const id of [1,4,5,9,10,13]){
    const r=new Resolution(),f={body:bodies[id],alt:.18,deepAtmosphere:bodies[id].fatal}
    const frame=dt=>r.budget(f,'auto',dt,false,3000000)
    const initial=frame(0)
    for(const dt of [.09,.09,.016,.09,.09])assert.equal(frame(dt),initial)
    assert.ok(frame(.09)<initial)
    for(let i=0;i<6;i++)assert.ok(r.budget(f,'high',.14,false,3000000)>initial)
  }
})

test('A delayed animation callback cannot advance a quarter second of flight in one frame',()=>{
  for(const fps of [10,15,30,60,144])assert.equal(flightDelta(1/fps),1/fps)
  assert.equal(flightDelta(-.015),0)
  assert.equal(flightDelta(1.017),.1)
})

function syncDevice(){
  return {
    SYNC_GPU_COMMANDS_COMPLETE:1,TIMEOUT_EXPIRED:2,WAIT_FAILED:3,ALREADY_SIGNALED:4,
    live:new Set(),
    fenceSync(type,flags){
      assert.equal(type,this.SYNC_GPU_COMMANDS_COMPLETE)
      assert.equal(flags,0)
      const sync={status:this.TIMEOUT_EXPIRED}
      this.live.add(sync)
      return sync
    },
    clientWaitSync(sync,flags,timeout){
      assert.equal(flags,0)
      assert.equal(timeout,0)
      return sync.status
    },
    deleteSync(sync){assert.ok(this.live.delete(sync))}
  }
}

test('The draw queue polls without waiting and retires completed frames in order',()=>{
  const gl=syncDevice(),q=new FrameQueue(gl)
  assert.ok(q.ready(0))
  q.submitted()
  assert.ok(q.ready(16))
  q.submitted()
  for(let t=32;t<160;t+=16)assert.equal(q.ready(t),false)
  const [first,second]=gl.live
  first.status=gl.ALREADY_SIGNALED
  assert.ok(q.ready(160))
  assert.deepEqual([...gl.live],[second])
  second.status=gl.ALREADY_SIGNALED
  assert.ok(q.ready(176))
  assert.equal(gl.live.size,0)
})

test('A late first poll after a cold shader draw keeps queue protection active',()=>{
  const gl=syncDevice(),q=new FrameQueue(gl)
  q.submitted()
  assert.ok(q.ready(6700))
  q.submitted()
  assert.equal(q.ready(6750),false)
  const [first,second]=gl.live
  first.status=gl.ALREADY_SIGNALED
  assert.ok(q.ready(6920))
  q.submitted()
  assert.equal(q.ready(9550),false)
  second.status=gl.ALREADY_SIGNALED
  assert.ok(q.ready(9600))
  assert.ok(!q.disabled)
})

test('Failed or permanently pending GPU markers cannot freeze the flight loop',()=>{
  for(const error of ['failed','timeout','allocation']){
    const gl=syncDevice(),q=new FrameQueue(gl)
    q.submitted()
    if(error==='failed')[...gl.live][0].status=gl.WAIT_FAILED
    if(error==='allocation')gl.fenceSync=()=>null
    q.submitted()
    if(error==='timeout')assert.equal(q.ready(32),false)
    assert.ok(q.ready(error==='timeout'?2050:33))
    q.submitted()
    assert.equal(gl.live.size,0)
    assert.equal(q.disabled,true)
  }
})

test('A missing animation callback can recover in front without double draws or background ticks',()=>{
  let raf,timer,now
  const host={
    performance:{now:()=>now},document:{hidden:false},
    requestAnimationFrame(fn){assert.equal(raf,null);raf=fn},
    setTimeout(fn,delay){assert.equal(timer,null);timer={fn,delay};return timer},
    clearTimeout(id){if(id===timer)timer=null}
  }
  raf=timer=null
  function animation(t){const fn=raf;raf=null;fn(t)}
  function tick(t){now=t;const {fn}=timer;timer=null;fn()}
  const gl=syncDevice(),q=new FrameQueue(gl,host)
  const draws=[]
  function draw(t){
    draws.push(t)
    q.submitted()
    q.next(draw)
  }
  q.next(draw)
  animation(16)
  assert.equal(timer.delay,100)
  tick(116)
  assert.equal(timer.delay,34)
  animation(109) // Older RAF arrived after the timer.
  assert.deepEqual(draws,[16,116])
  animation(136) // No space in the queue.
  assert.equal(timer.delay,8)
  assert.deepEqual(draws,[16,116])
  for(const fence of gl.live)fence.status=gl.ALREADY_SIGNALED
  tick(144)
  animation(166)
  assert.equal(timer.delay,100)
  assert.deepEqual(draws,[16,116,144,166])
  host.document.hidden=true
  tick(266)
  assert.equal(timer,null)
  assert.equal(draws.length,4)
  assert.equal(q.rescues,2)
  assert.equal(q.skipped,1)
})

test('Automatic detail transitions are bounded and reversible, explicit quality changes apply in menus',()=>{
  const r=new Resolution()
  assert.equal(r.detail(970000,0),1)
  const dim=r.detail(760000,.3)
  assert.ok(dim>=.85&&dim<1)
  assert.ok(r.detail(970000,.016)>dim)
  for(let i=0;i<30;i++)r.detail(760000,1/60)
  assert.equal(r.detail(760000,0),0)
  r.budget({alt:120},'high',0,false,2000000)
  assert.equal(r.detail(2080000,0),1)
})

test('First draw polls without blocking and releases its fence on success, failure and timeout',async()=>{
  const fence={},states=[0,1,2]
  let deleted=0,flushed=0
  const gl={TIMEOUT_EXPIRED:0,CONDITION_SATISFIED:1,ALREADY_SIGNALED:3,
    fenceSync:()=>fence,flush(){flushed++},
    clientWaitSync(sync,flags,timeout){
      assert.equal(sync,fence)
      assert.equal(flags,0)
      assert.equal(timeout,0)
      return states.shift()
    },
    deleteSync(sync){assert.equal(sync,fence);deleted++}}
  assert.ok(await firstFrameReady(gl))
  assert.equal(await firstFrameReady(gl),false)
  assert.equal(await firstFrameReady(gl,0),false)
  assert.equal(await firstFrameReady({...gl,fenceSync:()=>null}),false)
  assert.equal(flushed,3)
  assert.equal(deleted,3)
})
