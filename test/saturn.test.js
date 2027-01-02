import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,add,bodies,dot,height,len,norm,ringPosition,saturnAxes,saturnSite,scale,sub,surfaceDistance} from '../src/flight.js'
import {failure,hullOffset,separation} from '../src/failure.js'
import {iceRows,ringDensity} from '../src/rings.js'

const saturn=bodies[6]
const advance=(f,duration,hz=60)=>{
  for(let i=0;i<duration*hz;i++)f.step(1/hz)
}

test('Saturn ring frame, equatorial and polar cloud radii agree with reticle contact',()=>{
  for(const [lat,radius] of [[90,54364],[-90,54364],[0,60268]]){
    const n=saturnSite(lat,20)
    const pos=add(saturn.pos,scale(n,radius+150))
    assert.ok(Math.abs(height(pos,saturn)-150)<1e-6)
    assert.ok(Math.abs(surfaceDistance(pos,scale(n,-1),saturn)-150)<1e-6)
    assert.equal(surfaceDistance(pos,n,saturn),Infinity)
    const f=Flight.mapOrbit(saturn,false,n)
    assert.ok(dot(f.aimSite,n)>.999999)
    f.guide()
    advance(f,19)
    assert.equal(f.phase,'fall')
    assert.ok(dot(f.normal,n)>.999999)
    assert.ok(Math.abs(height(f.pos,saturn)+f.depth)<1e-5)
  }
  const p=add(saturn.pos,scale(saturnAxes[2],100000))
  const target=add(saturn.pos,scale(saturnSite(32,0),58400))
  const ray=norm(sub(target,p))
  const hit=add(p,scale(ray,surfaceDistance(p,ray,saturn)))
  assert.ok(Math.abs(height(hit,saturn))<1e-6)
  assert.ok(dot(norm(sub(hit,saturn.pos)),ray)<0)
})

test('The fly-through has one continuous slow crossing inside the B ring',()=>{
  const f=Flight.ringApproach(false)
  assert.equal(f.assisted,false)
  assert.equal(f.body,saturn)
  let previous=Infinity,crossings=0,inside=0
  for(let i=0;i<29*60;i++){
    const [x,y,z]=ringPosition(f.pos)
    const r=Math.hypot(x,z)
    if(y<=0&&previous>0)crossings++
    if(Math.abs(y)<.85){
      inside++
      assert.ok(r>92000&&r<117580)
      assert.equal(ringDensity(r),1)
      assert.ok(f.speed>.35&&f.speed<1)
    }
    previous=y
    const {forward,up}=f
    f.step(1/60)
    assert.ok(dot(f.forward,forward)>.9999&&dot(f.up,up)>.9999)
    assert.ok(f.alt>4000)
  }
  assert.equal(crossings,1)
  assert.ok(inside>7*60)
  assert.equal(ringDensity(70000),0)
  assert.equal(ringDensity(133560),0)
  assert.ok(ringDensity(119000)<ringDensity(130000))
  assert.equal(ringDensity(145000),0)
})

test('Looking around through the rings preserves the route, manual controls take over on either side',()=>{
  const f=Flight.ringApproach()
  advance(f,10)
  f.rotate(.85,-.16)
  const look=f.forward
  advance(f,21)
  assert.equal(f.phase,'descent')
  assert.ok(dot(look,f.forward)>.999999)
  const straight=Flight.ringApproach()
  advance(straight,31)
  assert.ok(len(sub(f.pos,straight.pos))<1e-5)
  for(const [t,control] of [[8,{brake:true}],[15,{strafe:1}],[21,{thrust:1}],[35,{lift:1}]]){
    const g=Flight.ringApproach()
    advance(g,t)
    g.step(1/60,control)
    assert.equal(g.phase,'free')
    const site=g.normal
    g.landBelow()
    advance(g,19)
    assert.equal(g.phase,'fall')
    assert.ok(dot(g.normal,site)>.9999999)
  }
})

