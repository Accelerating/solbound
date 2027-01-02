import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,gravityAt,approachRadius,add,sub,len,dot,scale,norm} from '../src/flight.js'

const earth=bodies[3],moon=bodies[9]
function run(f,seconds,input,hz=60){
  for(let i=0;i<seconds*hz;i++)f.step(1/hz,input)
}

test('All local fields point toward the center and obey inverse square falloff',()=>{
  const n=norm([2,-3,4])
  for(const body of bodies){
    const at=r=>gravityAt(add(body.pos,scale(n,r)))
    const surface=at(body.r)
    assert.ok(dot(norm(surface),n)<-.99999999,body.en)
    assert.ok(Math.abs(len(surface)-4*len(at(body.r*2)))<1e-10,body.en)
    for(const k of [1.04,1.44]){
      const r=k*approachRadius(body)
      assert.ok(len(sub(at(r+.001),at(r-.001)))<1e-7,body.en)
    }
  }
})

test('Solar arrival accelerates into a fatal fall even when braking or turning',()=>{
  for(const [hz,assisted,brake] of [[30,true,false],[60,true,true],[120,false,true]]){
    const f=Flight.trial(bodies[0],assisted)
    assert.equal(f.phase,'free')
    const start=f.alt
    run(f,5,{brake,yaw:1/hz},hz)
    const drop=start-f.alt,sink=-f.verticalSpeed
    assert.ok(drop>1200&&drop<1400)
    assert.ok(sink>500&&sink<550)
    run(f,5,{brake},hz)
    assert.ok(start-f.alt>4*drop)
    assert.ok(-f.verticalSpeed>2*sink)
    assert.ok(dot(norm(f.drift),f.normal)<-.99999)
    run(f,7,{brake},hz)
    assert.equal(f.phase,'free')
    assert.ok(f.speed>f.speedLimit(),'drive governor must not arrest free fall')
    run(f,1,{brake},hz)
    assert.equal(f.phase,'fall')
    run(f,10,{},hz)
    assert.equal(f.phase,'dead')
  }
})

test('The actual nearby giant pulls the ship even with another destination selected',()=>{
  for(const b of bodies.filter(b=>b.fatal&&b.id!==0)){
    const f=Flight.trial(b,true)
    f.target=earth
    const start=f.alt
    run(f,5,{brake:true})
    assert.ok(start-f.alt>30,b.en)
    assert.ok(f.verticalSpeed<0&&f.phase==='free',b.en)
    run(f,44,{brake:true})
    assert.ok(f.locked,b.en)
  }
})

test('An interplanetary burn aimed at the Sun cannot stop inside the last 25000 km',()=>{
  const f=new Flight(),sun=bodies[0]
  f.orient(norm(sub(sun.pos,f.pos)),f.up)
  for(let i=0;i<1200&&(!f.strongGravity||f.alt>25000)&&!f.locked;i++)f.step(1/60,{thrust:1})
  assert.equal(f.body,sun)
  assert.equal(f.phase,'free')
  assert.ok(f.speed>1e6&&f.brakeWarning.urgent)
  run(f,1,{brake:true,lift:1})
  assert.equal(f.phase,'fall')
})

test('Braking a manual approach to the Sun stops the drive but not the fall',()=>{
  const f=Flight.diveTrial(bodies[0])
  assert.equal(f.body,bodies[0])
  assert.ok(f.strongGravity&&f.forwardSpeed>1000)
  run(f,1,{brake:true})
  assert.ok(f.forwardSpeed>0)
  run(f,3,{brake:true})
  assert.equal(f.forwardSpeed,0)
  const height=f.alt,rate=f.verticalSpeed
  assert.ok(rate<0)
  run(f,1,{brake:true})
  assert.ok(f.alt<height&&f.verticalSpeed<rate)
  run(f,2,{brake:true,lift:1})
  assert.ok(f.verticalSpeed>0)
  assert.equal(f.phase,'free')
})

