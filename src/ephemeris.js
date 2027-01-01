// Staged epoch, circular orbits. Keep the original game's radii, planes and
// distances. Periods in sidereal days (years on the JPL table use 365.25 d).
// https://ssd.jpl.nasa.gov/planets/phys_par.html
// https://ssd.jpl.nasa.gov/sats/elem/
import {add,sub,scale,dot,cross,norm,len,smooth} from './vector.js'

export const day=86400
const common=[0,1,60,600,3600,21600]
const daily=[...common,day/2,day]
const seasonal=[...common,day,30*day]
// Limit rapid light/dark sweeps on fast-rotating surfaces. Reserve
// month-scale sampling for the distant rings and slow inner planets.
export function timeRates(f){
  const id=f.body.id
  return id===1||id===2||id===6&&f.alt>2000?seasonal:daily
}
export const yearDays=[0,.2408467,.61519726,1.0000174,1.8808476,11.862615,29.447498,84.016846,164.79132].map(y=>y*365.25)
export const monthDays=[27.322,3.525463,1.762732,15.945448,1.370218]
// Uranus already has its pole tilted past 90 degrees. Do not reverse it twice.
// Solar differential rotation is simplified to the equatorial period.
export const spinDays=[25,58.6462,-243.018,.99726968,1.02595676,.41354,.44401,.71833,.67125,...monthDays]
export const identity=[[1,0,0],[0,1,0],[0,0,1]]
export const localVector=(b,v)=>b.spin?b.spin.map(axis=>dot(axis,v)):v
export const worldVector=(b,v)=>b.spin?apply(b.spin,v):v
function apply(m,[x,y,z]){
  return [0,1,2].map(i=>m[0][i]*x+m[1][i]*y+m[2][i]*z)
}
function rotation([x,y,z],radians){
  const c=Math.cos(radians),s=Math.sin(radians),k=1-c
  return [[c+k*x*x,k*x*y+s*z,k*x*z-s*y],
    [k*x*y-s*z,c+k*y*y,k*y*z+s*x],
    [k*x*z+s*y,k*y*z-s*x,c+k*z*z]]
}
const angle=(days,period)=>(days%period)*(2*Math.PI/period)

// No mutable state is shared by two flights, even if a replay starts while
// the renderer still has references to the old solar system.
export class Ephemeris {
  constructor(epoch,poles,ecliptic){
    this.world=epoch.map(b=>Object.assign(Object.create(b),{pos:b.pos,spin:identity}))
    this.poles=poles
    this.ecliptic=ecliptic
    this.centres=epoch.map(b=>b.primary||(b.id===9?3:0))
    this.offsets=epoch.map((b,i)=>sub(b.pos,epoch[this.centres[i]].pos))
    this.seconds=0
    this.rate=1
  }
  at(seconds){
    this.seconds=seconds
    const days=seconds/day
    // Always solve from the epoch, including for fast-forward. Parent
    // centres precede their moons. The same turn locks the near face.
    const world=this.world
    for(let i=0;i<world.length;i++){
      const b=world[i]
      b.spin=rotation(this.poles[i],angle(days,spinDays[i]))
      if(i===0)continue
      const orbit=i>=9?b.spin:rotation(this.ecliptic,angle(days,yearDays[i]))
      b.pos=add(world[this.centres[i]].pos,apply(orbit,this.offsets[i]))
    }
  }
  // A resting ship follows the local surface. In orbit, the observer
  // shares translation only, so continents and weather can pass beneath it.
  advance(f,seconds,observing){
    if(!seconds)return
    const b=f.body,origin=b.pos,offset=sub(f.pos,origin)
    const attached=!b.fatal&&(f.phase==='landed'||f.phase==='hover'||f.phase==='launch'||
      f.phase==='descent'||f.phase==='free'&&f.alt<180)
    const oldSpin=b.spin,previous=this.seconds
    this.at(previous+seconds)
    if(observing&&!attached){
      // Preserve the observation frame if a moon becomes closer. Hold the
      // last clear pose if its next position would overlap the spacecraft.
      const eye=add(b.pos,offset)
      for(const other of this.world){
        if(other!==b&&len(sub(other.pos,eye))<other.r*1.04+10){
          this.at(previous)
          this.rate=0
          return
        }
      }
    }
    const carry=observing||attached||f.phase==='orbit'||f.phase==='descent'?1:
      1-smooth((len(offset)/b.r-4)/4)
    if(attached){
      const turn=v=>apply(b.spin,oldSpin.map(axis=>dot(axis,v)))
      // Use the stored normal for the last few metres. Repeated subtraction
      // of two heliocentric positions can otherwise walk across a pad.
      const normal=norm(turn(f.normal))
      f.pos=add(b.pos,scale(normal,b.r+f.radialHeight(normal,f.phase==='landed'?0:f.alt)))
      f.normal=normal
      for(const key of ['right','up','forward','driveForward','driveRight','driveUp','drift','guideVelocity',
        'entry','site','requestedSite','tangent','landingTrack','sunsetSite']){
        if(f[key])f[key]=turn(f[key])
      }
      if(f.guideView)for(const key of ['right','up','forward'])f.guideView[key]=turn(f.guideView[key])
    }else if(carry===1)f.pos=add(b.pos,offset)
    else if(carry)f.pos=add(f.pos,scale(sub(b.pos,origin),carry))
    if(f.phase==='route')f.points[f.points.length-1]=f.target.pos
  }
}

// Apparent local solar time at the sub-ship point. Polar day and night
// still have an elevation, but the solar meridian is undefined at the pole.
export function solarReading(f){
  const b=f.body
  if(!b.id)return null
  const axis=f.clock.poles[b.id],light=norm(sub(f.world[0].pos,f.pos))
  const east=cross(axis,f.normal)
  const hourAngle=Math.atan2(-dot(light,east),dot(light,f.normal)-dot(axis,light)*dot(axis,f.normal))
  const minutes=len(east)<1e-7?null:Math.floor(2160+720*hourAngle/Math.PI)%1440
  return {minutes,altitude:Math.asin(Math.max(-1,Math.min(1,dot(light,f.normal))))*180/Math.PI}
}
