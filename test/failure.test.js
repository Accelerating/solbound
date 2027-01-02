import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,dot,len,sub} from '../src/flight.js'
import {failure} from '../src/failure.js'

const approaches=[Flight.solarApproach,Flight.stormApproach,Flight.ringApproach,Flight.uranusApproach,Flight.neptuneApproach]

function approach(fly){
  const f=fly(false)
  assert.equal(f.assisted,false)
  for(let i=0;i<60*70&&f.overload<.025;i++)f.step(1/60)
  assert.equal(f.phase,'descent')
  return f
}

test('All five entries leave time for an escape burn before losing control',()=>{
  for(const fly of approaches){
    const f=approach(fly)
    const start=f.time,full=f.engineAuthority
    while(f.guided&&f.overload<.69)f.step(1/60)
    const probe=Object.assign(Object.create(Flight.prototype),f)
    while(probe.guided)probe.step(1/60)
    assert.ok(probe.time-start>5)
    assert.ok(f.engineAuthority<full&&f.engineAuthority>.5)
    const low=f.alt
    for(let i=0;i<6*60;i++)f.step(1/60,{lift:1,brake:true})
    assert.equal(f.phase,'free')
    assert.ok(f.alt>low&&f.verticalSpeed>0)
    assert.equal(f.engineAuthority,1)
    assert.equal(f.damage,0)
  }
  assert.equal(new Flight().engineAuthority,1)
  assert.equal(failure(new Flight()),null)
})

test('Failure locks propulsion but not the pilot’s view or the independent fall trajectory',()=>{
  for(const fly of approaches){
    const f=approach(fly)
    while(f.guided)f.step(1/60)
    const copy=Object.assign(Object.create(Flight.prototype),f)
    for(let i=0;i<45;i++){
      f.step(1/60,{thrust:1,lift:1,yaw:.025,pitch:-.003})
      copy.step(1/60)
    }
    assert.equal(f.phase,'fall')
    assert.equal(f.engineAuthority,0)
    assert.equal(f.power,0)
    assert.ok(len(sub(f.pos,copy.pos))<1e-5)
    assert.ok(dot(f.forward,copy.forward)<.75)
    f.guide(bodies[3])
    assert.equal(f.phase,'fall')
  }
})

test('Individual structural failures trigger once each, in order, at 30 and 120 Hz',()=>{
  const causes=new Set()
  for(const fly of approaches){
    let previous
    for(const hz of [30,120]){
      const f=approach(fly)
      const stages=new Set(),events=new Set()
      for(let i=0;i<hz*21&&!f.locked;i++)f.step(1/hz)
      assert.equal(f.phase,'fall')
      for(let i=0;i<hz*(f.body.id===5?19:14)&&f.phase==='fall';i++){
        const {progress,index,state,shock}=failure(f)
        assert.ok(progress>=0&&progress<=1&&shock>=0&&shock<=1)
        if(index>=0)events.add(index)
        stages.add(state)
        f.step(1/hz)
      }
      assert.equal(f.phase,'dead')
      assert.equal(f.fallProgress,1)
      const result=failure(f)
      assert.equal(f.recording.cause,result.cause)
      if(f.deepAtmosphere){
        assert.ok(f.recording.depth>0&&f.recording.depth<f.depth)
        assert.ok(f.recording.pressure<result.pressure)
      }else assert.ok(f.recording.temperature>1000&&f.recording.temperature<f.temperature)
      assert.equal(result.pressure>0,f.deepAtmosphere)
      causes.add(result.cause)
      assert.equal(stages.size,4)
      assert.deepEqual([...events],[0,1,2,3])
      if(previous)assert.deepEqual([...stages],previous)
      previous=[...stages]
    }
  }
  assert.equal(causes.size,5)
})

test('The detached hull keeps rotating independently of a change of view',()=>{
  const f=approach(Flight.ringApproach)
  while(f.guided||f.fallProgress<.47)f.step(1/60)
  const straight=Object.assign(Object.create(Flight.prototype),f)
  f.look(.72,-.12)
  for(let i=0;i<60;i++){f.step(1/60);straight.step(1/60)}
  assert.ok(dot(f.forward,straight.forward)<.9)
  assert.ok(dot(f.capsule.forward,straight.forward)>.9999999)
  assert.ok(dot(f.capsule.up,straight.up)>.9999999)
})
