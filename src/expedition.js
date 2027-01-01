import {bodies,jupiterAxes,neptuneAxes,uranusAxes,ringPosition,siteCoordinates} from './flight.js'
import {localVector} from './ephemeris.js'
import {dot,sub,norm} from './vector.js'
import {ringDensity} from './rings.js'
import {FlightLog} from './journal.js'

export const destinations=bodies.filter(b=>!b.fatal&&b.id!==3)
const home=3
const point=f=>[f.pos[0],.8*f.pos[2]-.6*f.pos[1]]

// One flight, in memory only. Changing a camera preset starts a new trace
// segment, never a flight leg or an arrival at the new location.
export class Expedition {
  constructor(f,intro=false){
    this.log=new FlightLog()
    this.landings=new Set()
    this.surveys=new Set()
    this.elapsed=this.distance=0
    this.minHull=100
    this.trail=[]
    this.stops=[]
    this.interval=.16
    this.finished=false
    this.join(f)
    this.recommendMoon=intro
    if(intro)this.tell('launchSignal',home,5)
  }
  join(f){
    this.clouds=false
    this.closePass=null
    this.ring=null
    this.signal=null
    this.disconnected=false
    this.reportPending=false
    this.recommendMoon=false
    if(!this.finished)this.sample(f,true)
  }
  tell(key,id,seconds=5){
    this.signal={key,id,until:this.elapsed+seconds}
  }
  get message(){
    return this.signal&&this.elapsed<this.signal.until?this.signal:null
  }
  get perfect(){return this.landings.size===destinations.length}
  sample(f,start=false){
    const p=point(f)
    if(start)p.push(true)
    this.trail.push(p)
    this.nextSample=this.elapsed+this.interval
    if(this.trail.length>1200){
      // Bounded trail even on long flights. Keep breaks at scene changes.
      const smaller=[]
      for(let i=0;i<this.trail.length;i+=2){
        const a=this.trail[i],b=this.trail[i+1]
        smaller.push(b?.[2]?b:a)
      }
      this.trail=smaller
      this.interval*=2
    }
  }
  survey(id){
    this.surveys.add(id)
    this.tell(this.landings.has(id)?'siteSignal':'surveySignal',id)
  }
  observe(f,landed){
    const b=f.body,id=b.id
    if(id===home||this.surveys.has(id))return
    if(id===2&&f.alt>66)this.clouds=true
    if(!b.fatal){
      if(id===9&&f.phase==='landed'&&this.landings.has(id)){
        const earth=norm(sub(f.world[home].pos,f.pos))
        if(dot(earth,f.normal)>0&&dot(earth,f.forward)>.94)this.survey(id)
      }
      if(!landed)return
      if(id===1&&Math.abs(dot(f.normal,norm(sub(f.world[0].pos,f.pos))))<.16)this.survey(id)
      if(id===2&&this.clouds)this.survey(id)
      if(id===4){
        const {lat,lon}=siteCoordinates(f)
        if(Math.abs(lat+10)<5&&Math.abs(lon+69)<20)this.survey(id)
      }
      if(b.primary&&dot(localVector(b,f.normal),b.landscape[2])>=Math.cos(35/b.r))this.survey(id)
      return
    }
    if(id===6){
      // Interpolate the crossing so a fast ship cannot skip the ring plane.
      const p=ringPosition(f.pos,f.world),q=this.ring
      if(q&&q[1]*p[1]<0){
        const k=q[1]/(q[1]-p[1])
        const r=Math.hypot(q[0]+k*(p[0]-q[0]),q[2]+k*(p[2]-q[2]))
        if(ringDensity(r)>.05)this.survey(id)
      }
      if(p[1]!==0)this.ring=p
    }else if(id===7){
      if(f.alt<6000&&dot(f.normal,uranusAxes[1])>.866)this.survey(id)
    }else{
      // The photosphere and storm dives only count after a safe climb.
      const threshold=id===0?8800:1200
      const spot=id===5?jupiterAxes[2]:neptuneAxes[2]
      if(f.alt<threshold&&(id===0||dot(localVector(b,f.normal),spot)>.976)){
        if(this.closePass!==id)this.tell('escapeSignal',id,6)
        this.closePass=id
      }
      if(this.closePass===id&&f.alt>threshold*1.15){
        this.closePass=null
        this.survey(id)
      }
    }
  }
  step(f,previous,dt){
    if(f.phase!==previous||f.recording)this.log.step(f,previous)
    if(this.finished)return
    if(f.observing){
      this.breakTrail=true
      return
    }
    if(this.breakTrail){
      this.join(f)
      this.breakTrail=false
    }
    if(f.locked)return
    this.elapsed+=dt
    if(this.signal?.key==='launchSignal'&&!this.message){
      if(!f.guided)this.tell('firstCourse',null,8)
      else this.signal=null
    }
    this.distance+=f.speed*dt
    this.minHull=Math.min(this.minHull,Math.round(100*(1-f.damage)))
    const landed=f.phase==='landed'&&previous!=='landed'
    if(landed||f.speed>0&&this.elapsed>=this.nextSample)this.sample(f)
    if(f.body.id!==6)this.ring=null
    if(this.closePass!==f.body.id)this.closePass=null
    if(f.body.id!==2)this.clouds=false
    if(landed){
      const id=f.body.id
      this.stops.push({id,point:point(f)})
      if(this.stops.length>64)this.stops.shift()
      if(id===home&&this.landings.size){
        this.finished=this.reportPending=true
        this.signal=null
        return
      }
      if(id!==home&&!this.landings.has(id)){
        this.landings.add(id)
        this.tell('landingSignal',id,7)
      }
    }
    this.observe(f,landed)
    if(this.landings.size)this.recommendMoon=false
    if((previous==='orbit'||previous==='launch')&&f.phase==='free'&&!f.body.fatal){
      if(f.body.id===home&&this.landings.size)this.tell('homeOrbit',home,8)
      else if(f.body.id!==home)this.tell('arrivalSignal',f.body.id,8)
    }
  }
  receive(connected){
    if(this.finished)return
    if(!connected)this.disconnected=true
    else if(this.disconnected){
      this.disconnected=false
      if(this.landings.size&&!this.message)this.tell('reconnectSignal',home)
    }
  }
  reportDue(f){
    if(!this.reportPending)return false
    if(f.phase!=='landed'||f.observing){this.reportPending=false;return false}
    if(f.elapsed<3.1)return false
    this.reportPending=false
    return true
  }
}
