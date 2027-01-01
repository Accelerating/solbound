import test from 'node:test'
import assert from 'node:assert/strict'
import {bodies,Flight,marsAxes,marsSite,dot,len,norm,sub} from '../src/flight.js'

const mars=bodies[4]
const locations=[[18.65,-133.8],[-10,-69],[-86,-90],[75,-97],[14,-179.99],[-14,179.99]]
test('Mars uses the same latitude and east longitude on the globe and the ground',()=>{
  for(const [lat,lon] of locations){
    const n=marsSite(lat,lon)
    const [x,y,z]=marsAxes.map(axis=>dot(axis,n))
    assert.ok(Math.abs(len(n)-1)<1e-12)
    assert.ok(Math.abs(Math.atan2(x,z)*180/Math.PI-lon)<1e-9)
    assert.ok(Math.abs(Math.asin(y)*180/Math.PI-lat)<1e-9)
  }
  const sun=norm(sub(bodies[0].pos,mars.pos))
  assert.ok(dot(marsSite(18.65,-133.8),sun)>.3)
  assert.ok(dot(marsSite(-10,-69),sun)>.9)
  assert.ok(Math.abs(dot(marsSite(75,-97),sun))<.13)
  for(const bad of [[null,88],[91,0],[-91,0],[0,-181],[0,NaN]])assert.equal(marsSite(...bad),null)
})

test('Martian orbital and surface links agree at the canyon, volcano, seam and poles',()=>{
  for(const [lat,lon] of [...locations,[-90,0],[90,0]]){
    const site=marsSite(lat,lon)
    const orbit=Flight.mapOrbit(mars,true,site)
    assert.ok(len(sub(orbit.aimSite,site))<1e-8)
    assert.equal(orbit.action,'Land on target')
    const trial=Flight.trial(mars,true,site,mars)
    assert.ok(Math.abs(trial.alt-.18)<1e-7)
    assert.equal(trial.phase,'hover')
    orbit.guide()
    trial.landBelow()
    for(const f of [orbit,trial]){
      for(let i=0;i<1300&&f.guided;i++)f.step(1/60)
      assert.equal(f.phase,'landed')
      assert.equal(f.body,mars)
      assert.ok(len(sub(f.normal,site))<1e-8)
      f.takeOff()
      f.step(1/60)
      assert.equal(f.phase,'hover')
      assert.ok(f.alt>0)
    }
  }
})
