import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,earthAxes,earthSite,orbitRadius,saturnAxes,ringPosition,gravityAt} from '../src/flight.js'
import {day,spinDays,yearDays,worldVector,localVector,solarReading,timeRates} from '../src/ephemeris.js'
import {observe,watches} from '../src/observations.js'
import {add,sub,len,norm,scale,dot,cross} from '../src/vector.js'
import {sunlightAt} from '../src/light.js'
import {Cockpit} from '../src/cockpit.js'

const close=(a,b,tol=1e-7)=>assert.ok(Math.abs(a-b)<tol,a+' vs '+b)
const same=(a,b,tol)=>close(len(sub(a,b)),0,tol)
const tick=(f,seconds,hz=60)=>{
  for(let i=0;i<Math.round(seconds*hz);i++)f.step(1/hz)
}
test('Independent clocks reproduce the epoch, periods and handedness without moving the catalog',()=>{
  const a=new Flight().startClock(),b=new Flight().startClock()
  a.clock.at(0)
  for(const w of a.world)same(w.pos,bodies[w.id].pos)
  for(let i=1;i<=8;i++){
    a.clock.at(day*yearDays[i])
    same(a.world[i].pos,bodies[i].pos)
  }
  const earth=a.world[3]
  a.clock.at(day*spinDays[3]/4)
  same(worldVector(earth,earthAxes[2]),earthAxes[0])
  const venus=a.world[2]
  a.clock.at(day*Math.abs(spinDays[2])/4)
  same(worldVector(venus,[0,0,1]),[-1,0,0])
  for(const w of b.world)same(w.pos,bodies[w.id].pos)
  assert.equal(b.clock.seconds,0)
})

test('Five moons orbit their moving planet with the near-side meridian locked to it',()=>{
  const f=new Flight().startClock()
  for(const days of [.16,32.9,1205,34000]){
    f.clock.at(day*days)
    for(const b of f.world.slice(9)){
      const parent=b.primary||3
      const delta=sub(f.world[parent].pos,b.pos)
      const near=localVector(b,norm(delta))
      same(near,norm(sub(bodies[parent].pos,bodies[b.id].pos)))
      close(len(delta),len(sub(bodies[parent].pos,bodies[b.id].pos)))
    }
  }
})

test('Nine landing pads keep their footing, camera, heading and local gravity through a month',()=>{
  for(const b of bodies.filter(b=>!b.fatal)){
    const f=Flight.trial(b,true).startClock(),c=new Cockpit()
    const sample=n=>dot(n,[.08,.11,-.14])
    f.bindTerrain(f.body,sample)
    f.landBelow()
    tick(f,5)
    assert.equal(f.phase,'landed',b.en)
    const n=localVector(f.body,f.normal),view=localVector(f.body,f.forward)
    const pose=c.update(f,.1).frame
    f.setRate(day)
    tick(f,30,30)
    same(localVector(f.body,f.normal),n,1e-9)
    same(localVector(f.body,f.forward),view,1e-9)
    same(c.update(f,.1).frame,pose,1e-9)
    close(f.alt,0)
    close(len(sub(f.pos,f.body.pos)),b.r+sample(n))
    same(f.gravity,gravityAt(f.pos,f.world),1e-12)
    assert.ok(dot(norm(f.gravity),f.normal)<-.999999)
    f.step(1/60,{lift:1})
    assert.equal(f.clock.rate,1)
    assert.equal(f.phase,'hover')
    assert.ok(f.alt>0)
  }
})

test('An aimed descent follows the selected material point during rotation, including free look',()=>{
  const earth=bodies[3],site=earthSite(47,-16)
  const f=Flight.mapOrbit(earth,true,site).startClock()
  f.guide()
  f.look(.4,-.3)
  for(let i=0;i<1500&&f.guided;i++){
    if(f.nearGround&&!f.hasTerrain)f.bindTerrain(f.body,()=>.24)
    f.step(1/60)
  }
  assert.equal(f.phase,'landed')
  same(localVector(f.body,f.normal),site,1e-9)
  assert.ok(len(sub(f.normal,site))>.0001)
})

test('All moving destinations are reachable from all parking orbits away from the epoch',()=>{
  for(const a of bodies)for(const b of bodies){
    if(a===b)continue
    const f=new Flight().startClock()
    f.clock.at(day*118.25)
    const from=f.world[a.id]
    const axis=a.id?norm(sub(a.pos,bodies[0].pos)):[0,1,0]
    f.pos=add(from.pos,scale(axis,orbitRadius(a)))
    f.refresh()
    f.guide(b)
    for(let i=0;i<1100&&f.guided;i++){
      f.step(.05)
      assert.ok(f.alt>.01,a.en+' to '+b.en)
    }
    assert.equal(f.phase,'free')
    assert.equal(f.body,f.world[b.id])
    close(len(sub(f.pos,f.body.pos)),orbitRadius(b))
  }
})

