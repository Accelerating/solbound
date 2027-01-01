import test from 'node:test'
import assert from 'node:assert/strict'
import {Flight,bodies,siteCoordinates,satelliteSite,moonSite,earthSite,marsSite,saturnSite,uranusSite,neptuneSite} from '../src/flight.js'
import {worldVector} from '../src/ephemeris.js'
import {FlightLog,logLimit} from '../src/journal.js'

function advance(f,log){
  const previous=f.phase
  f.step(1/30)
  log.step(f,previous)
}

test('Log coordinates invert the map even with moving planets and tidally locked moons',()=>{
  const f=new Flight().startClock()
  f.clock.at(957321)
  for(const b of f.world){
    const site=b.primary?((lat,lon)=>satelliteSite(b,lat,lon)):
      ({3:earthSite,4:marsSite,6:saturnSite,7:uranusSite,8:neptuneSite,9:moonSite})[b.id]
    if(!site)continue
    const {lat,lon}=siteCoordinates({body:b,normal:worldVector(b,site(-27.9,169.34))})
    assert.ok(Math.abs(lat+27.9)<1e-6&&Math.abs(lon-169.34)<1e-6,b.en)
  }
})

test('Events are recorded once and do not carry over to a new expedition',()=>{
  const log=new FlightLog()
  const f=Flight.trial(bodies[12]).startClock()
  f.landBelow()
  for(let i=0;i<240;i++)advance(f,log)
  assert.equal(f.phase,'landed')
  const reloaded=new FlightLog()
  for(let i=0;i<60;i++)advance(f,reloaded)
  assert.equal(reloaded.entries.length,0)
  assert.equal(log.entries.length,1)
  assert.equal(log.entries[0].kind,'touchdown')
  assert.equal(log.entries[0].id,12)
  const crash=Flight.trial(bodies[4]).startClock()
  crash.setPhase('impact')
  log.step(crash,'free')
  for(let i=0;i<90;i++)advance(crash,log)
  assert.deepEqual(log.read().map(e=>e.kind),['impact','touchdown'])
})

test('Fatal approaches save one final instrument fix each, including depth at cutoff',()=>{
  const log=new FlightLog()
  const approaches=[Flight.solarApproach,Flight.stormApproach,Flight.ringApproach,Flight.uranusApproach,Flight.neptuneApproach]
  for(const [i,fly] of approaches.entries()){
    const f=fly().startClock()
    for(let j=0;j<30*100&&f.phase!=='dead';j++)advance(f,log)
    assert.equal(f.phase,'dead')
    const [entry]=log.entries
    assert.equal(entry.id,f.body.id)
    assert.equal(entry.kind,'loss')
    assert.equal(entry.depth,f.recording.depth)
    assert.equal(log.entries.length,i+1)
  }
})

test('Only the latest 32 events remain in memory',()=>{
  const log=new FlightLog(),f=Flight.trial(bodies[9])
  f.setPhase('landed')
  for(let i=0;i<40;i++)log.step(f,'descent')
  assert.equal(log.read().length,logLimit)
  assert.equal(logLimit,32)
})