test('A powered escape takes time, works alongside Space and preserves gravity on release',()=>{
  const f=Flight.trial(bodies[0],true)
  run(f,5)
  const before=f.verticalSpeed
  run(f,.5,{brake:true,lift:1})
  assert.ok(f.verticalSpeed>before&&f.verticalSpeed<0)
  run(f,1.5,{brake:true,lift:1})
  assert.ok(f.verticalSpeed>0)
  const up=f.verticalSpeed,h=f.alt
  run(f,.5)
  assert.ok(f.alt>h&&f.verticalSpeed<up)
  run(f,4,{lift:1})
  assert.ok(f.verticalSpeed>0&&f.verticalSpeed<=8000.001)
  assert.equal(f.phase,'free')
})

test('Strong gravity ramps in during manual approach and clears again in deep space',()=>{
  const f=new Flight(),sun=bodies[0]
  const at=r=>{
    f.pos=add(sun.pos,[0,0,r*sun.r])
    f.refresh()
    return f.gravityScale
  }
  const outside=at(2.26),edge=at(2.24999),mid=at(1.7),inner=at(1.1)
  assert.equal(outside,1)
  assert.ok(edge>1&&edge<1.00001)
  assert.ok(edge<mid&&mid<inner)
  run(f,1,{brake:true})
  assert.ok(f.verticalSpeed<0)
  const incoming=f.speed
  at(2.26)
  run(f,1,{brake:true})
  assert.ok(f.speed>0&&f.speed<incoming)
  run(f,2,{brake:true})
  assert.equal(f.speed,0)
})

test('Assisted flight lets Earth gravity accumulate in space until braking',()=>{
  const f=new Flight()
  const g=len(f.gravity)
  run(f,10)
  assert.ok(-f.verticalSpeed>=g*9.99)
  run(f,1,{brake:true})
  assert.equal(f.speed,0)
})

test('Manual drops reproduce different Earth and Moon accelerations independent of tick rate',()=>{
  for(const hz of [30,60,120]){
    for(const [body,g] of [[earth,9.82],[moon,1.625]]){
      const f=Flight.trial(body,false)
      run(f,4,{brake:true},hz)
      assert.ok(Math.abs(-1000*f.verticalSpeed-4*g)<.01)
      assert.ok(Math.abs((.18-f.alt)*1000-8*g)<.02)
      assert.equal(f.horizontalSpeed,0)
    }
  }
})

test('A tangential cruise bends into an arc even without steering',()=>{
  const f=new Flight(false)
  const r=earth.r+500
  f.pos=add(earth.pos,[r,0,0])
  f.refresh()
  f.forwardSpeed=Math.sqrt(earth.mu/r)
  const start=f.pos
  run(f,120)
  assert.ok(len(sub(f.pos,start))>900)
  assert.ok(Math.abs(f.alt-500)<.025)
  assert.ok(f.drift[0]<-.9)
})

test('Turning the ship does not rotate gravity or existing fall velocity',()=>{
  const a=new Flight(false),b=new Flight(false)
  run(a,5)
  run(b,5,{pitch:.01,yaw:-.017,roll:.02})
  assert.ok(dot(a.forward,b.forward)<.9)
  assert.ok(len(sub(a.pos,b.pos))<1e-9)
  assert.ok(dot(a.drift,a.normal)<0)
})

test('Switching modes preserves motion, assisted brake holds and releasing it resumes sinking',()=>{
  for(const f of [new Flight(false),Flight.trial(earth,false)]){
    run(f,2)
    const before=f.pos,drift=f.drift
    f.setAssist(true)
    assert.deepEqual(f.pos,before)
    assert.deepEqual(f.drift,drift)
    run(f,1,{brake:true})
    const hover=f.pos
    run(f,2,{brake:true})
    assert.equal(f.speed,0)
    assert.ok(len(sub(f.pos,hover))<1e-7)
    run(f,1)
    assert.ok(f.verticalSpeed<0)
  }
})

test('Manual lift arrests descent, coasts upward, then falls without further input',()=>{
  const f=Flight.trial(earth,false)
  run(f,.5)
  assert.ok(f.verticalSpeed<0)
  run(f,.5,{lift:1,brake:true})
  assert.ok(f.verticalSpeed>0)
  const height=f.alt
  run(f,.1)
  assert.ok(f.alt>height)
  run(f,1)
  assert.ok(f.verticalSpeed<0)
  run(f,7)
  assert.equal(f.phase,'landed')
  assert.equal(len(f.drift),0)
  f.takeOff()
  run(f,1)
  assert.ok(f.verticalSpeed>0&&f.alt>.005&&f.alt<.007)
})

