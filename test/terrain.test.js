import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,height,scale,add,norm,marsAxes,earthAxes} from '../src/flight.js'
import {Surface} from '../src/contact.js'
import {terrainSampler,bilinear,openOcean} from '../src/terrain.js'

const b=bodies[4],north=[0,0,1]
const close=(a,b,tol=1e-6)=>assert.ok(Math.abs(a-b)<tol,a+' differs from '+b)
const local=fn=>n=>fn(n[0]*b.r,n[1]*b.r)
function trial(fn,h=.05,assisted=true){
  const f=Flight.trial(b,assisted,north,b)
  f.orient([1,0,0],north)
  f.bindTerrain(b,local(fn))
  f.pos=f.terrain.point(north,h)
  f.refresh()
  return f
}
function finish(f){
  for(let i=0;i<1500&&f.guided;i++)f.step(1/60)
  assert.ok(!f.guided)
}

test('Height filtering wraps longitude, clamps poles and decodes packed DEMs',()=>{
  const map={width:2,height:2,data:new Uint8Array([12,30,72,144]),stride:1}
  close(bilinear(map,.25,.25),12/255)
  close(bilinear(map,1,.25),21/255)
  close(bilinear(map,-.25,0,0,false),30/255)
  close(bilinear(map,-.25,1,0,false),144/255)
  close(bilinear(map,.25,0),42/255)
  const field={width:1,height:1,stride:3,data:new Uint8Array([0,0,0])}
  const mars=terrainSampler(b,{map,field})
  const dem=18*108/255-8.5
  const gain=.61+.55*((dem+4)/7)**2*(3-2*(dem+4)/7)
  // The equator of the lower half is clamped to the only elevation row.
  close(mars(marsAxes[2]),1.26*dem-26/1536*(163+8.3*1.46+.37)*gain)
  const venus=terrainSampler(bodies[2],{field})
  close(venus(north),-.4*(1.21+.113+.0135)-.3*(.00126+.000322+.000039))
  const ocean={width:1,height:1,stride:2,data:new Uint8Array([0,255])}
  close(terrainSampler(bodies[3],{map:ocean,field})(north),0)
})

test('Terrain below the reference sphere is flyable and map upgrades preserve clearance',()=>{
  const f=trial(()=>-6,.02)
  close(height(f.pos,b),-5.98)
  close(f.alt,.02)
  f.bindTerrain(b,()=>-8)
  close(height(f.pos,b),-7.98)
  close(f.alt,.02)
  f.landBelow()
  finish(f)
  assert.equal(f.phase,'landed')
  close(height(f.pos,b),-8)
  f.step(1/60,{lift:1})
  for(let i=0;i<132;i++)f.step(1/60)
  assert.equal(f.phase,'hover')
  close(f.alt,.025,.0004)
  f.landBelow()
  finish(f)
  f.guide()
  finish(f)
  assert.equal(f.phase,'free')
  assert.equal(f.hasTerrain,false)
})

test('Clearance and radial height are inverse from a deep basin to orbital altitude',()=>{
  for(const z of [-12,0,25]){
    const s=new Surface(b,()=>z)
    for(const h of [0,.005,2,39.9,40,40.1,80,139.99,140,175]){
      close(s.clearance(north,s.radial(north,h)),h)
    }
  }
})

test('Level coasting crosses a valley and gains clearance without riding its floor',()=>{
  const f=trial(x=>-.08*Math.sin(x*Math.PI/.2)**2,.04)
  f.forwardSpeed=.1
  for(let i=0;i<60;i++)f.step(1/60)
  close(f.alt,.119,.003)
  close(height(f.pos,b),.039,.003)
  for(let i=0;i<60;i++)f.step(1/60)
  close(f.alt,.036,.005)
  assert.equal(f.phase,'hover')
})

test('An intermediate narrow ridge hits the ship even when both endpoints clear it',()=>{
  for(const phase of ['hover','free']){
    const f=trial(x=>Math.max(0,.0015-3*Math.abs(x-.0008)),.0006)
    f.setPhase(phase)
    f.forwardSpeed=.1
    f.step(1/60)
    assert.equal(f.phase,'impact')
    close(f.alt,0)
    close(f.normal[0]*b.r,.0005,2e-6)
    for(let i=0;i<150;i++)f.step(1/60)
    assert.equal(f.phase,'dead')
  }
})

test('Assist clears a gentle slope, a skid costs hull integrity and a fast wall hit is fatal',()=>{
  for(const assisted of [true,false]){
    const f=trial(x=>x*.09,.01,assisted)
    f.forwardSpeed=.09
    for(let i=0;i<180&&!f.locked;i++)f.step(1/60)
    assert.equal(f.phase,assisted?'hover':'landed')
    if(assisted)assert.ok(f.alt>.003&&f.damage===0)
    else assert.ok(f.damage>0&&f.damage<.4)
  }
  for(const assisted of [true,false]){
    const f=trial(x=>Math.max(0,(x-.18)*1.6),.02,assisted)
    f.forwardSpeed=.1
    f.step(1/60)
    assert.ok(f.obstacle>0)
    for(let i=0;i<180&&!f.locked;i++)f.step(1/60)
    // The climb jets turn a head-on wall hit into a glancing blow.
    assert.equal(f.phase,assisted?'hover':'impact')
    if(assisted)assert.ok(f.damage>.6&&f.damage<1)
    else assert.equal(f.damage,1)
  }
})

