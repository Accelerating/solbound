import test from 'node:test'
import assert from 'node:assert/strict'
import {
  Flight,bodies,outerMoons,satelliteSite,gravityAt,approachRadius,orbitRadius,withinApproach,
  add,sub,scale,norm,len,dot
} from '../src/flight.js'
import {worldVector,localVector} from '../src/ephemeris.js'
import {calderas,ioFrame} from '../src/io.js'
import {terrainSampler,satelliteTiles,satelliteWidths,satelliteCoords} from '../src/terrain.js'

test('Each outer moon has a near side, a hidden far side and a view of its primary at the landing site',()=>{
  for(const moon of outerMoons){
    const primary=bodies[moon.primary]
    const facing=norm(sub(primary.pos,moon.pos))
    assert.ok(dot(facing,satelliteSite(moon,0,0))>.999999)
    assert.ok(dot(facing,satelliteSite(moon,0,180))<-.999999)
    assert.equal(satelliteSite(moon,91,0),null)
    const f=Flight.trial(moon,true)
    const parent=sub(primary.pos,f.pos)
    assert.ok(dot(norm(parent),f.forward)>.92)
    assert.ok(Math.asin(primary.r/len(parent))>(moon.primary===5?.68:.24))
    for(const [lat,lon] of [[-90,0],[90,0],[0,180],[0,-180],[32,49]]){
      const site=satelliteSite(moon,lat,lon)
      const orbit=Flight.mapOrbit(moon,true,site)
      assert.ok(len(sub(orbit.aimSite,site))<1e-8)
      assert.ok(Math.abs(dot(orbit.up,orbit.forward))<1e-9)
      const low=Flight.trial(moon,true,site,moon)
      assert.ok(len(sub(low.normal,site))<1e-8)
      assert.ok(Math.abs(low.alt-.18)<1e-7)
    }
  }
})

test('Moon gravity dominates near the surface and joins the giant field continuously',()=>{
  for(const moon of outerMoons){
    const n=moon.axes[2]
    const point=d=>add(moon.pos,scale(n,d))
    const local=gravityAt(point(moon.r))
    assert.ok(len(sub(local,scale(n,-moon.mu/moon.r**2)))<1e-10)
    assert.equal(withinApproach(point(moon.r),bodies[moon.primary]),false)
    for(const ratio of [1.04,1.44]){
      const r=approachRadius(moon)*ratio
      assert.ok(len(sub(gravityAt(point(r+.001)),gravityAt(point(r-.001))))<1e-7)
    }
    assert.ok(dot(n,gravityAt(point(approachRadius(moon)*1.45)))>0)
  }
})

test('Satellite passes deliver the ship to the landmark at 30, 60 and 120 Hz with signed relief',()=>{
  for(const moon of outerMoons)for(const hz of [30,60,120]){
    const f=Flight.satelliteApproach(moon)
    const h=moon.id===10?-.34:.13
    for(let i=0;i<hz*25&&f.guided;i++){
      if(f.nearGround&&!f.hasTerrain)f.bindTerrain(moon,()=>h)
      f.step(1/hz)
      assert.equal(f.body,moon)
    }
    assert.equal(f.phase,'landed')
    assert.equal(f.satellitePass,false)
    assert.ok(Math.abs(f.time-22.45)<.08)
    assert.ok(dot(f.normal,moon.landscape[2])>.9999999)
    assert.ok(dot(f.forward,moon.landscape[1])>.99)
    assert.ok(Math.abs(len(sub(f.pos,moon.pos))-moon.r-h)<1e-6)
  }
})

