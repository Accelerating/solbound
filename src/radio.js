import {sub,dot,len,scale,smooth} from './vector.js'
import {saturnEquator} from './flight.js'
import {saturnStretch} from './light.js'
import {powerLoss} from './failure.js'

const lightSpeed=299792.458 // km/s, using the same compressed distances as navigation
const stationTurnaround=.65

// A network on the facing side of Earth. Test the finite segment to the
// surface, not the view ray, so turning the camera never breaks reception.
export function earthLink(f){
  const earth=f.world[3],delta=sub(earth.pos,f.pos)
  const distance=f.body===earth?f.alt:Math.max(0,len(delta)-earth.r)
  const delay=distance/lightSpeed
  const wear=powerLoss(f)
  const offline=wear>=.30
  let strength=1/(1+distance/4200000)
  strength*=1-.72*f.overload
  strength*=1-smooth(wear/.30)
  if(!distance||offline)return {distance,delay,strength,offline,blocker:null}
  const ray=scale(delta,1/len(delta))
  let blocker=null,first=distance,clear=1
  for(const body of f.world){
    if(body===earth)continue
    let v=sub(body.pos,f.pos),d=ray,r=body.r
    if(body.id===6){
      v=saturnStretch(v)
      d=saturnStretch(d)
      r=saturnEquator
    }
    const along=dot(v,d)/dot(d,d)
    if(along<=0||along>=first+r)continue
    // The antenna sits just above local ground, including below the datum.
    if(body===f.body)r=Math.min(r,len(v)-.003)
    const offset=len(sub(v,scale(d,along)))
    if(offset<r){
      const hit=along-Math.sqrt((r*r-offset*offset)/dot(d,d))
      if(hit<first){first=hit;blocker=body}
    }else if(along<distance){
      // Gradual fading over a narrow grazing path. Nearby terrain must
      // not attenuate a ray directed upwards from the pad.
      clear=Math.min(clear,smooth((offset-r)/Math.max(.01,Math.min(r*.012,along*.003))))
    }
  }
  return {distance,delay,strength:blocker?0:strength*clear,blocker,offline}
}

// Packet deadlines use active cockpit seconds, independent of orbital
// time lapse, audio permission, the HUD and the user's wall clock.
export class Radio {
  constructor(f,random=Math.random){
    this.random=random
    this.link=earthLink(f)
    this.time=0
    this.next=6+random()*3
    this.due=null
    this.event=null
    this.lastHeard=null
  }
  get connected(){return !this.link.offline&&!this.link.blocker}
  get remaining(){return this.due===null?0:Math.max(0,this.due-this.time)}
  get roundTrip(){return 2*this.link.delay+stationTurnaround}
  get message(){return this.event&&this.time<this.event.until?this.event.kind:null}
  emit(kind){
    this.event={kind,at:this.time,until:this.time+2.8}
    if(kind==='reply'||kind==='beacon')this.lastHeard=this.time
  }
  ping(){
    if(!this.connected||this.due!==null)return false
    this.due=this.time+this.roundTrip
    this.emit('send')
    return true
  }
  update(f,dt){
    const wasConnected=this.connected
    this.time+=dt
    this.link=earthLink(f)
    if(!this.connected){
      this.due=null
      if(wasConnected)this.emit('silence')
    }else if(!wasConnected){
      this.emit('acquired')
      this.next=this.time+4+this.random()*4
    }else if(this.due!==null){
      if(this.time>=this.due){
        this.due=null
        this.emit('reply')
        this.next=this.time+30+this.random()*24
      }
    }else if(this.time>=this.next&&!f.locked){
      this.emit('beacon')
      this.next=this.time+28+this.random()*26+(1-this.link.strength)*28
    }
  }
}
