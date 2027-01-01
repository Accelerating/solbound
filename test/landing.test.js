import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies} from '../src/flight.js'
import {dot,len,norm,sub,scale,cross} from '../src/vector.js'
import {landingLoad} from '../src/contact.js'
import {localVector} from '../src/ephemeris.js'
import {Cockpit} from '../src/cockpit.js'

const moon=bodies[9]
const near=(x,y,tol=1e-7)=>assert.ok(Math.abs(x-y)<tol,x+' differs from '+y)
const bank=f=>Math.atan2(-dot(f.right,f.normal),dot(f.up,f.normal))
const tick=(f,seconds,hz=60,input={})=>{
  for(let i=0;i<Math.round(seconds*hz);i++)f.step(1/hz,input)
}
function angled(body=moon){
  const f=Flight.tiltTrial(body).startClock()
  f.bindTerrain(f.body,()=>0)
  return f
}
function contact(f,hz=60,input={}){
  for(let i=0;i<hz*8&&f.phase!=='landed'&&!f.locked;i++){
    const local=v=>localVector(f.body,v)
    const before=[local(f.forward),local(f.up)]
    f.step(1/hz,input)
    assert.equal(f.obstacle,null)
    if(f.phase==='landed'){
      near(len(sub(before[0],local(f.forward))),0)
      near(len(sub(before[1],local(f.up))),0)
    }
  }
  assert.equal(f.phase,'landed')
}

test('Touchdown preserves the incoming view, rebounds once and settles on all nine worlds',()=>{
  for(const body of bodies.filter(b=>!b.fatal))for(const hz of [30,60,120]){
    const f=angled(body)
    contact(f,hz)
    const site=localVector(f.body,f.normal)
    assert.ok(f.damage>.05&&f.damage<.25)
    near(bank(f),.5)
    tick(f,.5,hz)
    near(bank(f),.15,.003)
    tick(f,.5,hz)
    assert.ok(bank(f)<-.025&&bank(f)>-.05)
    tick(f,2.1,hz)
    near(dot(f.up,f.normal),1)
    near(dot(f.forward,f.normal),0)
    near(len(sub(site,localVector(f.body,f.normal))),0)
    assert.equal(f.alt,0)
    assert.equal(f.recentDamage,0)
    assert.equal(f.settling,null)
  }
})

test('Reduced motion levels without overshoot or seat recoil',()=>{
  const f=angled(),c=new Cockpit()
  contact(f,60,{reducedMotion:true})
  let tilt=bank(f)
  for(let i=0;i<200;i++){
    f.step(1/60)
    assert.ok(bank(f)>=-1e-8&&bank(f)<=tilt+1e-8)
    tilt=bank(f)
    assert.deepEqual(c.update(f,1/60,true,true).seat,[0,0,0])
  }
  near(tilt,0)
})

test('Free look during recovery is retained and immediate liftoff never resets the view',()=>{
  const a=angled(),b=angled()
  for(const f of [a,b]){
    contact(f)
    tick(f,.3)
  }
  b.look(.65,.31)
  const relative=()=>[dot(a.forward,b.forward),dot(a.up,b.up),dot(a.right,b.forward)]
  const offsets=relative()
  for(const f of [a,b])tick(f,3)
  relative().forEach((v,i)=>near(v,offsets[i]))
  assert.ok(dot(a.forward,b.forward)<.8)
  const f=angled()
  contact(f)
  tick(f,.25)
  const view=f.view,damage=f.damage
  f.takeOff()
  assert.deepEqual(f.view,view)
  tick(f,.25)
  assert.ok(f.alt>0&&f.phase==='hover')
  near(bank(f),Math.atan2(-dot(view.right,f.normal),dot(view.up,f.normal)),.001)
  assert.equal(f.damage,damage)
})

test('Low G and L land without steering a banked cockpit or billing a safe flare',()=>{
  for(const vertical of [false,true]){
    const f=Flight.trial(moon,true)
    f.bindTerrain(f.body,()=>0)
    f.rotate(.3,-.25,.56)
    const initial=f.view
    if(vertical)f.landBelow()
    else f.guide()
    contact(f)
    assert.deepEqual(f.view,initial)
    assert.equal(f.damage,0)
    tick(f,4)
    near(dot(f.up,f.normal),1)
  }
})

test('A bank in hover cannot turn the lateral thrusters into a dive',()=>{
  for(const roll of [-1,.7,1.56]){
    const f=Flight.trial(moon,true)
    f.rotate(0,0,roll)
    tick(f,1,60,{strafe:1})
    near(dot(f.driveRight,f.normal),0,.0001)
    assert.ok(f.horizontalSpeed>.01&&f.alt>.178)
  }
})

test('Normal speed costs more integrity than sliding and looking down costs nothing',()=>{
  const n=[0,1,0]
  const cost=(slide,down)=>landingLoad([slide/1000,-down/1000,0],n).loss
  assert.equal(cost(35,10),0)
  assert.equal(cost(0,18),0)
  assert.ok(cost(0,50)>cost(50,0))
  assert.ok(cost(0,50)<cost(0,80))
  assert.equal(cost(0,100),100)
  const a=angled(),b=angled()
  b.orient(scale(b.normal,-1),norm(cross(b.normal,b.right)))
  for(const f of [a,b]){
    contact(f)
    tick(f,6)
    near(dot(f.up,f.normal),1)
  }
  assert.equal(a.damage,b.damage)
})

test('Repeated hard landings consume the remaining hull, with no refill during failure',()=>{
  const f=angled()
  for(let i=0;i<3;i++){
    f.setPhase('free')
    f.pos=f.terrain.point(f.normal,.001)
    f.refresh()
    f.setCruise(scale(f.normal,-.07))
    f.step(1/60)
    if(i<2){
      assert.ok(f.damage>.4*(i+1)&&f.damage<1)
      assert.equal(f.phase,'landed')
      f.takeOff()
    }
  }
  assert.equal(f.phase,'impact')
  assert.equal(f.damage,1)
  tick(f,1)
  assert.equal(f.damage,1)
  tick(f,1.5)
  assert.equal(f.phase,'dead')
  assert.equal(angled().damage,0)
})

test('Arrival at a lethal body never repairs earlier landing damage',()=>{
  const f=Flight.trial(bodies[0],true)
  f.damage=.56
  tick(f,18)
  assert.equal(f.phase,'fall')
  assert.ok(f.damage>=.56&&f.damage<1)
  tick(f,11)
  assert.equal(f.damage,1)
})
