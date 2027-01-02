import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,solarAngle,bodies,dot,len,sub,orbitRadius,height,add,scale,norm} from '../src/flight.js'

function advance(f, predicate,limit,controls){
  let i=0
  while(!predicate()&&i++<limit*60)f.step(1/60,controls)
  assert.ok(predicate(),f.target.name+' timed out in '+f.phase)
  for(const v of [f.forward,f.right,f.up])assert.ok(Math.abs(len(v)-1)<1e-6)
  assert.ok(Math.abs(dot(f.forward,f.up))<1e-6)
}
for(const b of bodies){
  test('Destination '+b.en,()=>{
    const f=new Flight()
    if(b.id!==3){
      f.guide(b)
      advance(f,()=>!f.guided,40)
      assert.equal(f.body,b)
      assert.ok(Math.abs(len(sub(f.pos,b.pos))-orbitRadius(b))<.001)
    }
    f.guide()
    if(b.fatal){
      advance(f,()=>f.phase==='fall',20)
      const half=b.id===5?10:7
      advance(f,()=>f.damage>.45,half)
      assert.ok(height(f.pos,b)<0)
      advance(f,()=>f.phase==='dead',half)
    }else{
      advance(f,()=>f.phase==='landed',20)
      assert.ok(f.alt<.001)
      f.guide()
      advance(f,()=>f.phase==='free',14)
      assert.ok(Math.abs(f.alt+b.r-orbitRadius(b))<.001)
    }
  })
}
test('All pairs of destinations have clear routes',()=>{
  for(const src of bodies){
    const start=new Flight()
    if(src.id!==3){
      start.guide(src)
      advance(start,()=>!start.guided,40)
    }
    for(const dest of bodies){
      if(src===dest)continue
      const f=new Flight()
      f.pos=start.pos;f.refresh();f.guide(dest)
      for(let i=0;i<900&&f.guided;i++){
        f.step(.05)
        assert.ok(f.alt>.01,src.en+' to '+dest.en+' hit '+f.body.name)
      }
      assert.equal(f.body,dest)
      assert.equal(f.phase,'free')
    }
  }
})
test('Pilot can accelerate, brake and cancel guidance',()=>{
  const f=new Flight()
  for(let i=0;i<90;i++)f.step(1/60,{thrust:1})
  assert.ok(f.speed>100)
  advance(f,()=>!f.speed,5,{brake:true})
  f.guide()
  f.step(.01,{brake:true})
  assert.equal(f.phase,'free')
})
test('W sets an absolute cruise speed, Space trims it or stops the ship',()=>{
  const f=new Flight()
  f.rotate(Math.PI,0)
  const initialLimit=f.speedLimit()
  for(let i=0;i<10;i++)f.step(1/60,{thrust:1})
  const slow=f.forwardSpeed
  assert.ok(slow>0&&slow<initialLimit/2)
  for(let i=0;i<60;i++)f.step(1/60)
  assert.ok(f.speedLimit()>initialLimit)
  assert.equal(f.forwardSpeed,slow)
  assert.ok(f.speed<slow,'gravity slows outward motion')
  for(let i=0;i<10;i++)f.step(1/60,{thrust:1})
  const fast=f.forwardSpeed
  assert.ok(fast>slow)
  for(let i=0;i<6;i++)f.step(1/60,{brake:true,thrust:1})
  const trimmed=f.forwardSpeed
  assert.ok(trimmed>slow&&trimmed<fast)
  const oldDirection=f.forward
  f.rotate(.7,.3)
  const start=f.pos
  let drift=[0,0,0]
  for(let i=0;i<60;i++){
    f.step(1/60)
    drift=add(drift,scale(f.drift,1/60))
  }
  assert.equal(f.forwardSpeed,trimmed)
  const travel=norm(sub(sub(f.pos,start),drift))
  assert.ok(dot(travel,oldDirection)>.999999)
  assert.ok(dot(travel,f.forward)<.8)
  assert.ok(dot(norm(f.driveForward),oldDirection)>.999999)
  advance(f,()=>!f.speed,1,{brake:true})
  f.step(1/60,{brake:true})
  assert.equal(f.speed,0)
})
test('W builds thrust progressively and a shrinking drive limit cannot prevent impact',()=>{
  const f=new Flight()
  const speeds=[0]
  for(let i=1;i<=180;i++){
    f.step(1/60,{thrust:1})
    if(i%30===0)speeds.push(f.forwardSpeed)
  }
  assert.ok(speeds[1]>1&&speeds[1]<30)
  for(let i=2;i<speeds.length;i++){
    assert.ok(speeds[i]-speeds[i-1]>speeds[i-1]-speeds[i-2])
  }
  assert.ok(speeds.at(-1)>2000)
  advance(f,()=>f.speed>f.speedLimit()*1.2,2,{thrust:1})
  assert.equal(f.phase,'free')
  const incoming=f.speed
  f.step(1/60,{brake:true})
  assert.ok(f.speed<incoming&&f.speed>incoming*.98)
  advance(f,()=>f.locked,3,{brake:true})
  assert.equal(f.phase,'impact')
})
test('Deep space thrust shares a diagonal cap and boost speed bleeds off gradually',()=>{
  const f=new Flight()
  f.rotate(Math.PI,0)
  advance(f,()=>f.forwardSpeed===1.6e6,10,{thrust:1})
  for(let i=0;i<60;i++){
    f.step(1/60,{thrust:1,strafe:-1})
    assert.ok(f.speed<=1.6e6)
  }
  for(let i=0;i<60;i++)f.step(1/60,{thrust:1,boost:true})
  assert.ok(Math.abs(Math.hypot(f.forwardSpeed,f.sideSpeed)-3e6)<.01)
  assert.ok(Math.abs(f.speed-3e6)<.01)
  f.step(1/60)
  assert.ok(f.speed>2.95e6&&f.speed<3e6)
  const boosted=f.speed
  for(let i=0;i<60;i++)f.step(1/60)
  assert.ok(f.speed>1.6e6&&f.speed<boosted)
  advance(f,()=>!f.speed,5,{brake:true})
  f.guide(bodies[4])
  f.cancel()
  f.step(1/60)
  assert.equal(f.forwardSpeed,0)
  assert.ok(f.speed<.0001)
})
const directions=[{thrust:1},{thrust:-1},{strafe:1},{strafe:-1}]
test('All four directions ramp up to full speed in space at different frame rates',()=>{
  for(const input of directions)for(const hz of [30,60,120]){
    const f=new Flight()
    f.pos=[0,0,8e7]
    f.refresh()
    const cap=f.speedLimit()
    const speeds=[0]
    for(let i=1;i<=4*hz;i++){
      f.step(1/hz,input)
      if(i%hz===0)speeds.push(Math.hypot(f.forwardSpeed,f.sideSpeed))
    }
    assert.ok(speeds[1]<.02*cap)
    for(let i=2;i<=4;i++){
      assert.ok(speeds[i]-speeds[i-1]>speeds[i-1]-speeds[i-2])
    }
    assert.ok(speeds[4]>.999*cap&&speeds[4]<=cap)
  }
})
test('Each low flight direction matches W, with a shared diagonal speed limit',()=>{
  const inputs=[...directions,{thrust:1,strafe:-1},{thrust:-1,strafe:1}]
  const ships=inputs.map(()=>Flight.trial(bodies[3],true))
  for(let i=0;i<180;i++){
    for(const [index,f] of ships.entries()){
      f.step(1/60,inputs[index])
      assert.ok(Math.abs(f.horizontalSpeed-ships[0].horizontalSpeed)<1e-7)
      assert.ok(f.horizontalSpeed<=f.speedLimit()+1e-10)
    }
  }
  assert.ok(ships[0].horizontalSpeed>.18)
})
test('A new axis starts gently during a sustained burn and after braking or reversing',()=>{
  const f=new Flight()
  for(let i=0;i<120;i++)f.step(1/60,{thrust:1})
  const before=f.forwardSpeed
  f.step(1/60,{thrust:1,strafe:1})
  assert.ok(f.forwardSpeed>before+1)
  assert.ok(f.sideSpeed>0&&f.sideSpeed<.05)
  const cruise=f.forwardSpeed
  for(let i=0;i<60;i++)f.step(1/60,{strafe:1})
  assert.equal(f.forwardSpeed,cruise)
  assert.ok(f.sideSpeed>50)
  advance(f,()=>f.sideSpeed===0,1,{strafe:-1})
  f.step(1/60,{strafe:-1})
  assert.ok(f.sideSpeed<0&&f.sideSpeed>-.05)
  for(let i=0;i<60;i++)f.step(1/60,{strafe:-1})
  f.step(1/60,{brake:true,strafe:-1})
  const trimmed=f.sideSpeed
  f.step(1/60,{strafe:-1})
  assert.ok(f.sideSpeed<trimmed&&f.sideSpeed>trimmed-.05)
})
test('Releasing W or braking resets the ramp without losing the cruise setting',()=>{
  for(const input of [{},{brake:true,thrust:1}]){
    const f=new Flight()
    for(let i=0;i<120;i++)f.step(1/60,{thrust:1})
    const speed=f.forwardSpeed
    f.step(1/60,input)
    const trimmed=f.forwardSpeed
    if(input.brake)assert.ok(trimmed<speed&&trimmed>0)
    else assert.equal(trimmed,speed)
    for(let i=0;i<3;i++)f.step(1/60,{thrust:1})
    assert.ok(f.forwardSpeed>trimmed&&f.forwardSpeed-trimmed<.2)
  }
})
test('Low flight has precise taps, higher limits and no surge crossing 2 km',()=>{
  for(const input of directions)for(const assisted of [true,false]){
    const f=Flight.trial(bodies[3],assisted)
    assert.ok(f.speedLimit()>.2&&f.speedLimit()<.21)
    const speed=()=>Math.hypot(f.forwardSpeed,f.sideSpeed)
    for(let i=0;i<3;i++)f.step(1/60,input)
    assert.ok(speed()>.001&&speed()<.002)
    advance(f,()=>f.phase==='free',10,{...input,lift:1})
    assert.ok(Math.abs(speed()-.3)<1e-8)
    for(let i=0;i<15;i++)f.step(1/60,input)
    assert.ok(speed()>.3&&speed()<.32)
  }
})
test('Reverse and lateral thrusters stop on release without restoring forward cruise',()=>{
  const f=new Flight()
  for(let i=0;i<12;i++)f.step(1/60,{thrust:1})
  for(let i=0;i<25;i++)f.step(1/60,{thrust:-1,strafe:1})
  assert.ok(f.forwardSpeed>0,'counter-thrust must overcome forward momentum first')
  advance(f,()=>f.forwardSpeed<0,1,{thrust:-1,strafe:1})
  for(let i=0;i<10;i++)f.step(1/60,{thrust:-1,strafe:1})
  const pos=f.pos
  f.step(1/60)
  assert.ok(dot(sub(f.pos,pos),f.forward)<0)
  assert.ok(dot(sub(f.pos,pos),f.right)>0)
  advance(f,()=>f.forwardSpeed===0&&f.sideSpeed===0,4)
  assert.ok(Math.abs(f.speed-len(f.drift))<1e-9)
})
test('Overriding the speed governor can destroy the ship',()=>{
  const f=new Flight()
  advance(f,()=>f.locked,10,{thrust:1,boost:true})
  assert.equal(f.phase,'impact')
})

