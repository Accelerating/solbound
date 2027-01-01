import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,eclipseDuration} from '../src/flight.js'
import {add,sub,scale,dot,len,norm,perpendicular} from '../src/vector.js'
import {discLight,sunlightAt,LightMeter,parentMeter} from '../src/light.js'

const [star,,venus,earth,mars,jupiter,saturn,,,moon]=bodies
const near=(x,y,tol=1e-8)=>assert.ok(Math.abs(x-y)<tol,`${x} differs from ${y}`)
const toSun=b=>norm(sub(star.pos,b.pos))
function atDistance(b,d){
  const f=new Flight()
  f.pos=add(b.pos,scale(toSun(b),d))
  f.refresh()
  return f
}

test('Solar contacts include total and annular eclipses and change continuously',()=>{
  assert.equal(discLight(1,2,3),1)
  assert.equal(discLight(1,2,1),0)
  assert.equal(discLight(1,1,0),0)
  assert.equal(discLight(2,1,0),.75)
  near(discLight(1,1,1),1/3+Math.sqrt(3)/(2*Math.PI))
  for(const r of [.01,.8,1,2,20]){
    let last=discLight(1,r,0)
    for(let i=0;i<=1000;i++){
      const value=discLight(1,r,Math.abs(1-r)+2*Math.min(1,r)*i/1000)
      assert.ok(value>=last-1e-9&&value<=1&&value-last<.003)
      last=value
    }
    near(last,1)
  }
})

test('The Sun shrinks from Mercury to Neptune at the same field of view',()=>{
  let last=Infinity
  for(const body of bodies.slice(1,9)){
    const f=atDistance(body,body.r+(body.id===8?14091:1540))
    const {radius,gap}=sunlightAt(f)
    assert.ok(gap>.52)
    assert.ok(radius<last)
    near(Math.sin(radius)*len(sub(star.pos,f.pos)),3600000*Math.sin(2.12*Math.PI/360))
    last=radius
  }
  near(last*360/Math.PI,.239,.001)
})

test('Solar diameter grows continuously sunward and matches the close flyby sphere',()=>{
  let previous=0
  for(let d=4200000;d>=900000;d-=1000){
    const pos=add(star.pos,scale(toSun(earth),-d))
    const {radius,projected}=sunlightAt({pos})
    assert.ok(radius>previous)
    if(previous)assert.ok(radius/previous<1.006)
    if(d<1200000){
      assert.equal(projected,false)
      near(radius,Math.asin(star.r/d))
    }
    previous=radius
  }
})

test('White sunlight fades within Earth’s atmosphere independently of disc size',()=>{
  const f=Flight.sunwardTrial(true)
  let previous=1
  for(let h=0;h<=120;h++){
    f.pos=add(earth.pos,scale(toSun(earth),earth.r+h))
    f.refresh()
    const {skySun,radius}=sunlightAt(f)
    near(radius*360/Math.PI,2.12,.005)
    if(h<=10)near(skySun,1)
    if(h>=100)near(skySun,0)
    assert.ok(skySun<=previous&&previous-skySun<.03)
    previous=skySun
  }
  for(const b of [moon,mars])near(sunlightAt(atDistance(b,b.r+1)).skySun,0)
})

test('Sunward launch keeps the disc stable across Earth and Moon handoff even at full thrust',()=>{
  const f=Flight.sunwardTrial(true)
  let last=sunlightAt(f),moonPassed=false
  near(dot(f.forward,last.sun),1)
  for(let i=0;i<30*25&&len(sub(f.pos,earth.pos))<600000;i++){
    f.step(1/30,{lift:1,thrust:1})
    const next=sunlightAt(f)
    if(f.body===moon)moonPassed=true
    assert.ok(next.radius/last.radius<1.09)
    assert.ok(last.skySun-next.skySun<.055)
    last=next
  }
  assert.ok(moonPassed&&len(sub(f.pos,earth.pos))>=600000)
  near(last.skySun,0)
})

test('Solar occlusion uses foreground bodies even when the nearest body is different',()=>{
  for(const b of [earth,moon,jupiter,saturn]){
    const day=sunlightAt(atDistance(b,b.r*2))
    assert.equal(day.light,1)
    assert.equal(day.blocker,null)
    const night=sunlightAt(atDistance(b,-b.r*2))
    assert.equal(night.light,0)
    assert.equal(night.blocker,b)
  }
  const f=atDistance(moon,-moon.r*20)
  const eclipse=sunlightAt(f)
  assert.equal(f.body,earth)
  assert.equal(eclipse.blocker,moon)
  assert.equal(eclipse.light,0)
  f.pos=add(f.pos,scale(perpendicular(toSun(moon)),moon.r*1.30))
  f.refresh()
  const grazing=sunlightAt(f)
  assert.equal(grazing.blocker,moon)
  assert.ok(grazing.light>.9&&grazing.light<1)
  assert.equal(sunlightAt(atDistance(venus,venus.r+20)).light,0)
})