test('L refuses a slope, G lands nearby and checks the entire footprint',()=>{
  const f=trial(x=>Math.max(-.005,Math.min(.005,.52*x)))
  f.landBelow()
  assert.equal(f.groundNotice,'tooSteep')
  assert.equal(f.phase,'hover')
  f.guide()
  assert.equal(f.phase,'descent')
  assert.ok(f.diversion>0&&f.diversion<=.3)
  finish(f)
  assert.equal(f.phase,'landed')
  assert.equal(f.terrain.survey(f.normal).reason,null)
  const rock=trial((x,y)=>Math.hypot(x,y)<.001?.001:0)
  rock.landBelow()
  assert.equal(rock.groundNotice,'unevenGround')
})

test('No site found leaves control with the pilot. Gentle contact with a slope rebounds',()=>{
  const f=trial(x=>x*.8,.0001)
  f.guide()
  assert.equal(f.groundNotice,'noLandingSite')
  f.drift=scale(north,-.01)
  f.step(1/60,{lift:-1})
  assert.equal(f.phase,'hover')
  assert.ok(f.alt>0&&f.verticalSpeed>0)
  assert.equal(f.groundNotice,'tooSteep')
})

test('A low reticle ray selects the first visible ridge above a negative datum',()=>{
  const f=trial(x=>-4+Math.max(0,x-.1),.04)
  assert.ok(f.aimed)
  close(f.aimSite[0]*b.r,.143,.001)
  f.orient(norm(add([1,0,0],scale(north,-.5))),north)
  close(f.aimSite[0]*b.r,.086,.001)
})

test('If L was requested before terrain arrived, an unsafe approach stops above the site',()=>{
  const f=Flight.mapOrbit(b,true,north)
  f.landBelow()
  while(f.alt>150&&f.guided)f.step(1/60)
  f.bindTerrain(b,local(x=>x*.5))
  finish(f)
  assert.equal(f.phase,'hover')
  close(f.alt,.025)
  assert.equal(f.groundNotice,'tooSteep')
})

test('A vertical dive into a basin crashes at the floor, not at zero global altitude',()=>{
  const f=trial(()=>-2,.001)
  f.setPhase('free')
  f.orient([0,0,-1],[0,1,0])
  f.forwardSpeed=.1
  f.step(1/60)
  assert.equal(f.phase,'impact')
  close(height(f.pos,b),-2)
  close(f.alt,0)
  const slow=trial(()=>-2,.0001)
  slow.drift=scale(north,-.009)
  slow.step(1/60,{lift:-1})
  assert.equal(slow.phase,'landed')
})

test('Lookahead follows the ship during freelook, and a timely climb clears the wall',()=>{
  const f=trial(x=>x<.24?0:Math.min(.042,2*(x-.24)),.02)
  f.forwardSpeed=.1
  f.step(1/60)
  f.orient([0,1,0],north)
  f.step(1/60)
  assert.ok(f.obstacle>0)
  for(let i=0;i<210;i++)f.step(1/60,{lift:1})
  assert.equal(f.phase,'hover')
  assert.ok(f.normal[0]*b.r>.3)
  assert.ok(f.alt>.01)
})

test('An assisted approach to a visible shelf clears the ridge before flaring',()=>{
  const f=trial(x=>Math.max(0,.03-Math.abs(x-.09)),.08)
  f.orient(norm([1,0,-.3]),north)
  const site=f.aimSite
  assert.ok(site[0]*b.r>.2)
  f.guide()
  let crossed=false
  for(let i=0;i<300&&f.guided;i++){
    f.step(1/60)
    if(Math.abs(f.normal[0]*b.r-.09)<.01){
      crossed=true
      assert.ok(f.alt>.01)
    }
  }
  assert.equal(f.phase,'landed')
  assert.ok(crossed)
  close(f.normal[0]*b.r,site[0]*b.r)
})

test('A sunset approach also checks the landing zone before touchdown',()=>{
  const f=trial(()=>0)
  f.guide(b,{sunset:true})
  while(f.elapsed<8.8)f.step(1/60)
  // The final sunset track remains fixed after 51% of the descent.
  for(let i=0;i<45;i++)f.step(1/60)
  const centre=f.normal[0]*b.r
  f.bindTerrain(b,local(x=>Math.max(-.005,Math.min(.005,.52*(x-centre)))))
  finish(f)
  assert.equal(f.phase,'landed')
  assert.ok(f.diversion>0)
  assert.equal(f.terrain.survey(f.normal).reason,null)
})

test('Open-water shortcut rejects inland and coastal rays, including a shoreline across the date line',()=>{
  const width=512,height=256,stride=2,data=new Uint8Array(width*height*stride)
  const map={width,height,stride,data}
  for(let i=1;i<data.length;i+=2)data[i]=185
  const [east,north,prime]=earthAxes
  assert.ok(openOcean(map,prime))
  assert.ok(!openOcean(map,north))
  assert.ok(!openOcean(null,east))
  data[(128*width+257)*stride]=185
  assert.ok(!openOcean(map,prime))
  assert.ok(openOcean(map,scale(prime,-1)))
  data[128*width*stride+1]=52
  assert.ok(!openOcean(map,scale(prime,-1)))
  assert.ok(openOcean(map,east))
})