test('Giants occupy more sky than the Moon and the Sun sets before the dive',()=>{
  const angularRadius=b=>Math.asin(b.r/orbitRadius(b))
  const sun=bodies[0]
  for(const b of bodies.slice(5,9)){
    assert.ok(angularRadius(b)>angularRadius(bodies[9])+.3)
    const f=new Flight()
    f.guide(b,{sunset:true})
    advance(f,()=>!f.guided,40)
    const sunClearance=()=>{
      const v=sub(sun.pos,f.pos)
      return Math.acos(-dot(f.normal,v)/len(v))-Math.asin(b.r/(b.r+f.alt))
    }
    assert.ok(sunClearance()>0)
    f.guide(b,{sunset:true})
    advance(f,()=>f.elapsed>=8,10)
    assert.ok(sunClearance() < -solarAngle(len(sub(sun.pos,f.pos))))
    advance(f,()=>f.elapsed>=12,5)
    assert.ok(dot(f.normal,f.forward)<-.97)
    assert.ok(f.alt>0)
  }
})

test('Crosshair chooses a distinct point on either side of Earth',()=>{
  const earth=bodies[3],sun=bodies[0]
  const light=norm(sub(sun.pos,earth.pos))
  const day=norm(add(light,[0,0,1]))
  const night=norm(sub([0,0,1],light))
  for(const normal of [day,night]){
    const f=new Flight()
    const site=add(earth.pos,scale(normal,earth.r))
    assert.ok(dot(normal,sub(f.pos,site))>0,'test site must be visible')
    f.orient(norm(sub(site,f.pos)),f.up)
    assert.ok(f.aimed)
    f.guide()
    advance(f,()=>f.phase==='landed',20)
    assert.ok(len(sub(site,f.pos))<.001)
  }
})