test('A ridge between the observer and the Sun can hide the visible part of a sunset',()=>{
  const sun=toSun(mars)
  // Put the smaller Martian Sun just above the geometric horizon.
  const f=Flight.trial(mars,true,norm(add(perpendicular(sun),scale(sun,-.0094))),mars)
  f.bindTerrain(mars,()=>0)
  const flat=sunlightAt(f)
  assert.ok(flat.light>.5&&flat.light<.6)
  f.bindTerrain(mars,n=>dot(sub(n,f.normal),sun)*mars.r>.45?.36:0)
  assert.equal(sunlightAt(f).light,0)
  f.bindTerrain(mars,n=>dot(sub(n,f.normal),sun)*mars.r<-.45?.36:0)
  near(sunlightAt(f).light,flat.light)
})

for(const b of [earth,jupiter]){
  test(b.en+' flyby has two gradual solar contacts and leaves shadow at any frame rate',()=>{
    let reference
    for(const hz of [30,60,120]){
      const f=Flight.eclipseApproach(b)
      const curve=[]
      let prev=1
      for(let i=0;i<=hz*eclipseDuration;i++){
        if(i)f.step(1/hz)
        assert.equal(f.body,b)
        assert.ok(f.alt>b.r*.8)
        assert.equal(f.guided,i<hz*eclipseDuration)
        const {light,glint,sun,radius}=sunlightAt(f)
        near(len(glint),1)
        assert.ok(dot(glint,sun)>=Math.cos(radius)-1e-9)
        if(light>.005&&light<.1){
          const r=Math.asin(b.r/(b.r+f.alt))
          assert.ok(dot(glint,scale(f.normal,-1))<Math.cos(r))
        }
        const change=i<=hz*eclipseDuration/2?prev-light:light-prev
        assert.ok(change>=-1e-9&&change<.025)
        prev=light
        if(i%hz===0)curve.push(light)
      }
      assert.equal(curve[0],1)
      assert.equal(curve[19],0)
      assert.equal(curve.at(-1),1)
      assert.equal(f.phase,'free')
      assert.equal(f.eclipsePass,false)
      if(reference)curve.forEach((x,i)=>near(x,reference[i]))
      reference=curve
    }
  })

  test(b.en+' eclipse allows free look, manual takeover and a normal subsequent flight',()=>{
    const f=Flight.eclipseApproach(b,false)
    const baseline=Flight.eclipseApproach(b,false)
    f.step(.01,{yaw:.43})
    baseline.step(.01)
    near(len(sub(f.pos,baseline.pos)),0)
    assert.ok(dot(f.forward,baseline.forward)<.95)
    assert.ok(f.eclipsePass)
    f.step(.01,{thrust:1})
    assert.equal(f.phase,'free')
    assert.ok(!f.eclipsePass&&!f.assisted)
    baseline.guide()
    assert.equal(baseline.phase,'free')
    assert.ok(!baseline.eclipsePass)
  })
}

test('Dark adaptation lags the view, recovers faster in sunlight, and resets for a new flight',()=>{
  const f=atDistance(earth,earth.r*5),sun=toSun(earth)
  const meter=new LightMeter()
  const read=dt=>meter.update(f,.625,16/9,dt)
  f.orient(sun,perpendicular(sun))
  const bright=read(0)
  f.orient(scale(sun,-1),perpendicular(sun))
  const paused=read(0)
  near(bright.gain,paused.gain)
  near(bright.starlight,paused.starlight)
  const opening=read(.5),dark=read(12)
  assert.ok(bright.gain<opening.gain&&opening.gain<dark.gain)
  assert.ok(bright.starlight<opening.starlight&&opening.starlight<dark.starlight)
  assert.equal(dark.cabin,1)
  f.orient(sun,perpendicular(sun))
  const closing=read(.5)
  assert.ok(closing.starlight<opening.starlight&&closing.gain<opening.gain)
  const next=Flight.eclipseApproach(jupiter)
  next.step(eclipseDuration/2)
  const total=meter.update(next,.625,16/9,0)
  assert.equal(total.cabin,0)
  assert.ok(total.starlight>.95)
})

test('Metering sees a bright parent only above the local horizon and inside the view',()=>{
  const europa=bodies[10]
  const dir=norm(sub(jupiter.pos,europa.pos))
  const f=new Flight()
  f.pos=add(europa.pos,scale(dir,europa.r+.2))
  f.refresh()
  assert.equal(f.body.id,10)
  const read=sun=>parentMeter(f,sun,.625,16/9)
  const full=scale(dir,-1)
  f.orient(dir,perpendicular(dir))
  assert.ok(read(full)>.1)
  near(read(dir),0)
  f.orient(full,perpendicular(dir))
  near(read(full),0)
  f.pos=add(europa.pos,scale(dir,-europa.r-.2))
  f.refresh()
  f.orient(dir,perpendicular(dir))
  near(read(full),0)
})
