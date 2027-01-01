import {test} from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,add,sub,norm,scale,moonSite,marsSite} from '../src/flight.js'
import {Expedition,destinations} from '../src/expedition.js'
import {trace,planetButton,objective,summary} from '../src/voyage.js'
import {setLanguage} from '../src/i18n.js'

function tick(f,trip,input={},dt=1/60){
  if(f.nearGround&&!f.hasTerrain)f.bindTerrain(f.body,()=>0)
  const old=f.phase
  f.step(dt,input)
  trip.step(f,old,dt)
}
function until(f,trip,done,limit=3600){
  for(let i=0;i<limit&&!done();i++)tick(f,trip)
  assert.ok(done(),f.body.en+' '+f.phase)
}
function land(f,trip,id){
  if(f.body.id!==id){
    f.guide(bodies[id])
    until(f,trip,()=>!f.guided)
    assert.equal(f.body.id,id)
  }
  f.landBelow()
  until(f,trip,()=>f.phase==='landed')
}

test('An Earth landing alone does not end an expedition, even after a local takeoff',()=>{
  const f=new Flight().startClock(),trip=new Expedition(f,true)
  assert.equal(trip.message.key,'launchSignal')
  for(let i=0;i<310;i++)tick(f,trip)
  assert.equal(trip.message.key,'firstCourse')
  land(f,trip,3)
  assert.equal(trip.finished,false)
  assert.equal(trip.landings.size,0)
  f.takeOff()
  for(let i=0;i<160;i++)tick(f,trip)
  land(f,trip,3)
  assert.equal(trip.reportDue(f),false)
  assert.equal(trip.log.read().length,2)
})

test('Fly to the Moon, collect once, return to Earth and show a single frozen report',()=>{
  const f=new Flight().startClock(),trip=new Expedition(f)
  land(f,trip,9)
  assert.equal(trip.landings.size,1)
  assert.equal(trip.finished,false)
  f.takeOff()
  for(let i=0;i<160;i++)tick(f,trip)
  f.damage=.23
  land(f,trip,9)
  assert.deepEqual([...trip.landings],[9])
  land(f,trip,3)
  assert.ok(trip.finished&&!trip.perfect)
  const report=summary(trip)
  assert.ok(report.includes('Moon')&&report.includes('77%'))
  assert.ok(trip.distance>80000&&trip.elapsed>50)
  assert.equal(trip.reportDue(f),false)
  for(let i=0;i<200;i++)tick(f,trip)
  assert.equal(trip.reportDue(f),true)
  assert.equal(trip.reportDue(f),false)
  f.takeOff()
  for(let i=0;i<30;i++)tick(f,trip)
  assert.equal(summary(trip),report)
  const fresh=new Expedition(new Flight())
  assert.equal(fresh.landings.size+fresh.surveys.size+fresh.distance+fresh.elapsed,0)
  assert.equal(fresh.log.read().length,0)
  assert.equal(fresh.finished,false)
})

test('All eight distinct destinations plus a safe landing on Earth unlock the full ending',()=>{
  const f=new Flight().startClock(),trip=new Expedition(f)
  for(const id of [9,1,2,4,10,11,12,13])land(f,trip,id)
  assert.equal(trip.landings.size,destinations.length)
  assert.equal(trip.finished,false)
  land(f,trip,3)
  assert.ok(trip.perfect&&trip.finished)
  assert.ok(trace(trip).includes('courseLine'))
  assert.doesNotMatch(trace(trip),/NaN|Infinity/)
  assert.ok(trip.trail.length<=1200)
})

test('No credit for starting on a pad, jumping between presets or crashing on Earth',()=>{
  const f=Flight.trial(bodies[9],true)
  f.setPhase('landed')
  const trip=new Expedition(f)
  tick(f,trip)
  assert.equal(trip.landings.size,0)
  const moon=Flight.trial(bodies[9],true)
  trip.join(moon)
  land(moon,trip,9)
  const km=trip.distance
  const earth=Flight.diveTrial(bodies[3])
  trip.join(earth)
  assert.equal(trip.distance,km)
  assert.match(trace(trip),/M.*M/)
  until(earth,trip,()=>earth.locked)
  assert.equal(earth.phase,'impact')
  assert.equal(trip.finished,false)
  assert.equal(trip.log.read()[0].kind,'impact')
})

test('The five risky surveys can be completed on their flight paths before destruction',()=>{
  for(const start of [Flight.solarApproach,Flight.stormApproach,Flight.ringApproach,Flight.uranusApproach,Flight.neptuneApproach]){
    const f=start().startClock(),trip=new Expedition(f)
    for(let i=0;i<3000&&!f.locked&&!trip.surveys.size;i++){
      tick(f,trip,trip.closePass!=null?{brake:true,lift:1}:{})
    }
    assert.ok(!f.locked&&trip.surveys.has(f.body.id),f.body.en)
    assert.equal(trip.landings.size,0)
    assert.equal(trip.finished,false)
  }
  const f=Flight.stormApproach(),trip=new Expedition(f)
  until(f,trip,()=>f.locked)
  assert.equal(trip.surveys.size,0,'a one-way plunge does not count as an escape')
})

test('Local surveys use the actual site, not just the selected body',()=>{
  for(const body of bodies.slice(10)){
    const f=Flight.satelliteApproach(body).startClock(),trip=new Expedition(f)
    until(f,trip,()=>f.phase==='landed')
    assert.ok(trip.surveys.has(body.id))
  }
  for(const [id,site,visible] of [[4,marsSite(-10,-69)],[9,moonSite(0,0),true],[9,moonSite(0,180),false]]){
    const f=Flight.trial(bodies[id],true,site,bodies[id]),trip=new Expedition(f)
    land(f,trip,id)
    if(id===9){
      f.orient(norm(sub(bodies[3].pos,f.pos)),[0,1,0])
      tick(f,trip)
      assert.equal(trip.surveys.has(id),visible)
    }else assert.ok(trip.surveys.has(id))
  }
  const f=Flight.trial(bodies[1],true)
  const trip=new Expedition(f)
  const n=norm([bodies[0].pos[1]-f.body.pos[1],f.body.pos[0]-bodies[0].pos[0],0])
  f.pos=add(f.body.pos,scale(n,f.body.r+.18))
  f.refresh()
  land(f,trip,1)
  assert.ok(trip.surveys.has(1))
  const venus=Flight.trial(bodies[2],true),cloud=new Expedition(venus)
  land(venus,cloud,2)
  assert.equal(cloud.surveys.size,0)
  venus.guide()
  until(venus,cloud,()=>!venus.guided)
  land(venus,cloud,2)
  assert.ok(cloud.surveys.has(2))
})

test('Observation time is excluded and each map objective is bilingual',()=>{
  const f=new Flight().startClock(),trip=new Expedition(f)
  f.setRate(60)
  for(let i=0;i<60;i++)tick(f,trip)
  assert.equal(trip.elapsed+trip.distance,0)
  for(const locale of ['zh-CN','en']){
    setLanguage(locale)
    for(const b of bodies){
      assert.doesNotMatch(planetButton(trip,b)+objective(trip,b),/undefined|NaN/)
    }
  }
})