test('A manual climb keeps its momentum leaving low flight and guidance clears drift',()=>{
  const f=Flight.trial(earth,false)
  for(let i=0;i<600&&f.phase==='hover';i++)f.step(1/60,{lift:1})
  assert.equal(f.phase,'free')
  assert.ok(f.speed>0&&f.verticalSpeed>0)
  const h=f.alt
  run(f,.5)
  assert.ok(f.alt>h)
  f.landBelow()
  assert.equal(len(f.drift),0)
  run(f,12)
  assert.equal(f.phase,'landed')
  assert.equal(f.assisted,false)
})

test('Assisted lift builds gradually and coasts before reversing or braking',()=>{
  for(const hz of [30,60,120]){
    const f=Flight.trial(earth,true)
    run(f,.5,{lift:1},hz)
    assert.ok(f.alt>.182&&f.alt<.183)
    const v=f.verticalSpeed,h=f.alt
    run(f,.2,{},hz)
    assert.ok(f.alt>h&&f.verticalSpeed>0&&f.verticalSpeed<v)
    run(f,.1,{lift:-1},hz)
    assert.ok(f.verticalSpeed>0)
    run(f,.5,{lift:-1},hz)
    assert.ok(f.verticalSpeed<0)
    run(f,1,{brake:true},hz)
    assert.equal(f.verticalSpeed,0)
  }
})

test('Holding W redirects a low pass gradually in both flight modes',()=>{
  for(const assist of [true,false]){
    const f=Flight.trial(earth,assist)
    run(f,1,{thrust:1})
    const start=f.pos,oldRight=f.right
    f.rotate(Math.PI/2,0)
    const oldForward=scale(f.right,-1)
    run(f,.2,{thrust:1})
    const arc=sub(f.pos,start)
    assert.ok(dot(arc,oldForward)>dot(arc,oldRight))
    assert.ok(dot(arc,oldRight)>0)
    run(f,1.5,{thrust:1})
    assert.ok(dot(norm(f.driveForward),oldRight)>.999)
    assert.ok(f.horizontalSpeed>.97*f.forwardSpeed)
    f.guide()
    assert.equal(f.driveForward,null)
    assert.equal(f.driveRight,null)
  }
})

test('Liftoff starts under power even for sub-centimetre first steps',()=>{
  for(const assist of [true,false]){
    for(const hz of [30,60,120]){
      const f=Flight.trial(earth,assist)
      f.landBelow()
      run(f,5)
      f.takeOff()
      f.step(.0001)
      assert.equal(f.phase,'hover')
      assert.ok(f.verticalSpeed>0&&f.verticalSpeed<.00001)
      run(f,1,{},hz)
      assert.ok(Math.abs(f.alt-(assist?.0105:.0056))<.00005)
    }
  }
})

function dive(body,hz,delay,assisted=true){
  const f=Flight.diveTrial(body,assisted).startClock()
  if(f.nearGround)f.bindTerrain(f.body,()=>0)
  run(f,delay,{},hz)
  return f
}

test('Braking distance and the Earth dive recovery window agree at 30, 60 and 120 Hz',()=>{
  for(const hz of [30,60,120]){
    const early=dive(earth,hz,4)
    const height=early.alt,warning=early.brakeWarning
    assert.equal(warning.urgent,false)
    early.rotate(Math.PI,.2)
    assert.deepEqual(early.brakeWarning,warning)
    run(early,1,{brake:true},hz)
    assert.ok(early.alt<height&&early.forwardSpeed>10)
    run(early,2,{brake:true},hz)
    assert.equal(early.speed,0)
    assert.ok(Math.abs(height-early.alt-warning.distance)<.25)
    assert.ok(Math.abs(early.alt-38.47)<.02)
    assert.equal(early.brakeWarning,null)

    const late=dive(earth,hz,5.7)
    assert.ok(late.brakeWarning.urgent)
    run(late,2,{brake:true},hz)
    assert.equal(late.forwardSpeed,0)
    assert.ok(late.alt>1&&late.verticalSpeed<-.5,'still falling after engine stop')
    run(late,3,{brake:true},hz)
    assert.equal(late.phase,'impact')

    const save=dive(earth,hz,5.7)
    run(save,3,{brake:true,lift:1},hz)
    assert.ok(save.phase==='free'&&save.alt>3&&save.verticalSpeed>0)
  }
})

