import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies} from '../src/flight.js'
import {sunlightAt,LightMeter} from '../src/light.js'
import {galacticAxes,starCatalogue} from '../src/starfield.js'
import {len,dot,cross,sub,scale} from '../src/vector.js'

test('Galactic frame is orthonormal and wraps around a fixed pole',()=>{
  const [east,pole,core]=galacticAxes
  for(const axis of galacticAxes)assert.ok(Math.abs(len(axis)-1)<1e-12)
  assert.ok(len(sub(cross(east,pole),core))<1e-12)
  for(const axis of [east,core])assert.ok(Math.abs(dot(axis,pole))<1e-12)
})

test('All editions use one repeatable stellar population on the unit sphere',()=>{
  const stars=starCatalogue()
  assert.deepEqual(stars,starCatalogue())
  let plane=0,north=0,south=0,bright=0,faint=0,warm=0,cool=0
  for(let i=0;i<stars.length;i+=6){
    const [x,y,z,intensity,colour,depth]=stars.subarray(i,i+6)
    assert.ok(Math.abs(Math.hypot(x,y,z)-1)<1e-6)
    assert.ok(colour>=0&&colour<=1&&depth>=0&&depth<=1&&intensity>0)
    if(Math.abs(y)<.1)plane++
    if(y>.9)north++
    if(y<-.9)south++
    if(intensity>1)bright++
    if(intensity<.2)faint++
    if(colour>.8)warm++
    if(colour<.2)cool++
  }
  // Equal-area polar caps retain isolated stars without a pole singularity.
  assert.ok(north>400&&south>400&&Math.abs(north-south)<.15*(north+south))
  assert.ok(plane>8*(north+south))
  assert.ok(bright>100&&faint>50*bright)
  assert.ok(warm>1000&&cool>1000)
})

test('The two observing views start fully dark-adapted and allow immediate flight',()=>{
  const [,pole,core]=galacticAxes
  for(const direction of [pole,core]){
    const f=Flight.earthShadow()
    f.orient(direction,direction===core?[0,1,0]:core)
    assert.equal(f.phase,'free')
    assert.equal(f.body,bodies[3])
    assert.equal(sunlightAt(f).light,0)
    assert.ok(new LightMeter().update(f,.625,16/9,0).starlight>.95)
    const start=f.pos
    for(let i=0;i<120;i++)f.step(1/60,{thrust:1})
    assert.ok(dot(sub(f.pos,start),direction)>0)
  }
})

test('Looking through a complete turn preserves the celestial frame and camera orientation',()=>{
  const f=Flight.earthShadow(false)
  const [,pole,core]=galacticAxes
  assert.equal(f.assisted,false)
  for(const direction of [core,pole,scale(core,-1),scale(pole,-1)]){
    f.orient(direction,Math.abs(dot(direction,pole))<.5?pole:core)
    const before=f.view
    for(let i=0;i<360;i++)f.rotate(Math.PI/180,0)
    for(const key in before)assert.ok(len(sub(before[key],f[key]))<1e-10)
  }
})