test('Moon passes brake toward the landmark without tracking every ridge or pausing at 6 km',()=>{
  for(const moon of outerMoons)for(const hz of [30,60,120]){
    const f=Flight.satelliteApproach(moon).startClock()
    const [east,along,up]=moon.landscape
    const base=moon.id===10?-.36:.3
    let lastRadius=Infinity,lastDistance=Infinity,closing=Infinity
    for(let i=0;i<18*hz;i++){
      if(f.nearGround&&!f.hasTerrain){
        // Cross alternating valleys and ridges that are not at the site.
        f.bindTerrain(f.body,n=>base+.14*(1-Math.cos(dot(n,along)*moon.r*3)))
      }
      f.step(1/hz)
      const n=localVector(f.body,f.normal)
      const radius=len(sub(f.pos,f.body.pos))
      const distance=moon.r*Math.atan2(Math.hypot(dot(n,east),dot(n,along)),dot(n,up))
      const sink=(lastRadius-radius)*hz
      assert.ok(sink>0)
      if(f.alt<80){
        assert.ok(distance<1.8*f.alt)
        const speed=(lastDistance-distance)*hz
        assert.ok(speed>=-1e-5&&speed<=closing+1e-5)
        closing=speed
      }
      if(Math.abs(f.time-17)<.08){
        assert.ok(sink>1&&sink<1.25)
        assert.ok(Math.abs(radius-moon.r-base-6+1.1*(f.time-17))<.01)
      }
      lastDistance=distance
      lastRadius=radius
    }
    assert.equal(f.phase,'descent')
    assert.ok(lastDistance<1e-6)
  }
})

test('Looking around preserves the flight path through the handoff to descent and controls release guidance',()=>{
  for(const moon of outerMoons){
    const f=Flight.satelliteApproach(moon)
    const auto=Flight.satelliteApproach(moon)
    for(let i=0;i<18*60;i++){
      if(i===12*60)f.look(.6,-.15)
      f.step(1/60)
      auto.step(1/60)
    }
    assert.equal(f.phase,'descent')
    assert.ok(len(sub(f.pos,auto.pos))<1e-7)
    assert.ok(dot(f.forward,auto.forward)<.99)
    f.guide()
    assert.equal(f.guided,false)
    for(const input of [{thrust:1},{strafe:-1},{lift:1},{brake:true}]){
      const g=Flight.satelliteApproach(moon)
      g.step(1/60,input)
      assert.equal(g.satellitePass,false)
      assert.equal(g.guided,false)
    }
  }
})

test('Launch to the parent planet clears the moon from either hemisphere',()=>{
  for(const moon of outerMoons)for(const lon of [0,180]){
    const parent=bodies[moon.primary]
    const f=Flight.trial(moon,true,satelliteSite(moon,0,lon),moon)
    f.bindTerrain(moon,()=>0)
    f.landBelow()
    for(let i=0;i<600&&f.guided;i++)f.step(1/60)
    assert.equal(f.phase,'landed')
    f.guide(parent)
    for(let i=0;i<2700&&f.guided;i++){
      f.step(1/60)
      assert.ok(len(sub(f.pos,moon.pos))>=moon.r-1e-6)
    }
    assert.equal(f.phase,'free')
    assert.equal(f.body,parent)
    assert.ok(Math.abs(len(sub(f.pos,parent.pos))-orbitRadius(parent))<1e-6)
  }
})

test('Elevation decodes fine relief, allows deep ice valleys and clamps only the liquid surface',()=>{
  const field={width:2,height:2,stride:3,data:new Uint8Array(12)}
  for(const moon of outerMoons){
    const sample=terrainSampler(moon,{field})
    field.data.fill(0)
    for(const normal of [...moon.axes,norm(add(moon.axes[0],moon.axes[1]))]){
      if(moon.id===12)assert.equal(sample(normal),0)
      else assert.ok(sample(normal)<-1)
    }
    field.data.fill(255)
    // Europa's landing site is now a physical trough below the tile.
    // Check the unmodified high end of the decoder on the adjacent plain.
    const [east,,up]=moon.landscape
    const plain=moon.id===10?norm(add(up,scale(east,4/moon.r))):up
    assert.ok(sample(plain)>3)
    if(moon.id===10)assert.ok(Math.abs(sample(plain)-sample(up)-.46)<.00001)
  }
})

