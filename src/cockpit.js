import {add,sub,scale,dot,cross,norm,len,clamp,smooth,perpendicular} from './vector.js'

import {localVector} from './ephemeris.js'

// A visual response only. The centre ray, navigation and actual velocity
// remain under the flight controller even during a sharp turn or a flare.
export class Cockpit {
  update(f,dt,lamp=true,reduced=false){
    const fresh=this.flight!==f||this.body!==f.body
    const seconds=Math.max(0,Math.min(.25,dt))
    const ease=(v,target,tau)=>fresh?target:v+(target-v)*(1-Math.exp(-seconds/tau))
    const ground=!f.body.fatal&&f.alt<1
    const local=v=>localVector(f.body,v)
    const up=local(f.normal),pos=local(sub(f.pos,f.body.pos))
    // A freely turned head steers the lamp, but the hull stays on its
    // previous bearing until the pilot steers or a guided manoeuvre starts.
    if(fresh||!this.ground)this.heading=null
    const axis=f.guided?local((f.guideView||f).forward):f.driveForward?local(f.driveForward):this.heading||local(f.forward)
    const tangent=sub(axis,scale(up,dot(axis,up)))
    this.heading=len(tangent)>.01?norm(tangent):perpendicular(up)
    const right=cross(this.heading,up)
    const running=ground&&!f.locked&&f.phase!=='landed'
    const launch=running&&(f.rising||f.launchTime>0||f.phase==='launch'||this.phase==='landed')
    const descent=running&&f.phase==='descent'&&!f.holdReason
    const rate=Math.abs(f.verticalSpeed)*1000
    const height=f.alt*1000
    const thrust=running?(launch?1:descent?.79:.21+.68*smooth(rate/8)+.11*f.power):0
    const force=thrust*(1-smooth((height-2)/36))
    const vacuum=f.body.id===1||f.body.id===9||f.body.primary&&f.body.id!==12
    this.jet=ease(this.jet,force,force>.1?.095:.07)
    this.wash=ease(this.wash,force,force>this.wash?.17:vacuum?.27:.68)
    this.lamp=ease(this.lamp,lamp?1:0,.058)
    const move=!fresh&&running&&seconds>0?scale(sub(pos,this.pos),1000/seconds):[0,0,0]
    const drift=axis=>clamp(dot(move,axis),-60,60)
    this.x=ease(this.x,drift(right),.2)
    this.z=ease(this.z,drift(this.heading),.2)

    const limit=f.speedLimit(false)
    const responsive=!fresh&&!reduced&&!f.observing&&!f.locked&&!f.guided&&seconds>0
    const yaw=responsive?dot(f.forward,this.right)/seconds:0
    const pitch=responsive?dot(f.forward,this.up)/seconds:0
    const push=responsive?clamp((f.forwardSpeed-this.speed)/(limit*seconds),-1,1):0
    const lift=responsive?clamp((f.verticalSpeed-this.lift)/(.04*seconds),-1,1):0
    this.lean=reduced?0:ease(this.lean,clamp(-.007*yaw,-.016,.016),.112)
    this.heave=reduced?0:ease(this.heave,clamp(-.007*pitch+.008*lift,-.016,.016),.124)
    this.recoil=reduced?0:ease(this.recoil,.013*push,.14)
    // Strut compression is felt through the seat, never the terrain or aim.
    const age=f.touchdown?f.time-f.touchdown.at:Infinity
    const compression=!reduced&&!f.locked&&age<1?
      (.004+.022*f.touchdown.strength)*Math.sin(age*16)*Math.exp(-6*age):0
    this.flight=f;this.body=f.body;this.phase=f.phase
    this.right=f.right;this.up=f.up;this.pos=pos
    this.speed=f.forwardSpeed;this.lift=f.verticalSpeed;this.ground=ground
    return {
      frame:[...right,...up,...this.heading],
      engines:[this.jet,this.wash,this.x,this.z],
      lamp:f.locked?0:this.lamp,
      seat:[this.lean,this.heave+compression,this.recoil]
    }
  }
}

// Transform camera rays into a frame whose positive Z is the flight path.
// Carry its transverse axis through turns so freelook and roll only change
// the projection of the same streaks.
export class SpeedLines {
  update(f,view){
    if(!(f.speed>9000)||f.locked)return {warp:0}
    const motion=f.guided?f.guideVelocity:
      f.driveForward?add(f.cruiseVelocity(),f.drift):f.drift
    if(!motion||!len(motion))return {warp:0}
    const dir=norm(motion)
    const axis=this.flight===f&&this.axis
    const projected=axis&&sub(axis,scale(dir,dot(axis,dir)))
    this.axis=projected&&len(projected)>.001?norm(projected):perpendicular(dir)
    this.flight=f
    const up=cross(this.axis,dir)
    return {
      warp:clamp(f.speed/900000),
      streakFrame:view.flatMap(v=>[dot(v,this.axis),dot(v,up),dot(v,dir)])
    }
  }
}
