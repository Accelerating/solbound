import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,cross,dot,height,len,norm,sub,uranusAxes,uranusSite} from '../src/flight.js'
import {cabinLevels} from '../src/acoustics.js'
import {failure,powerLoss} from '../src/failure.js'

const uranus=bodies[7]
const [east,pole,prime]=uranusAxes
function advance(f,seconds,hz=60){
  for(let i=0;i<seconds*hz;i++)f.step(1/hz)
}

test('Uranus has a sideways ring plane and reachable polar and equatorial sites',()=>{
  const sun=bodies[0].pos
  const orbitNormal=norm(cross(sub(sun,uranus.pos),sub(sun,bodies[3].pos)))
  assert.ok(Math.abs(Math.acos(dot(orbitNormal,pole))*180/Math.PI-97.77)<1e-6)
  assert.ok(dot(norm(sub(sun,uranus.pos)),pole)>.6)
  assert.ok(dot(uranusSite(0,0),prime)>.999999)
  assert.ok(dot(uranusSite(0,90),east)>.999999)
  assert.ok(dot(uranusSite(90,0),pole)>.999999)
  assert.equal(uranusSite(95,180),null)
  for(const site of [prime,east,pole,uranusSite(-90,0),uranusSite(-58,171)]){
    const f=Flight.mapOrbit(uranus,false,site)
    assert.ok(dot(f.aimSite,site)>.999999)
    f.guide()
    advance(f,20)
    assert.equal(f.phase,'fall')
    assert.ok(dot(f.normal,site)>.999999)
  }
})

test('The polar route crosses the Beta–Eta gap once and turns into the sunlit cap',()=>{
  const f=Flight.uranusApproach(false)
  assert.equal(f.body,uranus)
  assert.equal(f.assisted,false)
  assert.equal(f.phase,'orbit')
  const destination=uranusSite(68.5,.89*180/Math.PI)
  let crossings=0
  while(f.guided&&f.time<44){
    const {alt,normal,forward,up,phase,speed}=f
    f.step(1/60)
    assert.ok(f.alt<=alt+1e-6)
    assert.ok(dot(f.forward,forward)>.99999&&dot(f.up,up)>.99999)
    if(dot(normal,pole)<0&&dot(f.normal,pole)>=0){
      const radius=len(sub(f.pos,uranus.pos))
      assert.ok(radius>45661+700&&radius<47176-700)
      assert.ok(Math.abs(f.time-10)<.02)
      crossings++
    }
    if(phase==='orbit'&&f.phase==='descent'){
      assert.ok(Math.abs(f.time-23)<.02)
      assert.ok(Math.abs(speed-f.speed)<50)
      assert.ok(dot(f.site,destination)>.999999)
    }
  }
  assert.equal(crossings,1)
  assert.equal(f.phase,'fall')
  assert.ok(Math.abs(f.time-42.5)<.04)
  assert.ok(dot(f.normal,destination)>.999999)
  assert.ok(Math.abs(f.speed-12)<.1)
})

test('Free look through the bank leaves the destination intact, controls can interrupt either leg',()=>{
  const f=Flight.uranusApproach()
  advance(f,8)
  f.rotate(-.83,.27)
  const look=f.forward
  advance(f,18)
  assert.equal(f.phase,'descent')
  assert.ok(dot(f.forward,look)>.9999999)
  assert.ok(dot(f.site,uranusSite(68.5,.89*180/Math.PI))>.9999999)
  f.guide()
  assert.equal(f.phase,'free')
  const here=f.normal
  f.landBelow()
  advance(f,20)
  assert.ok(dot(f.normal,here)>.9999999)
  assert.equal(f.phase,'fall')
  for(const [time,input] of [[7,{thrust:1}],[11,{strafe:-1}],[18,{lift:1}],[32,{brake:true}]]){
    const g=Flight.uranusApproach()
    advance(g,time)
    g.step(1/60,input)
    assert.equal(g.phase,'free')
  }
})

test('A powerless plunge tracks pressure depth and three diffuse flashes at 30, 60 and 120 Hz',()=>{
  let end
  for(const hz of [30,60,120]){
    const f=Flight.uranusApproach()
    advance(f,43,hz)
    assert.equal(f.phase,'fall')
    const events=new Map()
    while(f.phase==='fall'&&f.time<56){
      const depth=f.depth
      f.step(1/hz,{lift:1,brake:true})
      assert.ok(f.depth>depth)
      assert.ok(Math.abs(height(f.pos,uranus)+f.depth)<1e-5)
      assert.equal(f.power,0)
      const [id,,pulse]=f.discharge
      if(pulse>.1&&!events.has(id))events.set(id,f.elapsed)
    }
    assert.deepEqual([...events.keys()],[1,2,3])
    for(const [id,time] of events)assert.ok(Math.abs(time-[3.1,7.48,10.88][id-1])<.034)
    assert.equal(f.phase,'dead')
    assert.equal(f.damage,1)
    assert.ok(Math.abs(f.depth-230.58)<1e-5)
    if(end)assert.ok(len(sub(end,f.pos))<.001)
    end=f.pos
  }
})

test('The vertical gap leads into a sunlit cap even with a moving sky',()=>{
  const f=Flight.uranusApproach().startClock()
  advance(f,10)
  assert.ok(Math.abs(dot(pole,f.right))>.98)
  assert.ok(Math.abs(dot(pole,f.up))<.06)
  advance(f,26)
  const side=Flight.uranusApproach().startClock()
  advance(side,36)
  side.look(.94,-.18)
  advance(f,5)
  advance(side,5)
  const light=norm(sub(f.world[0].pos,f.pos))
  const z=dot(light,f.forward)
  assert.ok(z>.8)
  // Inside the upper right quadrant at the default vertical field of view.
  assert.ok(dot(light,f.up)>0&&dot(light,f.up)<.54*z)
  assert.ok(dot(light,f.right)>0&&dot(light,f.right)<.86*z)
  assert.ok(dot(f.normal,pole)>.92)
  assert.ok(dot(f.forward,side.forward)<.9)
  advance(f,4)
  advance(side,4)
  assert.ok(len(sub(f.pos,side.pos))<1e-6)
  assert.equal(f.phase,'fall')
  const escape=Flight.uranusApproach()
  advance(escape,37)
  escape.step(1/60,{brake:true,lift:1})
  assert.equal(escape.phase,'free')
  assert.equal(escape.polarGlide,false)
})

test('Thermal loss precedes the quiet interval and the three structural failures',()=>{
  for(const hz of [30,60,120,144]){
    const f=Flight.uranusApproach().startClock()
    advance(f,42,hz)
    assert.equal(f.temperature,22)
    const moments=[]
    let cut,previous=f.temperature
    while(f.phase!=='dead'&&f.time<56){
      f.step(1/hz)
      if(f.phase!=='fall')continue
      assert.ok(f.temperature<=previous&&previous-f.temperature<.6)
      previous=f.temperature
      if(powerLoss(f)===1){
        cut??=f.elapsed
        assert.deepEqual(cabinLevels(f),{burn:0,fan:0,circuits:0,loss:1})
        assert.ok(f.recording.temperature<=-92)
      }
      if(failure(f).index===moments.length)moments.push(f.elapsed)
    }
    assert.equal(f.phase,'dead')
    assert.equal(moments.length,4)
    assert.ok(moments[0]<cut&&cut>7&&cut<7.1)
    assert.ok(moments[1]-cut>2.8)
    assert.ok(moments[2]-moments[1]>1.1)
    assert.ok(moments[3]-moments[2]>.9)
    assert.equal(f.temperature,-182)
  }
})