test('Europa’s rift crosses tile boundaries with an unbroken floor and two raised banks',()=>{
  const b=bodies[10],[east,along,up]=b.landscape
  const field={width:1,height:1,stride:3,data:new Uint8Array([64,0,128])}
  const sample=terrainSampler(b,{field})
  const at=(x,y)=>sample(add(scale(up,Math.sqrt(1-(x*x+y*y)/b.r**2)),
    add(scale(east,x/b.r),scale(along,y/b.r))))
  // Follow the orbital stripe in kilometres on a constant background.
  for(const [x,y] of [[26.79,-144],[15.78,-72],[2.07,-15],[0,0],[-2.03,15],[-8.02,36],[-14.77,72],[-22.81,144]]){
    assert.ok(at(x,y)<-.45)
    assert.ok(at(x-.87,y)>.05&&at(x+.87,y)>.05)
  }
  assert.ok(at(0,72)>-.01&&at(0,-72)>-.01)
  // The other two faults also carve the ice, even away from the approach.
  assert.ok(at(34.05,0)<-.45&&at(-10.49,-72)<-.45)
})

test('Europa’s central cut matches the full fracture profile across the 2.5 km boundary',()=>{
  const b=bodies[10],[east,along,up]=b.landscape
  const field={width:1,height:1,stride:3,data:new Uint8Array([64,0,128])}
  const sample=terrainSampler(b,{field})
  // Compare against all three profiles without any local culling.
  function profile(x,y,z){
    const fault=(s,a,period,width)=>{
      const bend=s+9.4*Math.sin(.013*a)-1.3*Math.sin(.088*a)
      return Math.abs(bend-period*Math.round(bend/period)-.17*Math.sin(.9*a)-.045*Math.sin(3.1*a))
        /(width*(1+.19*Math.sin(.36*a)))
    }
    const d=Math.min(fault(x+.11*y+.29*z,y,543,1),fault(y-.19*x-.54*z+6,x,367,.82),
      fault(.79*x-.62*y+.43*z-28,.62*x+.79*y,231,.69))
    if(d>=2)return 0
    const a=Math.min(1,Math.max(0,(d-.146)/(.82-.146)))
    const bell=x=>Math.exp(-x*x)
    return .109*bell((d-.82)*4.1)+.042*bell((d-1.13)*7)-.46*(1-a*a*(3-2*a))
  }
  const crust=sample(up)-profile(0,0,0)
  for(const distance of [.01,.82,1.13,2.49999,2.50001,3,6,28]){
    for(let i=0;i<96;i++){
      const arc=2*Math.asin(distance/(2*b.r)),a=i*Math.PI/48
      const direction=add(scale(east,Math.cos(a)),scale(along,Math.sin(a)))
      const n=add(scale(up,Math.cos(arc)),scale(direction,Math.sin(arc)))
      const expected=profile(b.r*Math.sin(arc)*Math.cos(a),b.r*Math.sin(arc)*Math.sin(a),b.r*(Math.cos(arc)-1))
      assert.ok(Math.abs(sample(n)-crust-expected)<1e-8)
    }
  }
})

test('Orbital markings and the near field agree on the landing site after rotation',()=>{
  for(const moon of outerMoons){
    const f=Flight.satelliteApproach(moon).startClock()
    for(const seconds of [0,86400,1234567]){
      f.clock.at(seconds)
      const body=f.world[moon.id],parent=f.world[moon.primary]
      const axes=moon.landscape.map(v=>localVector(parent,worldVector(body,v)))
      for(const [x,y] of [[0,0],[-3,8],[-1.52,5],[37,-43]]){
        const q=[x/moon.r,y/moon.r,Math.sqrt(1-(x*x+y*y)/moon.r**2)]
        const n=moon.landscape.reduce((sum,axis,i)=>add(sum,scale(axis,q[i])),[0,0,0])
        const ray=localVector(parent,worldVector(body,n))
        const orbit=axes.map(axis=>dot(axis,ray))
        assert.ok(len(sub(orbit,satelliteCoords(moon,n)))<1e-9)
        const tile=satelliteTiles(moon,n)
        for(const i of [0,1]){
          const diff=orbit[i]*moon.r*tile[3]+.5-tile[i]
          assert.ok(Math.abs(diff-Math.round(diff))<1e-8)
        }
      }
    }
  }
})