test('A vertical landing retains position, even during a transfer to another body',()=>{
  const f=new Flight()
  f.guide(bodies[4])
  advance(f,()=>f.elapsed>1,2)
  assert.equal(f.phase,'route')
  const overhead=f.normal
  f.landBelow()
  advance(f,()=>f.phase==='landed',20)
  assert.equal(f.body,bodies[3])
  assert.ok(len(sub(overhead,f.normal))<1e-7)
})

test('Manual lift, hover, low flight and touchdown can be repeated',()=>{
  const f=new Flight()
  f.landBelow()
  advance(f,()=>f.phase==='landed',20)
  for(let i=0;i<2;i++){
    const origin=f.pos
    advance(f,()=>f.alt>.18,4,{lift:1})
    const startBrake=f.alt
    advance(f,()=>!f.speed,1,{brake:true})
    assert.ok(f.alt>startBrake,'upward momentum should persist while braking')
    const hover=f.pos
    for(let j=0;j<60;j++)f.step(1/60,{brake:true})
    assert.ok(len(sub(hover,f.pos))<1e-7)
    for(let j=0;j<120;j++)f.step(1/60,{thrust:1})
    advance(f,()=>f.speed===0,4,{brake:true})
    advance(f,()=>f.phase==='landed',5,{lift:-1})
    assert.ok(len(sub(f.pos,origin))>.02)
  }
})

