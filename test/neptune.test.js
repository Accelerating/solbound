import test from 'node:test'
import assert from 'node:assert/strict'
import {failure,iceStrikes} from '../src/failure.js'
import {Flight,bodies,cloudFront,dot,height,len,neptuneAxes,neptunePole,neptuneSite,sub} from '../src/flight.js'

const neptune=bodies[8]
function advance(f,seconds,hz=60){
  for(let i=0;i<seconds*hz;i++)f.step(1/hz)
}
test('The selected dark spot and companion cloud are in the same Neptune frame',()=>{
  const [east,north,spot]=neptuneAxes
  assert.ok(dot(neptuneSite(-22,0),spot)>.9999999)
  assert.ok(dot(neptuneSite(90,0),neptunePole)>.9999999)
  assert.ok(dot(north,cloudFront)*neptune.r>3000)
  const radius=Math.hypot(dot(cloudFront,east)*neptune.r/6500,dot(cloudFront,north)*neptune.r/3300)
  assert.ok(radius>.95&&radius<1.08)
  for(const n of [spot,neptunePole,neptuneSite(12,180),neptuneSite(-90,0)]){
    const f=Flight.mapOrbit(neptune,false,n)
    assert.ok(dot(f.aimSite,n)>.99999)
    f.guide()
    advance(f,20)
    assert.equal(f.phase,'fall')
    assert.ok(dot(f.fallPoint,n)>.99999)
    assert.ok(Math.abs(len(f.normal)-1)<1e-8)
  }
})

test('The dark spot flyby tracks the chosen front across both guided legs',()=>{
  const f=Flight.neptuneApproach(false)
  assert.equal(f.assisted,false)
  assert.equal(f.body,neptune)
  assert.equal(f.phase,'orbit')
  assert.equal(f.gust,0)
  let time,peak=0
  while(f.guided&&f.time<34){
    const {forward,up,alt}=f
    f.step(1/60)
    assert.ok(dot(forward,f.forward)>.999985&&dot(up,f.up)>.999985)
    assert.ok(f.alt<=alt+1e-5)
    peak=Math.max(f.gust,peak)
    if(f.alt<110)time??=f.time
    if(f.phase==='descent')assert.ok(dot(f.site,cloudFront)>.9999999)
  }
  assert.equal(f.phase,'fall')
  assert.ok(f.time-time>5)
  assert.ok(peak>.69&&peak<=1)
  assert.ok(dot(f.normal,cloudFront)>.9999999)
  const speed=f.speed
  f.step(1/60)
  assert.ok(Math.abs(f.speed-speed)<.1)
})

test('Free look leaves the route intact and a flight input gives back control',()=>{
  const f=Flight.neptuneApproach()
  advance(f,7)
  f.rotate(-.55,.21)
  const look=f.forward
  advance(f,16)
  assert.equal(f.phase,'descent')
  assert.ok(dot(f.forward,look)>.99999999)
  assert.ok(dot(f.site,cloudFront)>.99999999)
  f.step(1/60,{brake:true})
  assert.equal(f.phase,'free')
  const here=f.normal
  f.landBelow()
  advance(f,19)
  assert.equal(f.phase,'fall')
  assert.ok(dot(f.fallPoint,here)>.9999999)
  const g=Flight.neptuneApproach()
  advance(g,4)
  g.step(1/60,{thrust:1})
  assert.equal(g.phase,'free')
})

test('Unpowered crosswind, cloud depth and storm events agree at 30, 60 and 120 Hz',()=>{
  let finalPosition
  for(const hz of [30,60,120]){
    const f=Flight.neptuneApproach()
    advance(f,33,hz)
    assert.equal(f.phase,'fall')
    const events=new Set()
    while(f.time<47&&f.phase==='fall'){
      const before=f.depth
      f.step(1/hz,{lift:1,brake:true})
      assert.ok(f.depth>before)
      assert.ok(Math.abs(height(f.pos,neptune)+f.depth)<1e-5)
      assert.equal(f.power,0)
      if(f.discharge[2]>.1)events.add(f.discharge[0])
    }
    assert.deepEqual([...events],[1,2,3,4])
    assert.equal(f.phase,'dead')
    assert.equal(f.damage,1)
    const drift=len(sub(f.fallPoint,f.normal))*neptune.r
    assert.ok(drift>6&&drift<7)
    if(finalPosition)assert.ok(len(sub(finalPosition,f.pos))<.001)
    finalPosition=f.pos
  }
})

test('The guided descent frames the dark basin to port and the northern jet to starboard',()=>{
  const f=Flight.neptuneApproach().startClock()
  advance(f,26)
  const [east,north,spot]=neptuneAxes
  const radius=n=>{
    const x=dot(n,east)*neptune.r/6500
    return Math.hypot(x,dot(n,north)*neptune.r/3300+.073*x+.052*Math.sin(3*x))
  }
  assert.ok(dot(f.normal,spot)>.96)
  assert.ok(radius(f.normal)<.91)
  assert.ok(dot(f.forward,f.normal)<-.31)
  assert.ok(dot(f.right,north)>.89)
  advance(f,4)
  assert.ok(radius(f.normal)>.93&&radius(f.normal)<.975)
  assert.ok(dot(f.forward,east)<-.92)
  assert.ok(dot(f.right,north)>.95)
})

test('Three starboard strikes fracture the pane before it opens and the recorder cuts out',()=>{
  const hits=iceStrikes.slice(0,3)
  assert.ok(hits.every(([x,y])=>x>.4&&x<.9&&Math.abs(y)<.5))
  assert.equal(new Set(hits.map(([x,y])=>[x,y].join())).size,3)
  assert.deepEqual(iceStrikes[3].slice(0,2),hits[2].slice(0,2))
  for(const hz of [30,60,120,144]){
    const f=Flight.neptuneApproach().startClock()
    advance(f,33,hz)
    const times=[]
    let cut
    while(f.phase==='fall'&&f.time<46){
      const {index,shock}=failure(f)
      if(index===times.length){
        assert.ok(shock>.7)
        times.push(f.elapsed)
      }
      if(f.recording)cut??=f.elapsed
      f.step(1/hz)
    }
    assert.equal(times.length,4)
    for(const [i,expected] of [1.55,3.5532,6.1614,8.9838].entries()){
      assert.ok(Math.abs(times[i]-expected)<1/hz+.001)
    }
    assert.ok(cut-times[3]>1&&cut-times[3]<1.08)
    assert.equal(f.phase,'dead')
  }
})
