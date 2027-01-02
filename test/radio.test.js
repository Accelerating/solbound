import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,moonSite,neptuneSite,saturnAxes,saturnEquator,saturnPole} from '../src/flight.js'
import {Radio,earthLink} from '../src/radio.js'
import {cabinLevels,HullStress} from '../src/acoustics.js'
import {add,scale,sub,len} from '../src/vector.js'
import {failure,powerLoss} from '../src/failure.js'

const tick=(f,n,input)=>{for(let i=0;i<n;i++)f.step(1/60,input)}
const close=(a,b)=>assert.ok(Math.abs(a-b)<1e-6,a+' vs '+b)

test('Earth link uses compressed surface distance and a two-way ping with turnaround',()=>{
  const near=new Flight().startClock()
  const far=Flight.mapOrbit(bodies[8],true,neptuneSite(-22,0)).startClock()
  const a=earthLink(near),b=earthLink(far)
  close(a.distance,near.alt)
  close(b.delay,(len(sub(far.pos,far.world[3].pos))-6371)/299792.458)
  assert.ok(a.strength>.99&&b.strength>.08&&b.strength<.15&&b.delay>100)
  const radio=new Radio(far)
  assert.ok(radio.ping())
  assert.ok(!radio.ping())
  far.look(.5,-.3)
  radio.update(far,0)
  close(radio.remaining,2*b.delay+.65)
  radio.update(far,2*b.delay)
  assert.equal(radio.lastHeard,null)
  radio.update(far,.66)
  assert.equal(radio.message,'reply')
  assert.equal(radio.remaining,0)
  radio.update(far,3)
  assert.equal(radio.message,null)
})

test('Only bodies between Earth and the craft block the receiver, including oblate Saturn',()=>{
  const f=new Flight().startClock()
  const [east,pole]=saturnAxes
  f.pos=[0,0,0]
  f.world[3].pos=scale(east,600000)
  f.world[6].pos=add(scale(east,300000),scale(pole,saturnPole+50))
  f.refresh()
  assert.equal(earthLink(f).blocker,null)
  f.world[6].pos=add(scale(east,300000),scale(pole,saturnPole-50))
  assert.equal(earthLink(f).blocker,f.world[6])
  f.world[6].pos=scale(east,600000+saturnEquator)
  f.world[9].pos=scale(east,-30000)
  assert.equal(earthLink(f).blocker,null)
  f.world[9].pos=scale(east,30000)
  f.world[1].pos=scale(east,260000)
  assert.equal(earthLink(f).blocker,f.world[9])
})

test('A below-datum lunar pad can see Earth on the near side only',()=>{
  for(const lon of [0,180]){
    const moon=bodies[9]
    const f=Flight.trial(moon,true,moonSite(0,lon),moon).startClock()
    f.bindTerrain(f.body,()=>-2)
    f.landBelow();tick(f,360)
    assert.equal(f.phase,'landed')
    assert.equal(earthLink(f).blocker,lon?f.body:null)
    f.setRate(86400)
    tick(f,900)
    assert.equal(earthLink(f).blocker,lon?f.body:null)
  }
})

test('The moving Moon interrupts a pending reply, then reception resumes with no stale acknowledgement',()=>{
  const f=Flight.lunarOrbit(true,moonSite(0,-120)).startClock()
  f.setRate(86400)
  const radio=new Radio(f,()=>0)
  const step=sec=>{tick(f,sec*60);radio.update(f,sec)}
  step(2)
  assert.ok(radio.ping())
  step(.5)
  assert.equal(radio.message,'silence')
  assert.equal(radio.remaining,0)
  assert.equal(radio.link.blocker,f.body)
  assert.equal(radio.link.strength,0)
  assert.ok(!radio.ping())
  step(4.5)
  assert.equal(radio.message,'acquired')
  assert.equal(radio.lastHeard,null)
  step(4)
  assert.equal(radio.message,'beacon')
  close(radio.lastHeard,11)
})

test('Engine mounts react to boost, normal burns and braking but not inertial speed or time lapse',()=>{
  for(const input of [{thrust:1},{thrust:1,boost:true},{strafe:1},{lift:1}]){
    const f=new Flight(false).startClock()
    tick(f,30,input)
    assert.ok(cabinLevels(f).burn>=.2)
    tick(f,1)
    assert.ok(f.speed>0)
    assert.equal(cabinLevels(f).burn,0)
    tick(f,1,{brake:true})
    assert.ok(cabinLevels(f).burn>0)
    f.setRate(600)
    assert.equal(cabinLevels(f).burn,0)
  }
})

test('Sustained temperatures settle, unloading the drive reverses hull strain',()=>{
  const f=new Flight()
  const stress=new HullStress(()=>0)
  assert.equal(stress.update(f,0,.25),0)
  const cycle=burn=>Array.from({length:180},()=>stress.update(f,burn,.25))
  assert.ok(cycle(1).some(x=>x>0))
  assert.ok(cycle(1).every(x=>x===0))
  assert.ok(cycle(0).some(x=>x<0))
})

test('Five different blackout timelines cut receiver, alarms, fan, then avionics before hull loss',()=>{
  for(const body of bodies.filter(b=>b.fatal)){
    const f=Flight.trial(body).startClock()
    f.setPhase('fall')
    const duration=body.id===0?10:body.id===5?18:12.6
    const cut=failure(f).cut*duration
    f.elapsed=cut*.32
    assert.ok(earthLink(f).offline)
    assert.equal(earthLink(f).strength,0)
    assert.ok(cabinLevels(f).fan>0)
    f.elapsed=cut*.8
    assert.equal(cabinLevels(f).fan,0)
    assert.ok(cabinLevels(f).circuits>0)
    f.elapsed=cut*1.01
    assert.equal(powerLoss(f),1)
    assert.equal(cabinLevels(f).circuits,0)
    assert.ok(f.fallProgress<1)
  }
})
