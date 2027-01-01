import {Flight,bodies,earthAxes,earthSite,moonSite,satelliteSite,saturnAxes,add,scale,sub,norm,dot,cross} from './flight.js'
import {day,monthDays,worldVector} from './ephemeris.js'
import {turn} from './vector.js'

// Fixed starts for the time-lapse menu. No camera path or scripted lights:
// after the initial pose, the ordinary ephemeris drives every sightline.
export const watches=[
  ['sunrise',3,600],['night',3,600],['transit',5,3600],['shadow',10,3600],['season',6,30*day],['earthrise',9,21600]
]
export function observe(key,assisted=true){
  const [,id,rate]=watches.find(([name])=>name===key)
  const f=new Flight(assisted).startClock()
  const b=f.target=f.world[id],clock=f.clock
  const face=(n,h,forward,up)=>{
    f.pos=add(b.pos,scale(n,b.r+h))
    f.refresh()
    f.orient(forward,up)
  }
  if(key==='sunrise'){
    // Looking east across the Arabian Sea just before first light.
    clock.at(11.85*3600)
    const n=worldVector(b,earthSite(16.85,58.16))
    const light=norm(sub(f.world[0].pos,b.pos))
    const along=norm(sub(light,scale(n,dot(light,n))))
    face(n,0,turn(along,n,.093),n)
    f.setPhase('landed')
  }else if(key==='night'){
    // Look along the evening terminator, above the lights of eastern Asia.
    clock.at(20.6*3600)
    const n=earthSite(31,92),east=norm(cross(earthAxes[1],n))
    face(n,3850,turn(scale(n,-1),east,-.12),earthAxes[1])
  }else if(key==='transit'){
    // From the sunward side of Jupiter, Io will pass over the cloud belts.
    const io=f.world[11]
    const centre=2*Math.PI*(6*rate)/(day*monthDays[2])
    const n=turn(scale(io.axes[2],-1),scale(io.axes[0],-1),centre)
    face(n,b.r*1.12,scale(n,-1),io.axes[1])
  }else if(key==='shadow'){
    clock.at(monthDays[1]*day*.215)
    const n=worldVector(b,satelliteSite(b,82,0))
    const toward=worldVector(b,b.axes[2])
    const east=worldVector(b,b.axes[0])
    face(n,.18,turn(toward,east,.49),n)
    f.setPhase('hover')
  }else if(key==='earthrise'){
    // Lunar libration is omitted. Earth turns and changes phase at
    // essentially fixed elevation above the near-side horizon.
    const n=moonSite(-12,74)
    const earth=norm(sub(f.world[3].pos,b.pos))
    face(n,.18,earth,n)
    f.setPhase('hover')
  }else{
    // Look from below the ring plane as the Sun crosses it southwards.
    clock.at(2080*day)
    const [x,pole,z]=saturnAxes
    const axis=turn(turn(x,z,.86),pole,-.38)
    face(axis,b.r*2.95,scale(axis,-1),scale(pole,-1))
  }
  f.setRate(rate)
  return f
}
