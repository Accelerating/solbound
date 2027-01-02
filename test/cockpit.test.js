import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies} from '../src/flight.js'
import {Cockpit,SpeedLines} from '../src/cockpit.js'
import {dot,len,scale,add,sub,norm} from '../src/vector.js'
import {impactFrame} from '../src/terrain.js'

const near=(a,b,tol=1e-9)=>assert.ok(Math.abs(a-b)<tol,`${a} differs from ${b}`)
const ground=(id,alt=0)=>{
  const b=bodies[id],f=Flight.trial(b,true,null,b)
  f.pos=add(b.pos,scale(f.normal,b.r+alt))
  f.refresh()
  if(!alt)f.setPhase('landed')
  return f
}

test('Free look moves the lamp sight but keeps the hull bearing on the ground',()=>{
  const f=ground(4,.009),c=new Cockpit()
  const first=c.update(f,0).frame
  f.rotate(1.2,-.21)
  const turned=c.update(f,.1)
  first.forEach((x,i)=>near(x,turned.frame[i]))
  assert.ok(dot(f.forward,turned.frame.slice(6))<.6)
  f.step(1/60,{thrust:1})
  const next=c.update(f,1/60).frame
  const right=next.slice(0,3),up=next.slice(3,6),front=next.slice(6)
  near(dot(front,f.driveForward),1)
  for(const axis of [right,up,front])near(len(axis),1)
  near(dot(front,up),0)
  near(dot(right,front),0)
})

test('Seat responds to throttle, braking and turning without changing flight or aim',()=>{
  const f=new Flight(),c=new Cockpit()
  near(len(c.update(f,0).seat),0)
  f.rotate(.3,.2)
  f.forwardSpeed=300
  const before=JSON.stringify(f)
  const moving=c.update(f,.12).seat
  assert.equal(JSON.stringify(f),before)
  assert.ok(moving[0]<0&&moving[1]<0&&moving[2]>0)
  assert.ok(moving.every(v=>Math.abs(v)<=.016))
  assert.deepEqual(c.update(f,0).seat,moving)
  f.forwardSpeed=0
  assert.ok(c.update(f,.12).seat[2]<0)
  assert.deepEqual(c.update(f,.1,true,true).seat,[0,0,0])
  near(len(c.update(new Flight(),.1).seat),0)
})

test('Engine light fades after contact and dust settles faster in vacuum',()=>{
  function settle(id,hz){
    const f=ground(id),c=new Cockpit()
    assert.deepEqual(c.update(f,0).engines,[0,0,0,0])
    f.takeOff()
    let jet,wash
    for(let i=0;i<hz/2;i++)[jet,wash]=c.update(f,1/hz).engines
    assert.ok(jet>.98&&wash>.94)
    f.setPhase('landed')
    for(let i=0;i<hz/2;i++)[jet,wash]=c.update(f,1/hz).engines
    assert.ok(jet<.002&&wash>jet)
    return wash
  }
  for(const hz of [30,60,120]){
    near(settle(1,hz),settle(9,30))
    near(settle(2,hz),settle(3,60))
    near(settle(4,hz),settle(3,60))
    assert.ok(settle(9,hz)<.4*settle(4,hz))
  }
})

test('Landing effects stop at altitude or on a new flight, lamp fades independently',()=>{
  const f=ground(4,.006),c=new Cockpit()
  f.setPhase('descent')
  const descent=c.update(f,0)
  assert.ok(descent.engines[0]>.7)
  assert.equal(descent.lamp,1)
  assert.equal(c.update(f,0,false).lamp,descent.lamp)
  assert.ok(c.update(f,.25,false).lamp<.02)
  assert.deepEqual(c.update(ground(4,.045),.1).engines,[0,0,0,0])
  for(const id of [0,5,6,7,8]){
    const b=bodies[id],g=new Flight()
    g.pos=add(b.pos,[0,0,b.r+.001])
    g.refresh()
    g.setPhase('fall')
    const r=c.update(g,.1)
    assert.equal(r.lamp,0)
    assert.deepEqual(r.engines,[0,0,0,0])
  }
})

test('Wrapped basin projection preserves the same global field at near and far offsets',()=>{
  for(const id of [1,4,9]){
    const f=ground(id),{tiles,basinOrigin}=impactFrame(f.normal,f.body)
    const [u,v]=tiles
    for(const [x,y] of [[0,0],[1e-7,-3e-8],[.71,-.24]]){
      const actual=[
        basinOrigin[0]+x+.09*Math.cos((v+y*.5)*3.04+4.89)*Math.sin(y*1.52),
        basinOrigin[1]+y+.09*Math.cos((u+x*.5)*2.73+25.95)*Math.sin(x*1.365)
      ]
      const expected=[u+x+.045*Math.sin((v+y)*3.04+4.89),v+y+.045*Math.sin((u+x)*2.73+25.95)]
      actual.forEach((a,i)=>near(Math.sin(a*Math.PI*2),Math.sin(expected[i]*Math.PI*2)))
    }
  }
})

// The third row of the camera-to-trail matrix is the flight direction in
// camera coordinates. The other rows fix each lane to the same world ray.
test('Speed lines track the same velocity through side, rear and rolled views',()=>{
  const f=Flight.cruiseTrial(),lines=new SpeedLines()
  const read=()=>lines.update(f,[f.right,f.up,f.forward])
  const start=read()
  near(start.warp,.8)
  near(start.streakFrame[8],1)
  f.rotate(Math.PI/2,0)
  const side=read().streakFrame
  near(side[2],-1)
  near(side[8],0)
  f.rotate(Math.PI/2,0)
  near(read().streakFrame[8],-1)
  f.rotate(-Math.PI,0,Math.PI/2)
  const rolled=read().streakFrame
  near(rolled[8],1)
  near(Math.abs(rolled[1]),1)
  near(rolled[0],0)
  f.setCruise([0,0,0])
  assert.equal(read().warp,0)
})

test('Speed lines include lateral thrust, reverse and drift even with a fixed camera',()=>{
  const f=Flight.cruiseTrial(),lines=new SpeedLines()
  f.forwardSpeed=-300000
  f.sideSpeed=400000
  f.drift=[0,120000,0]
  f.speed=Math.hypot(500000,120000)
  const {streakFrame:m}=lines.update(f,[f.right,f.up,f.forward])
  near(m[2],400000/f.speed)
  near(m[5],120000/f.speed)
  near(m[8],-300000/f.speed)
  f.setCruise([0,0,9000])
  assert.equal(lines.update(f,[f.right,f.up,f.forward]).warp,0)
})

test('Speed lines follow guided displacement through freelook and manual takeover',()=>{
  const f=new Flight(),lines=new SpeedLines()
  f.guide(bodies[8])
  for(let i=0;i<150;i++)f.step(1/60)
  const prev=f.pos.slice()
  f.step(1/60,{yaw:1.1,pitch:.25})
  const travel=norm(sub(f.pos,prev))
  const view=[f.right,f.up,f.forward]
  const before=lines.update(f,view)
  assert.ok(f.guided&&before.warp>0)
  view.forEach((axis,i)=>near(before.streakFrame[i*3+2],dot(axis,travel)))
  f.cancel()
  const after=lines.update(f,view)
  before.streakFrame.forEach((value,i)=>near(value,after.streakFrame[i]))
})
