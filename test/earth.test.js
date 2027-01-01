import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,earthAxes,earthSite,dot,len,sub} from '../src/flight.js'

test('Earth start sites project back to their texture coordinates across the date line',()=>{
  for(const [lat,lon] of [[0,0],[46,8],[39.91,116.41],[-38,-70],[28,179.99],[-62,-179.99]]){
    const n=earthSite(lat,lon)
    const [x,y,z]=earthAxes.map(axis=>dot(axis,n))
    assert.ok(Math.abs(len(n)-1)<1e-12)
    assert.ok(Math.abs(Math.atan2(x,z)*180/Math.PI-lon)<1e-9)
    assert.ok(Math.abs(Math.asin(y)*180/Math.PI-lat)<1e-9)
  }
  for(const bad of [[91,0],[NaN,90],[0,-180.01],[0,null]])assert.equal(earthSite(...bad),null)
})

test('A coordinate trial starts at 180 m, can land directly below and lift off',()=>{
  for(const site of [earthSite(46,8),earthSite(16.85,58.16),earthSite(-90,0)]){
    const f=Flight.trial(bodies[3],true,site)
    assert.ok(Math.abs(f.alt-.18)<1e-7)
    assert.equal(f.phase,'hover')
    f.landBelow()
    for(let i=0;i<600&&f.guided;i++)f.step(1/60)
    assert.equal(f.phase,'landed')
    assert.ok(len(sub(f.normal,site))<1e-9)
    f.takeOff()
    f.step(1/60)
    assert.equal(f.phase,'hover')
    assert.ok(f.alt>0)
  }
})

test('Earth parameters leave other trials unchanged',()=>{
  for(const b of [bodies[0],bodies[1],bodies[2],bodies[9]]){
    const original=Flight.trial(b,true)
    const withLocation=Flight.trial(b,true,earthSite(46,8))
    assert.deepEqual(original.pos,withLocation.pos)
    assert.deepEqual(original.view,withLocation.view)
  }
})
