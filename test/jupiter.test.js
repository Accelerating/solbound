import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,dot,height,jupiterAxes} from '../src/flight.js'
import {localVector} from '../src/ephemeris.js'
import {failure,recordLoss} from '../src/failure.js'

const jupiter=bodies[5],spot=jupiterAxes[2]
const advance=(f,phase,limit=20)=>{
  for(let i=0;i<limit*60&&f.phase!==phase;i++)f.step(1/60)
  assert.equal(f.phase,phase)
}

test('The storm pass crosses the same spot as an ordinary Earth transfer',()=>{
  const normal=Flight.trial(jupiter)
  assert.equal(normal.phase,'free')
  assert.ok(dot(normal.aimSite,spot)>1-1e-8)
  const f=Flight.stormApproach(false)
  assert.equal(f.assisted,false)
  assert.equal(f.phase,'orbit')
  assert.equal(f.body,jupiter)
  const height0=f.alt
  advance(f,'descent')
  assert.ok(height0>f.alt*10)
  assert.ok(dot(f.site,spot)>1-1e-8)
  const up=f.up
  f.step(1/60)
  assert.ok(dot(up,f.up)>.99999,'preserve bank at handover')
  advance(f,'fall')
  assert.ok(dot(f.normal,spot)>1-1e-8)
  assert.equal(f.depth,0)
  assert.equal(f.damage,0)
})

test('Looking around across the approach and descent keeps the storm pass on course',()=>{
  const f=Flight.stormApproach()
  for(let i=0;i<420;i++)f.step(1/60)
  f.rotate(.47,.22)
  const view=f.forward
  advance(f,'descent')
  assert.ok(dot(f.forward,view)>.99999)
  assert.ok(dot(f.site,spot)>1-1e-8)
  advance(f,'fall')
  assert.ok(dot(f.normal,spot)>1-1e-8)
})

test('Pilot can abort either leg, dive vertically away from the vortex and lose control below the deck',()=>{
  for(const phase of ['orbit','descent']){
    const f=Flight.stormApproach()
    advance(f,phase)
    f.step(1/60,{thrust:1})
    assert.equal(f.phase,'free')
    const here=f.normal
    f.landBelow()
    advance(f,'fall')
    assert.ok(dot(f.normal,here)>.999999)
    assert.ok(dot(f.normal,spot)<.999)
    f.guide(bodies[3])
    assert.equal(f.phase,'fall')
    assert.equal(f.target,jupiter)
  }
})

test('The plunge follows the same depth and discharge sequence at different frame rates',()=>{
  for(const fps of [30,60,120]){
    const f=Flight.stormApproach()
    advance(f,'fall',32)
    const strikes=new Set(),start=f.time
    let lastFlash=0
    for(let i=0;i<fps*19&&f.phase!=='dead';i++){
      const {depth,damage}=f
      f.step(1/fps,{brake:true,lift:1})
      assert.ok(f.depth>=depth&&f.damage>=damage)
      assert.ok(Math.abs(f.depth+height(f.pos,jupiter))<1e-6)
      assert.equal(f.power,0)
      if(f.discharge[2]>0)lastFlash=f.time
      if(f.discharge[2]>.1)strikes.add(f.discharge[0])
    }
    assert.deepEqual([...strikes],[1,2,3,4,5,6])
    assert.equal(f.phase,'dead')
    assert.equal(f.damage,1)
    assert.ok(f.time-lastFlash>=3.7)
    assert.ok(Math.abs(f.time-start-18)<=1/fps+1e-8)
    assert.ok(Math.abs(f.depth-378)<.001)
    assert.equal(f.discharge[2],0)
  }
})

test('The approach carries forward motion through the cloud banks and eases into free fall',()=>{
  const f=Flight.stormApproach()
  advance(f,'descent')
  while(f.alt>100)f.step(1/60)
  const start=f.time,above=f.normal
  while(f.phase==='descent'&&f.time<start+8){
    const view=f.forward,h=f.alt
    f.step(1/60)
    assert.ok(f.alt<h)
    assert.ok(Math.acos(Math.min(1,dot(view,f.forward)))*60<.21,'abrupt pitch during entry')
  }
  assert.equal(f.phase,'fall')
  assert.ok(f.time-start>=4)
  assert.ok(Math.acos(dot(above,f.normal))*jupiter.r>100,'keep moving across the storm')
  const speed=f.speed
  f.step(1/60)
  assert.ok(Math.abs(speed-f.speed)<.1)
})

test('The live pass crosses the lip and falls inside the rotating Red Spot clearing',()=>{
  const f=Flight.stormApproach().startClock()
  // Same storm-relative coordinates as the volume, in kilometres.
  const offset=()=>{
    const n=localVector(f.body,f.normal)
    return Math.hypot(.47*(dot(n,jupiterAxes[0])*jupiter.r+352),dot(n,jupiterAxes[1])*jupiter.r)
  }
  while(f.time<23)f.step(1/60)
  assert.ok(offset()>100)
  advance(f,'fall')
  assert.ok(offset()<12)
  const here=offset()
  f.rotate(1.28,-.39)
  for(let i=0;i<600;i++)f.step(1/60)
  assert.ok(Math.abs(here-offset())<.001)
})

test('Strokes recede before telemetry freezes and the last two joints fail in darkness',()=>{
  const f=Flight.stormApproach().startClock()
  advance(f,'fall',32)
  const peaks=[],depths=[]
  let lastLight=0,cut,previousPressure=0
  for(let i=0;i<19*60&&f.phase==='fall';i++){
    const [id,depth,pulse]=f.discharge
    const {index,pressure}=failure(f)
    assert.ok(pressure>=previousPressure)
    previousPressure=pressure
    if(pulse>0){
      lastLight=f.time
      peaks[id-1]=Math.max(peaks[id-1]||0,pulse)
      depths[id-1]=depth
    }
    if(recordLoss(f))cut??=f.time
    if(index>=2)assert.ok(cut<f.time&&pulse===0)
    f.step(1/60)
  }
  assert.equal(peaks.length,6)
  assert.ok(depths.every((d,i)=>!i||d>depths[i-1]))
  assert.ok(peaks[0]<peaks[1]&&peaks[1]<peaks[2])
  assert.ok(peaks[2]>peaks[3]&&peaks[3]>peaks[4]&&peaks[4]>peaks[5])
  assert.ok(lastLight<cut&&f.time-cut>3)
})

test('Jovian drag slows the unpowered plunge before contact, without arresting it',()=>{
  for(const hz of [30,60,120]){
    const f=Flight.trial(jupiter)
    let start
    for(let i=0;i<42*hz&&f.phase==='free';i++){
      if(f.alt<100)start??=f.time
      const h=f.alt
      f.step(1/hz)
      assert.ok(f.alt<h)
    }
    assert.equal(f.phase,'fall')
    assert.ok(f.time-start>3&&f.time-start<4)
    const speed=f.speed
    f.step(1/hz)
    assert.ok(Math.abs(speed-f.speed)<.6)
  }
})