test('Rate changes hold the ship, leave the driving clock alone and release on input or guidance',()=>{
  const f=new Flight().startClock()
  f.guide(bodies[4])
  f.setRate(600)
  assert.equal(f.guided,false)
  tick(f,2)
  close(f.time,2)
  close(f.clock.seconds,1200)
  const site=f.pos
  f.setRate(0)
  f.look(.35,.05)
  tick(f,4)
  same(f.pos,site)
  close(f.clock.seconds,1200)
  f.step(.1,{thrust:1})
  assert.equal(f.observing,false)
  close(f.clock.seconds,1200.1)
  assert.ok(f.speed>0)
  f.setRate(600)
  f.guide()
  assert.equal(f.clock.rate,1)
  assert.equal(f.phase,'route')
  assert.ok(!timeRates(f).includes(day*30))
  assert.ok(timeRates(observe('season')).includes(day*30))
})

test('Time-lapse starts and sky motion are independent of rendering frame rate',()=>{
  for(const [id] of watches){
    const low=observe(id),high=observe(id)
    tick(low,6,30)
    tick(high,6,120)
    same(low.pos,high.pos,1e-6)
    same(low.forward,high.forward)
    close(low.clock.seconds,high.clock.seconds)
    assert.ok(low.observing)
    close(dot(low.up,low.forward),0)
    assert.equal(low.body.id,high.body.id)
  }
})

test('The sea sees first light and the evening limb rotates city lights into darkness',()=>{
  const f=observe('sunrise')
  assert.ok(solarReading(f).minutes<330)
  assert.equal(sunlightAt(f).light,0)
  tick(f,16)
  assert.equal(sunlightAt(f).light,1)
  assert.ok(solarReading(f).altitude>12)
  const orbital=observe('night'),start=orbital.forward
  const city=earthSite(31,121)
  const daylight=()=>dot(worldVector(orbital.body,city),sunlightAt(orbital).sun)
  assert.ok(daylight()>0)
  tick(orbital,13)
  assert.ok(daylight()<0)
  same(orbital.forward,start)
})

test('Io crosses the foreground and a separate view shows Jupiter occulting the Sun from Europa',()=>{
  const f=observe('transit')
  const separation=()=>dot(norm(sub(f.world[11].pos,f.pos)),f.right)
  assert.ok(separation()<-.4)
  tick(f,6)
  assert.ok(Math.abs(separation())<.02)
  assert.ok(len(sub(f.world[11].pos,f.pos))<f.alt)
  tick(f,5)
  assert.ok(separation()>.4)
  const ice=observe('shadow')
  assert.equal(sunlightAt(ice).light,1)
  tick(ice,10)
  const eclipse=sunlightAt(ice)
  assert.equal(eclipse.light,0)
  assert.equal(eclipse.blocker,ice.world[5])
  assert.ok(solarReading(ice).altitude>0)
})

test('The Saturn observer stays on the same side of the rings while illumination switches hemispheres',()=>{
  const f=observe('season'),pos=ringPosition(f.pos,f.world)
  const light=()=>dot(saturnAxes[1],norm(sub(f.world[0].pos,f.body.pos)))
  assert.ok(light()>.1)
  tick(f,35)
  assert.ok(light()<-.1)
  same(ringPosition(f.pos,f.world),pos,1e-6)
  close(len(cross(f.forward,f.right)),1)
})

test('Looking around a frozen or rotating sea keeps the horizon horizontal',()=>{
  for(const rate of [0,1,600]){
    const f=observe('sunrise')
    f.step(16)
    f.setRate(rate)
    for(let i=0;i<20;i++){
      f.look(.62,.58)
      f.step(1/60,{yaw:.37})
      f.look(-.56,-.58)
      f.step(1/60)
      close(dot(f.right,f.normal),0)
    }
    for(const pitch of [5,-6]){
      f.look(.7,pitch)
      assert.ok(dot(f.up,f.normal)>.02)
      close(dot(f.right,f.normal),0)
    }
  }
})

test('Manual roll survives mouse look and can interrupt a smooth horizon reset',()=>{
  for(const hz of [30,60,120]){
    const f=observe('sunrise')
    f.setRate(0)
    f.rotate(0,0,1.3)
    f.look(.61,.2)
    const bank=()=>Math.atan2(-dot(f.right,f.normal),dot(f.up,f.normal))
    close(bank(),1.3)
    const aim=f.forward
    f.levelView()
    f.step(1/hz)
    assert.ok(bank()>1&&bank()<1.3)
    f.step(1/hz,{roll:.1})
    const interrupted=bank()
    tick(f,1,hz)
    close(bank(),interrupted)
    f.levelView()
    tick(f,1.2,hz)
    close(bank(),0)
    same(f.forward,aim)
    assert.equal(f.clock.rate,0)
  }
})