test('Each orbital Io vent enters the local trace in the same place, with no overlapping aprons',()=>{
  const b=bodies[11]
  const {ioVents}=ioFrame()
  assert.equal(ioVents.length,4*calderas.length)
  for(const [i,vent] of calderas.entries()){
    const [x,y,z,r]=vent
    assert.ok(Math.abs(Math.hypot(x,y,z)-b.r)<1e-8)
    const axis=b.landscape.reduce((n,a,k)=>add(n,scale(a,vent[k]/b.r)),[0,0,0])
    const local=ioFrame(axis)
    const at=local.ioVents.slice(0,4*local.ioOrigin[3])
    assert.ok(at.some((v,j)=>j%4===3&&v===ioVents[4*i+3]&&Math.hypot(...at.slice(j-3,j))<1e-6))
    for(let j=0;j<i;j++){
      const [a,c,d,r2]=calderas[j]
      assert.ok(Math.hypot(x-a,y-c,z-d)>Math.max(8,3*r)+Math.max(8,3*r2))
    }
  }
})

test('Both prominent Io calderas have a lower floor and a physical rim at the orbital aim point',()=>{
  const b=bodies[11]
  const field={width:1,height:1,stride:3,data:new Uint8Array([64,0,128])}
  const sample=terrainSampler(b,{field})
  for(const [lat,lon,r] of [[3.16491,-122.8686,17.13],[-2.73116,-132.75369,18.1]]){
    const site=satelliteSite(b,lat,lon)
    const f=Flight.mapOrbit(b,true,site)
    const floor=sample(f.aimSite)
    assert.ok(floor<-.2)
    const rim=satelliteSite(b,lat+1.12*r/b.r*180/Math.PI,lon)
    assert.ok(sample(rim)>floor+.52)
    f.guide()
    for(let i=0;i<5400&&f.guided;i++){
      if(!f.hasTerrain&&f.nearGround)f.bindTerrain(b,sample)
      f.step(1/60)
    }
    assert.equal(f.phase,'landed')
    assert.ok(len(sub(f.normal,site))*b.r<.01)
    assert.ok(Math.abs(len(sub(f.pos,b.pos))-b.r-floor)<.01)
  }
})

test('Io’s guided shield does not repeat with the background elevation tile',()=>{
  const b=bodies[11]
  const field={width:1,height:1,stride:3,data:new Uint8Array([64,0,128])}
  const sample=terrainSampler(b,{field})
  const at=(x,y,side=1)=>{
    const [across,along,up]=b.landscape
    const z=side*Math.sqrt(1-(x*x+y*y)/b.r**2)
    return sample(add(scale(up,z),add(scale(across,x/b.r),scale(along,y/b.r))))
  }
  const plain=at(0,0)
  assert.ok(at(-3,8)>plain+1.4)
  assert.ok(at(-2.2,8)>at(-3,8)+.45)
  for(const repeated of [at(-3,8,-1),at(-3,80),at(69,8),at(-75,8)]){
    assert.ok(Math.abs(repeated-plain)<1e-8)
  }
})

test('Tile origin wraps never move world-space ice grains, waves or lava noise',()=>{
  const b=bodies[12] // Large enough to cross 32 of the widest tiles.
  for(const [layer,frequencies] of [[0,[144,464,1472]],[3,[8,24,32,88]],[4,[32,96,128,288,896]]]){
    const width=satelliteWidths[layer]
    for(const seam of [1,8,16,32]){
      const offset=d=>{
        const x=(seam+d)*width/b.r
        const n=add(scale(b.landscape[0],x),scale(b.landscape[2],Math.sqrt(1-x*x)))
        return satelliteTiles(b,n)[4*layer]-d
      }
      const delta=offset(.001)-offset(-.001)
      for(const k of frequencies){
        const turns=delta*k/256
        assert.ok(Math.abs(turns-Math.round(turns))<1e-7)
      }
    }
  }
})