test('Ordinary arrival does not redirect the ship to the terminator',()=>{
  for(const b of bodies.filter(b=>b.id!==3)){
    const f=new Flight()
    f.guide(b)
    advance(f,()=>f.phase==='orbit',30)
    const entry=f.normal
    advance(f,()=>!f.guided,15)
    assert.ok(dot(entry,f.normal)>.999999)
    f.orient(f.normal,f.up)
    assert.equal(f.aimed,false)
    f.guide()
    advance(f,()=>!f.guided,20)
    assert.ok(dot(entry,f.normal)>.999999)
  }
})

test('WASD movement is camera-relative and strafing preserves orientation',()=>{
  const straight=new Flight()
  straight.step(1/60,{thrust:1})
  for(const [thrust,strafe] of [[1,0],[-1,0],[0,1],[0,-1],[1,1],[1,-1],[-1,1],[-1,-1]]){
    const f=new Flight()
    f.rotate(.9,.14,-.3)
    const {pos,forward,right}=f
    f.step(1/60,{thrust,strafe})
    const expected=norm(add(scale(forward,thrust),scale(right,strafe)))
    assert.ok(dot(norm(sub(f.pos,pos)),expected)>.99999)
    assert.ok(dot(f.forward,forward)>.99999)
    assert.ok(dot(f.right,right)>.99999)
    const magnitude=Math.hypot(f.forwardSpeed,f.sideSpeed)
    assert.ok(Math.abs(magnitude-straight.forwardSpeed)<1e-6)
  }
})

