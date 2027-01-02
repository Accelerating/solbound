import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,sub,dot,len,norm,scale,height} from '../src/flight.js'

function contact(f,hz=60){
  const start=f.time
  let low
  while(!f.locked&&f.time-start<55){
    if(f.alt<5000)low??={normal:f.normal,time:f.time}
    f.step(1/hz)
  }
  assert.equal(f.phase,'fall')
  return low
}

test('Solar pass skims the active region and keeps its entry velocity across frame rates',()=>{
  let reference
  for(const hz of [30,60,120,144]){
    const f=Flight.solarApproach().startClock()
    const low=contact(f,hz)
    assert.ok(f.time-low.time>10)
    assert.ok(len(sub(f.normal,low.normal))*f.body.r>9000)
    const {sink,lateral,duration}=f.solarFall
    assert.ok(sink>250&&sink<350&&lateral>2*sink)
    assert.ok(dot(f.forward,f.normal)>-.6)
    const speed=f.speed
    for(let i=0;i<hz*2;i++){
      f.step(1/hz)
      if(!i)assert.ok(Math.abs(f.speed-speed)<10)
    }
    assert.ok(height(f.pos,f.body)<-500)
    if(reference){
      assert.ok(Math.abs(reference.duration-duration)<.001)
      assert.ok(len(sub(reference.pos,f.pos))<.1)
    }else reference={pos:f.pos,duration}
  }
})

test('Solar penetration depends on incoming velocity, not a change of view',()=>{
  const f=Flight.solarApproach(),other=Flight.solarApproach()
  for(let i=0;i<60*39;i++){
    if(i===60*21)other.look(2.8,.13)
    f.step(1/60)
    other.step(1/60)
    assert.ok(len(sub(f.pos,other.pos))<1e-5)
  }
  assert.equal(other.phase,'fall')
  assert.equal(f.fallProgress,other.fallProgress)
  assert.ok(dot(f.forward,other.forward)<0)
})

test('A high-speed head-on impact burns through faster than a glancing pass',()=>{
  const direct=Flight.solarDive(),oblique=Flight.diveTrial(bodies[0]),skim=Flight.solarApproach()
  for(const f of [direct,oblique,skim])contact(f)
  assert.ok(direct.solarFall.duration<oblique.solarFall.duration)
  assert.ok(oblique.solarFall.duration<skim.solarFall.duration)
  assert.ok(direct.solarFall.duration<7&&skim.solarFall.duration>10)
  for(let i=0;i<7*60;i++)direct.step(1/60)
  assert.equal(direct.phase,'dead')
  assert.ok(direct.recording.temperature>1000)
})

test('Even a boosted direct dive stays inside the photosphere until burnout',()=>{
  const f=Flight.trial(bodies[0])
  f.setCruise(scale(f.normal,-1500000))
  contact(f)
  const entry=f.normal
  for(let i=0;i<420&&f.phase==='fall';i++){
    f.step(1/60)
    const radial=sub(f.pos,f.body.pos)
    assert.ok(len(radial)<f.body.r)
    assert.ok(dot(norm(radial),entry)>.99)
  }
  assert.equal(f.phase,'dead')
})
