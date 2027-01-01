import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,add,bodies,dot,height,len,norm,ringPosition,saturnAxes,saturnSite,scale,sub,surfaceDistance} from '../src/flight.js'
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
  for(const fps of [30,60,120]){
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
