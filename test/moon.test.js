import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,moonAxes,moonSite,dot,len,norm,sub} from '../src/flight.js'

const earth=bodies[3],moon=bodies[9]
test('The lunar prime meridian faces Earth and map coordinates round-trip at the seam',()=>{
  const toEarth=norm(sub(earth.pos,moon.pos))
  assert.ok(len(sub(moonSite(0,0),toEarth))<1e-12)
  for(const [lat,lon] of [[12,-70],[-22,-75],[53,179.99],[-87,-179.99],[0,90]]){
    const n=moonSite(lat,lon)
    const [x,y,z]=moonAxes.map(axis=>dot(axis,n))
    assert.ok(Math.abs(len(n)-1)<1e-12)
    assert.ok(Math.abs(Math.atan2(x,z)*180/Math.PI-lon)<1e-9)
    assert.ok(Math.abs(Math.asin(y)*180/Math.PI-lat)<1e-9)
  }
  for(const bad of [[91,0],[0,Infinity],[-90,-181],[0,null]])assert.equal(moonSite(...bad),null)
})

test('Orbital and low lunar starts land at the same location on both hemispheres and poles',()=>{
  for(const [lat,lon] of [[-22,-75],[0,0],[23,174],[90,0],[-90,180]]){
    const site=moonSite(lat,lon)
    const orbital=Flight.lunarOrbit(true,site)
    assert.equal(orbital.action,'Land on target')
    assert.ok(len(sub(orbital.aimSite,site))<1e-8)
    const low=Flight.trial(moon,true,site,moon)
    assert.ok(Math.abs(low.alt-.18)<1e-7)
    assert.equal(low.phase,'hover')
    orbital.guide()
    low.landBelow()
    for(const f of [orbital,low]){
      for(let i=0;i<1400&&f.guided;i++)f.step(1/60)
      assert.equal(f.phase,'landed')
      assert.equal(f.body,moon)
      assert.ok(len(sub(f.normal,site))<1e-8)
      if(lon===-75)assert.ok(dot(f.forward,norm(sub(earth.pos,f.pos)))>.9)
      f.takeOff()
      f.step(1/60)
      assert.equal(f.phase,'hover')
      assert.ok(f.alt>0)
    }
  }
})