test('Looking around cannot redirect cruise, reverse, strafe, or braking in space or low flight',()=>{
  for(const make of [()=>new Flight(),()=>Flight.trial(bodies[3],false)]){
    for(const input of [...directions,{thrust:1,strafe:-1}]){
      const a=make(),b=make()
      for(let i=0;i<60;i++){
        a.step(1/60,input)
        b.step(1/60,input)
      }
      b.rotate(Math.PI*.8,-.45)
      for(let i=0;i<60;i++){
        const brake=i>14
        a.step(1/60,{brake})
        b.step(1/60,{brake,yaw:.01,pitch:.002})
        assert.ok(len(sub(a.pos,b.pos))<1e-9)
      }
      assert.ok(dot(a.forward,b.forward)<-.5)
    }
  }
})

test('Releasing W mid-turn holds the reached heading, pressing W steers again',()=>{
  const f=new Flight()
  for(let i=0;i<60;i++)f.step(1/60,{thrust:1})
  const initial=f.forward
  f.rotate(Math.PI/2,0)
  for(let i=0;i<6;i++)f.step(1/60,{thrust:1})
  const course=norm(f.driveForward)
  assert.ok(dot(course,initial)>.7&&dot(course,f.forward)>.2)
  const speed=f.forwardSpeed
  for(let i=0;i<90;i++)f.step(1/60)
  assert.ok(dot(norm(f.driveForward),course)>.999999)
  assert.ok(len(f.driveForward)>.999)
  assert.equal(f.forwardSpeed,speed)
  f.step(1/60,{thrust:1})
  assert.ok(dot(norm(f.driveForward),course)>.99)
  for(let i=0;i<60;i++)f.step(1/60,{thrust:1})
  assert.ok(dot(norm(f.driveForward),f.forward)>.999)
})

test('A buffered tap uses the view from key release, not the next frame',()=>{
  const f=new Flight()
  const tapView=f.view
  f.rotate(Math.PI/2,0)
  f.step(1/60,{strafe:1,tapView})
  assert.ok(dot(f.driveRight,tapView.right)>.999999)
  assert.ok(Math.abs(dot(f.driveRight,f.right))<1e-9)
})

test('Looking around leaves automatic navigation and the selected landing site intact',()=>{
  const a=new Flight(),b=new Flight()
  const checkLeg=()=>{
    b.rotate(1.2,.2)
    const look=b.forward
    for(let i=0;i<2400&&a.guided;i++){
      a.step(1/60)
      b.step(1/60)
      assert.equal(b.phase,a.phase)
      assert.ok(len(sub(a.pos,b.pos))<1e-8)
      if(b.guided)assert.ok(dot(b.forward,look)>.999999)
    }
    assert.ok(!b.guided)
  }
  for(const ship of [a,b])ship.guide(bodies[4])
  checkLeg()
  for(const ship of [a,b]){
    ship.orient(a.forward,a.up)
    ship.guide()
  }
  checkLeg()
  assert.equal(b.phase,'landed')
  b.guide()
  advance(b,()=>b.alt>1,5)
  b.rotate(1,.5)
  b.step(1/60)
  assert.equal(b.phase,'launch')
  const path=norm(b.guideVelocity),incoming=b.speed
  b.step(1/60,{thrust:1})
  assert.equal(b.phase,'free')
  assert.ok(dot(b.driveForward,path)>.99)
  assert.ok(dot(b.driveForward,b.forward)<.99)
  assert.ok(Math.abs(b.speed-incoming)<incoming*.03)
})

test('Brakes override held WASD and slow faster than coasting without an instant stop',()=>{
  const f=new Flight(),coast=new Flight()
  for(const ship of [f,coast]){
    for(let i=0;i<30;i++)ship.step(1/60,{strafe:1})
  }
  for(let i=0;i<20;i++){
    f.step(1/60,{strafe:1,thrust:1,brake:true})
    coast.step(1/60)
  }
  assert.ok(f.speed>0&&f.speed<coast.speed)
  for(let i=0;i<120&&f.speed;i++){
    f.step(1/60,{strafe:1,thrust:1,brake:true})
    coast.step(1/60)
  }
  assert.ok(coast.speed>0&&f.speed===0)
  assert.equal(f.power,0)
  assert.equal(f.verticalSpeed,0)
  advance(coast,()=>coast.sideSpeed===0,8)
  assert.ok(Math.abs(coast.speed-len(coast.drift))<1e-9)
})