test('Cloud entry and hull failure are continuous at different playback rates',()=>{
  for(const fps of [30,60,120,144]){
    const f=Flight.ringApproach()
    advance(f,40,fps)
    assert.equal(f.phase,'descent')
    let start
    while(f.phase==='descent'&&f.time<50){
      if(f.alt<100)start??=f.time
      f.step(1/fps)
    }
    assert.equal(f.phase,'fall')
    assert.ok(f.time-start>4)
    const speed=f.speed
    f.step(1/fps)
    assert.ok(Math.abs(speed-f.speed)<.2)
    const events=new Set()
    while(f.phase==='fall'&&f.time<62){
      const before=f.depth
      f.step(1/fps,{lift:1,brake:true})
      if(f.discharge[2]>.1)events.add(f.discharge[0])
      assert.ok(f.depth>=before)
      assert.ok(Math.abs(height(f.pos,saturn)+f.depth)<1e-5)
    }
    assert.equal(events.size,5)
    assert.equal(f.phase,'dead')
    assert.equal(f.damage,1)
  }
})

test('Separation is at the cloud tops and the tumbling hull crosses the B ring',()=>{
  for(const hz of [30,60,120,144]){
    const f=Flight.ringApproach().startClock()
    advance(f,47,hz)
    assert.equal(f.phase,'descent')
    while(f.time<50&&f.fallProgress<separation)f.step(1/hz)
    assert.equal(failure(f).index,2)
    assert.ok(f.depth>4&&f.depth<5)
    assert.ok(f.elapsed>1.75&&f.elapsed<1.81)
    const frame=f.breakFrame
    advance(f,Math.round((3.8-f.elapsed)*hz)/hz,hz)
    const [a,b,c]=hullOffset(f.fallProgress)
    const ray=add(add(scale(frame.right,a),scale(frame.up,b)),scale(frame.forward,c))
    const [x,y,z]=ringPosition(f.pos,f.world)
    const distance=-y/dot(ray,saturnAxes[1])
    const radius=Math.hypot(x+distance*dot(ray,saturnAxes[0]),z+distance*dot(ray,saturnAxes[2]))
    assert.ok(distance>0&&radius>92000&&radius<117580)
    assert.ok(dot(f.forward,norm(ray))>.92)
    assert.ok(dot(f.up,ray)>0)
    assert.equal(surfaceDistance(f.pos,norm(ray),f.body),Infinity)
  }
})

test('Looking away before contact leaves the release frame and drift unchanged',()=>{
  const a=Flight.ringApproach().startClock(),b=Flight.ringApproach().startClock()
  advance(a,43)
  advance(b,43)
  b.look(1.25,.24)
  advance(a,9)
  advance(b,9)
  assert.ok(dot(a.forward,b.forward)<.7)
  assert.ok(len(sub(a.pos,b.pos))<1e-6)
  assert.deepEqual(a.breakFrame,b.breakFrame)
  assert.ok(dot(a.normal,a.fallPoint)<1-1e-8)
  const escape=Flight.ringApproach()
  advance(escape,42)
  escape.step(1/60,{brake:true,lift:1})
  assert.equal(escape.phase,'free')
  assert.equal(escape.ringSkim,false)
})

test('Ring slabs skip only rows wholly outside the ice envelope on either side of the crossing',()=>{
  for(const [cell,span] of [[.78,10],[.181,8],[.043,9]]){
    for(let i=-500;i<=500;i++){
      const height=i*.017
      const {first,count}=iceRows(height,cell,span)
      const centre=Math.floor(Math.fround(height/cell))
      for(let row=-span;row<=span;row++){
        const min=(centre+row)*cell
        assert.equal(row>=first&&row<first+count,min<1.35&&min+cell> -1.35)
      }
    }
  }
  assert.equal(iceRows(0,.78,10).count,4)
  assert.equal(iceRows(0,1.33,34).count,1)
  assert.equal(iceRows(47,1.33,34).count,0)
})
