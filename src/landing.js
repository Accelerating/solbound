import {add,scale,dot,cross,norm,turn,clamp,smooth} from './vector.js'
import {localVector,worldVector} from './ephemeris.js'

// A damped return to the local horizon. Keep the bearing in the rotating
// surface frame. Only the attitude moves, never the contact point.
export class LandingSpring {
  constructor(f,bearing,keepPitch,reduced){
    this.bearing=localVector(f.body,bearing)
    const right=cross(bearing,f.normal)
    this.pitch=Math.asin(clamp(dot(f.forward,f.normal),-1,1))
    this.roll=Math.atan2(dot(f.up,right),dot(f.right,right))
    this.target=keepPitch?this.pitch:0
    this.reduced=reduced
    this.time=0
    // Give very steep and inverted approaches more time to come upright.
    this.duration=1+.55*Math.max(0,Math.abs(this.pitch-this.target)-.7,Math.abs(this.roll)-.7)
  }
  frame(f,t){
    const sky=f.normal
    const levelRight=norm(cross(worldVector(f.body,this.bearing),sky))
    const along=cross(sky,levelRight)
    const decay=this.reduced?(1+4*t)*Math.exp(-4*t):
      Math.exp(-2.28*t)*(Math.cos(2.85*t)+.8*Math.sin(2.85*t))
    const offset=decay*(1-smooth((t-2.4)/.6))
    const pitch=this.target+(this.pitch-this.target)*offset
    const forward=turn(along,sky,pitch)
    const up=turn(turn(sky,along,-pitch),levelRight,this.roll*offset)
    return [forward,up,cross(forward,up)]
  }
  advance(f,dt){
    // Apply the change between spring poses so free look is additive.
    // Evaluating the response at absolute time also avoids frame-rate drift.
    const from=this.frame(f,this.time)
    this.time=Math.min(3,this.time+dt/this.duration)
    const to=this.frame(f,this.time)
    const carry=v=>add(add(scale(to[0],dot(v,from[0])),scale(to[1],dot(v,from[1]))),
      scale(to[2],dot(v,from[2])))
    f.orient(carry(f.forward),carry(f.up))
    return this.time===3
  }
}