test('Assisted takeoff reaches 25 m, cushions low passes and allows landing elsewhere',()=>{
  for(const b of bodies.filter(b=>!b.fatal)){
    const f=new Flight()
    f.guide(b)
    advance(f,()=>!f.guided,40)
    if(f.phase==='free')f.guide()
    advance(f,()=>f.phase==='landed',20)
    const start=f.pos
    f.takeOff()
    advance(f,()=>!f.rising,3)
    assert.equal(f.phase,'hover')
    assert.ok(Math.abs(f.alt-.025)<1e-6)
    f.rotate(.4,-1.2)
    for(let i=0;i<600;i++){
      f.step(1/60,{thrust:1,strafe:-1,boost:true})
      assert.ok(f.alt>=.005-1e-6&&f.alt<.025)
      assert.ok(f.horizontalSpeed<.104)
    }
    assert.ok(f.horizontalSpeed>=.1)
    assert.ok(len(sub(f.pos,start))>.8)
    for(let i=0;i<10;i++)f.step(1/60,{brake:true})
    const trimmed=f.forwardSpeed
    assert.ok(trimmed>0&&f.horizontalSpeed<.1)
    for(let i=0;i<60;i++)f.step(1/60,{yaw:.01})
    assert.equal(f.forwardSpeed,trimmed)
    assert.ok(Math.abs(f.horizontalSpeed-trimmed)<trimmed*.001)
    const low=f.alt
    assert.ok(low>=.005-1e-6&&low<.025)
    for(let i=0;i<30;i++)f.step(1/60,{lift:1})
    assert.ok(f.alt>low)
    assert.equal(f.forwardSpeed,trimmed)
    assert.ok(Math.abs(f.horizontalSpeed-trimmed)<trimmed*.001)
    for(let i=0;i<60;i++)f.step(1/60)
    assert.ok(Math.abs(f.horizontalSpeed-trimmed)<trimmed*.001)
    f.landBelow()
    advance(f,()=>f.phase==='landed',5)
    assert.ok(len(sub(f.pos,start))>.16)
    f.takeOff()
    advance(f,()=>f.phase==='free',10,{lift:1})
    assert.ok(f.alt>=2)
  }
})

test('An overspeed coast loses less speed than a burn, and changing view cannot cancel momentum',()=>{
  const ship=()=>{
    const f=new Flight()
    f.pos=[0,0,8e7]
    f.refresh()
    f.setCruise(scale(f.forward,3e6))
    return f
  }
  const brake=ship(),coast=ship(),turn=ship()
  const heading=turn.forward
  turn.rotate(Math.PI,0)
  for(let i=0;i<30;i++){
    brake.step(1/60,{brake:true})
    coast.step(1/60)
    turn.step(1/60,{thrust:1})
    assert.ok(brake.speed<coast.speed)
    assert.ok(Math.abs(turn.speed-coast.speed)<.001)
    assert.ok(Math.abs(dot(turn.driveForward,turn.driveRight))<1e-7)
  }
  assert.ok(dot(heading,turn.driveForward)>.7&&dot(heading,turn.driveForward)<.95)
  const reached=turn.driveForward
  turn.step(1/60)
  assert.ok(dot(turn.driveForward,reached)>.999999)
})

test('A fast pass clear of the limb does not raise a ground collision warning',()=>{
  const f=new Flight()
  f.pos=[0,0,bodies[3].r+100]
  f.refresh()
  f.bindTerrain(f.body,()=>0)
  f.setCruise([1000,0,-100])
  assert.ok(f.verticalSpeed<0&&f.speed>f.speedLimit())
  assert.equal(f.brakeWarning,null)
})

test('Leveling while coasting leaves both aim and momentum alone',()=>{
  const a=new Flight(),b=new Flight()
  for(const f of [a,b]){
    for(let i=0;i<45;i++)f.step(1/60,{thrust:1,strafe:1})
    f.rotate(.43,.24,1.26)
  }
  b.levelView()
  for(let i=0;i<90;i++){
    a.step(1/60)
    b.step(1/60)
    assert.ok(len(sub(a.pos,b.pos))<1e-9)
    assert.ok(dot(a.forward,b.forward)>.9999999)
  }
  assert.ok(dot(a.up,b.up)<.99)
})