test('Jupiter pulls through braking in either mode and a delayed escape runs out of altitude',()=>{
  const controls={lift:1,brake:true}
  for(const assisted of [true,false])for(const hz of [30,60,120]){
    const early=dive(bodies[5],hz,4,assisted)
    run(early,3,controls,hz)
    assert.ok(early.phase==='free'&&early.verticalSpeed>0&&early.alt>200)
    const late=dive(bodies[5],hz,5,assisted)
    run(late,2,controls,hz)
    assert.equal(late.phase,'fall')
    const brakeOnly=dive(bodies[5],hz,4,assisted)
    run(brakeOnly,3,{brake:true},hz)
    assert.equal(brakeOnly.forwardSpeed,0)
    assert.ok(brakeOnly.verticalSpeed<-30)
    run(brakeOnly,6,{brake:true},hz)
    assert.equal(brakeOnly.phase,'fall')
  }
})

test('Approach gravity ramps smoothly between low flight and the unmodified orbital field',()=>{
  for(const body of bodies.filter(b=>!b.fatal)){
    const f=Flight.diveTrial(body)
    assert.equal(f.body,body)
    const n=f.normal
    const field=h=>{
      f.pos=add(body.pos,scale(n,body.r+h))
      f.refresh()
      return f.gravityScale
    }
    assert.equal(field(1.99),1)
    assert.ok(field(2.01)<1.001)
    assert.ok(field(18)>15)
    assert.equal(field(401),1)
    assert.equal(f.strongGravity,false)
  }
})

test('Free flight lift follows pitch and roll during a burn without redirecting cruise',()=>{
  for(const hz of [30,60,120]){
    for(const local of [true,false]){
      const f=new Flight(false)
      if(!local){
        f.pos=[0,0,8e7]
        f.refresh()
      }
      assert.equal(f.local,local)
      f.setCruise(scale(f.forward,2))
      const course=f.driveForward
      for(const roll of [0,Math.PI/2,-.4]){
        const falling=add(f.drift,scale(f.gravity,f.gravityScale/hz))
        f.step(1/hz,{lift:1,roll,pitch:.32})
        const impulse=sub(f.drift,falling)
        assert.ok(dot(norm(impulse),f.up)>.999999)
        assert.deepEqual(f.driveForward,course)
      }
    }
  }
})

test('Taking over a descent uses the pilot view even just above the ground',()=>{
  const f=Flight.trial(earth,true)
  f.landBelow()
  run(f,.3)
  assert.equal(f.phase,'descent')
  f.rotate(0,0,Math.PI/2)
  const up=f.up
  assert.ok(Math.abs(dot(up,f.normal))<.05)
  const falling=add(f.drift,scale(f.gravity,f.gravityScale/60))
  f.step(1/60,{lift:1})
  assert.equal(f.phase,'free')
  assert.ok(dot(norm(sub(f.drift,falling)),up)>.999)
})

test('After touchdown lift stays vertical until low flight ends',()=>{
  for(const assisted of [true,false]){
    const f=Flight.trial(earth,assisted)
    f.landBelow()
    run(f,5)
    assert.equal(f.phase,'landed')
    f.rotate(0,0,Math.PI/2)
    const site=f.normal
    assert.ok(Math.abs(dot(site,f.up))<.05)
    for(let i=0;i<600&&f.phase!=='free';i++){
      f.step(1/60,{lift:1})
      assert.ok(dot(site,f.normal)>.99999999)
      assert.ok(f.verticalSpeed>0)
    }
    assert.equal(f.phase,'free')
    assert.ok(f.alt>=2)
    f.step(1/60,{lift:1})
    assert.ok(dot(f.drift,f.up)>.001)
  }
})

test('Local brake plus lift and descent retain the vertical axis while banked',()=>{
  for(const lift of [1,-1]){
    const f=new Flight(false)
    f.rotate(0,.4,Math.PI/2)
    const axis=f.normal
    const falling=scale(f.gravity,f.gravityScale/60)
    f.step(1/60,{lift,brake:lift>0})
    assert.ok(lift*dot(norm(sub(f.drift,falling)),axis)>.999999)
  }
})
