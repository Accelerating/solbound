import {smooth,clamp,len,sub} from './vector.js'
import {sunlightAt} from './light.js'
import {powerLoss} from './failure.js'

// Mixer controls are kept independent of AudioContext and the display.
// Thrust, including a brief launch or braking burn, excites the engine
// mounts. High inertial speed on its own does not keep the engine running.
export function cabinLevels(f){
  const loss=powerLoss(f)
  let burn=0
  if(!f.locked&&!f.observing&&f.phase!=='landed'){
    const running=f.guided||f.burning||f.rising||f.launchTime>0
    if(running)burn=Math.max(f.rising?.53:.2,Math.sqrt(f.power))
    else if(f.stabilized&&f.local)burn=f.phase==='hover'?.1:.044
    burn*=f.engineAuthority
  }
  const fan=(.18+.82*smooth(burn*2)+.82*f.heat)*(1-smooth((loss-.34)/.44))
  const circuits=1-smooth((loss-.51)/.47)
  return {burn,fan,circuits,loss}
}

// Accumulate stress rather than playing creaks on a timer. An eclipse,
// a hot approach or cooling off after a burn can each flex the hull.
export class HullStress {
  constructor(random=Math.random){
    this.random=random
    this.stress=0
    this.threshold=.09+random()*.09
  }
  update(f,burn,dt){
    const sun=8000000/len(sub(f.world[0].pos,f.pos))
    const load=.57*clamp(sun*.76)*sunlightAt(f).light+.71*f.heat+.3*burn
    if(this.temperature===undefined)this.temperature=load
    const delta=(load-this.temperature)*(1-Math.exp(-dt/4.5))
    this.temperature+=delta
    this.stress+=Math.abs(delta)
    if(this.stress<this.threshold)return 0
    this.stress=0
    this.threshold=.12+this.random()*.22
    return Math.sign(delta)*(.32+.68*clamp(Math.abs(delta)*20))
  }
}
