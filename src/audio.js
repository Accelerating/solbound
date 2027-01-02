import {failure,separation,breachAt} from './failure.js'
import {ringPosition,smooth} from './flight.js'
import {ringDensity} from './rings.js'
import {cabinLevels,HullStress} from './acoustics.js'

// Synthesise only sounds conducted through the hull and cockpit electronics.
let ctx,master,starboard,motor,wind,low,filter,nextAlarm=0,nextChip=0
let hull,resonance,lastStrike=0,lastImpact=-1,previousFlight,noiseBuffer
let receiver,vent,fanFilter,electronics,mount,stress,lastLoad,heard
export function initAudio(){
  if(ctx){if(ctx.state==='suspended')ctx.resume();return}
  if(!window.AudioContext)return
  ctx=new AudioContext()
  master=ctx.createGain();master.gain.value=0
  master.connect(ctx.destination)
  starboard=ctx.createStereoPanner()
  starboard.pan.value=.69
  starboard.connect(master)
  const gain=()=>{
    const g=ctx.createGain()
    g.gain.value=0;g.connect(master)
    return g
  }
  motor=gain();wind=gain();vent=gain();receiver=gain();electronics=gain()
  low=ctx.createOscillator();low.frequency.value=42;low.connect(motor);low.start()
  const overtone=ctx.createOscillator()
  overtone.frequency.value=43.25;overtone.connect(motor);overtone.start()
  mount=ctx.createOscillator()
  mount.frequency.value=89;mount.connect(motor);mount.start()
  const inverter=ctx.createOscillator()
  inverter.frequency.value=196;inverter.connect(electronics);inverter.start()
  const buffer=ctx.createBuffer(1,ctx.sampleRate*5,ctx.sampleRate)
  noiseBuffer=buffer
  const samples=buffer.getChannelData(0)
  for(let i=0;i<samples.length;i++)samples[i]=Math.random()*2-1
  const noise=ctx.createBufferSource()
  noise.buffer=buffer;noise.loop=true
  filter=ctx.createBiquadFilter()
  filter.type='lowpass';filter.frequency.value=180
  noise.connect(filter);filter.connect(wind);noise.start()
  fanFilter=ctx.createBiquadFilter()
  fanFilter.type='bandpass';fanFilter.Q.value=1.25
  noise.connect(fanFilter);fanFilter.connect(vent)
  // A narrow, moving band of the same noise resonates in the hull.
  hull=gain()
  resonance=ctx.createBiquadFilter()
  resonance.type='bandpass';resonance.Q.value=14
  noise.connect(resonance);resonance.connect(hull)
}
export function beep(hz=740,duration=.08,loudness=.11,end=hz*.92,bus=master,delay=0){
  if(!ctx)return
  const osc=ctx.createOscillator(),env=ctx.createGain(),t=ctx.currentTime+delay
  osc.frequency.setValueAtTime(hz,t)
  osc.frequency.exponentialRampToValueAtTime(end,t+duration)
  env.gain.setValueAtTime(0,t)
  env.gain.linearRampToValueAtTime(loudness,t+.006)
  env.gain.exponentialRampToValueAtTime(.0001,t+duration)
  osc.connect(env);env.connect(bus)
  osc.start(t);osc.stop(t+duration+.01)
}
// Short noise envelopes use the same white-noise buffer as the continuous
// wind. The centre frequency falls as the metal loses its tension.
function burst(hz,seconds,level,end=hz*.17,bus=master,delay=0){
  const t=ctx.currentTime+delay
  const source=ctx.createBufferSource(),band=ctx.createBiquadFilter(),gain=ctx.createGain()
  source.buffer=noiseBuffer
  band.type='bandpass'
  band.Q.value=.83
  band.frequency.setValueAtTime(hz,t)
  band.frequency.exponentialRampToValueAtTime(end,t+seconds)
  gain.gain.setValueAtTime(.0001,t)
  gain.gain.linearRampToValueAtTime(level,t+.005)
  gain.gain.exponentialRampToValueAtTime(.0001,t+seconds)
  source.connect(band);band.connect(gain);gain.connect(bus)
  source.start(t,Math.random()*3);source.stop(t+seconds+.03)
}
// Gear compression, then the quieter knock of the struts taking the load.
export function landingSound(strength){
  if(!ctx)return
  const weight=.22+.78*strength
  burst(390,.24,.45*weight,69)
  beep(96,.44,.25*weight,35)
  beep(151,.27,.065*weight,81,master,.11)
  burst(970,.15,.11*weight,220,master,.13)
}
// Short, uneven fragments of carrier through a noisy squelch. At great
// distances only part of a packet survives. No sampled voices or music.
function packet(kind,strength){
  if(kind==='send'){
    burst(1740,.09,.10,780,receiver)
    beep(838,.16,.061,854,receiver,.02)
    return
  }
  if(kind==='acquired'){
    burst(1280,.34,.10,2340,receiver)
    return
  }
  const weak=1-strength,level=kind==='reply'?.1:.061
  burst(2450,.53,.09+.17*weak,1330,receiver)
  for(let i=0;i<6;i++){
    const t=.054+i*.106+Math.random()*.03
    if(i&&Math.random()<weak*.56)continue
    const hz=970+Math.random()*weak*290+(i%2)*415
    beep(hz,.048+Math.random()*.086,level*(.25+.75*strength),hz*(1-.13*weak),receiver,t)
    if(weak>.31)burst(3040,.082,.16*weak,1020,receiver,t+.012)
  }
  burst(1360,.17,.087+weak*.075,427,receiver,.74)
}
function cabin(f,t,ramp,radio,volume){
  const {burn,fan,circuits,loss}=cabinLevels(f)
  ramp(motor.gain,.076*burn)
  ramp(low.frequency,37+26*burn)
  ramp(mount.frequency,85+45*burn+1.3*Math.sin(t*2.7))
  ramp(vent.gain,.068*fan*(.94+.06*Math.cos(t*.8)))
  ramp(fanFilter.frequency,350+210*fan+23*Math.sin(t*.52))
  ramp(electronics.gain,(.0013+.003*burn)*circuits)
  const listening=radio?.connected&&volume>0
  receiver.gain.setTargetAtTime(listening?volume:0,t,listening?.009:.004)
  if(radio?.event!==heard){
    heard=radio?.event
    if(listening&&heard&&radio.time-heard.at<.4)packet(heard.kind,radio.link.strength)
  }
  if(f.locked){
    if(t>nextAlarm&&loss<.52){
      beep(680-230*loss,.19,.080,522-410*loss)
      nextAlarm=t+1.24-loss
    }
    return
  }
  if(t-lastLoad>=.23){
    const bend=stress.update(f,burn,Math.min(.4,t-lastLoad))
    lastLoad=t
    if(bend){
      const hz=119+Math.random()*94
      const level=Math.abs(bend)
      burst(1260,.15,.107*level,240)
      beep(hz,.83,.044*level,hz*(bend>0?1.12:.72))
      beep(hz*2.43,.34,.022*level,hz*1.81,master,.078)
    }
  }
}
function impact(id,index){
  if(id===0){
    // Brittle tile snaps give way to a venting line and a buckling frame.
    burst([4600,3300,1220,410][index],[.13,.21,.82,.53][index],.29)
    beep(332-index*61,.21+.08*index,.061+.028*index,86-17*index)
  }else if(id===5){
    if(index===3){
      burst(1780,.22,1.08,62)
      beep(158,.31,.52,23)
      burst(342,.47,.72,33,master,.058)
    }else{
      // Each joint slips, rings, then unloads into a lower resonance.
      const hz=[238,162,112][index]
      burst(1840,.16,.32,310)
      beep(hz,.69+.28*index,.113,hz*.42)
      burst(512,.81+.33*index,.49,66,master,.071)
      beep(hz*2.38,.35,.046,hz*1.56,master,.12+.07*index)
      if(index===2)burst(2980,.094,.23,620,master,.38)
    }
  }else if(id===6){
    // Port strut, retaining pins, release collar, then the telemetry relay.
    if(index===3){
      burst(1450,.094,.19)
      beep(317,.16,.046,113)
    }else{
      const release=index===2
      burst(2160,release?.78:.23,release?.78:.38)
      beep([174,273,98][index],release?.63:.31,release?.31:.14,26)
      burst(890,.18,.31,180,master,.073)
    }
  }else if(id===7){
    // A brief relay click, then the two supports and the pressure shell.
    if(index===0){
      burst(1370,.098,.16,510)
      beep(144,.26,.049,45)
    }else{
      const load=[0,.24,.41,.69][index]
      burst(316,.43,load,61)
      beep(128-index*18,.54,.27*load,27)
      burst(2630,.118,.38*load,435,master,.068)
    }
  }else{
    // Short glass pings, propagation through the laminate, then the seal tears.
    if(index<3){
      const hz=[4360,3570,2880][index]
      burst(hz,.13,.44+.12*index,890,starboard)
      beep(hz*.47,.19,.073,hz*.37,starboard)
      if(index===2){
        for(const delay of [.049,.132,.27,.43,.71]){
          burst(3920-1900*delay,.15,.29,710,starboard,delay)
        }
      }
    }else{
      burst(5180,.54,.97,540,starboard)
      beep(252,.33,.19,47,starboard)
      burst(1190,.92,.62,328,master,.086)
    }
  }
}
function fallingAudio(f,ramp,t){
  const {id,progress:p,index}=failure(f)
  const [strike,,pulse]=f.discharge
  if(index>lastImpact)impact(id,index)
  lastImpact=index
  let level,cutoff,metal,frequency
  if(id===0){
    const venting=smooth((p-.29)/.23)*(1-smooth((p-.7)/.28))
    level=.18+.51*venting
    cutoff=710+3010*venting+180*Math.sin(f.time*7.3)
    metal=(.42+.18*Math.sin(f.time*11.2))*(1-smooth((p-.85)/.14))
    frequency=243-179*p
    if(t>nextChip){
      burst(2700,.12,.17*(1-p))
      nextChip=t+.08+Math.random()*.31
    }
  }else if(id===5){
    const tremor=.5+.5*Math.cos(f.time*5.07+Math.sin(f.time*2.3))
    const hush=smooth((p-.57)/.24)
    level=(.48-.28*p)*(1-hush)+.19*pulse
    cutoff=340+180*tremor+610*pulse-210*hush
    metal=(.35+.26*tremor+.31*pulse)*(1-.81*hush)
    frequency=111-59*p+16*tremor
    if(strike>lastStrike&&pulse>.02){
      const force=Math.sqrt(pulse)
      const delay=.07+.21*(1-force)
      beep(68,1.36,.24*force,25,master,delay)
      burst(263,.98,.69*force,55,master,delay)
    }
  }else if(id===6){
    const attached=1-smooth((p-separation)/.064)
    level=.053+attached*(.58+.23*Math.sin(f.time*2.6))
    cutoff=206+attached*(830+442*Math.cos(f.time*1.34))
    metal=.172+attached*.69
    frequency=61+attached*(45+28*Math.sin(f.time*8))
  }else if(id===7){
    const fading=1-smooth(p/.46)
    level=.29*fading
    cutoff=92+fading*208
    metal=.32*fading
    frequency=52+16*fading
  }else{
    const jet=smooth((p-breachAt)/.084)
    level=.46+.23*f.gust+.24*jet
    cutoff=940+590*f.gust+2040*jet+141*Math.cos(t*9.12)
    metal=.45+.42*p
    frequency=116+74*Math.sin(t*4.315)
    if(t>nextChip&&p>=breachAt&&p<.85){
      burst(1710+Math.random()*2800,.077,.21,880,starboard)
      nextChip=t+.046+Math.random()*.104
    }
  }
  lastStrike=strike
  ramp(wind.gain,level);ramp(filter.frequency,cutoff)
  ramp(hull.gain,metal);ramp(resonance.frequency,frequency)
}
export function sound(f,vol,radio,radioVolume=1){
  if(!ctx)return
  const t=ctx.currentTime
  const ramp=(param,v)=>param.setTargetAtTime(v,t,.07)
  if(f!==previousFlight){
    previousFlight=f
    lastImpact=-1;lastStrike=nextAlarm=nextChip=0
    stress=new HullStress()
    lastLoad=t-.3
    heard=null
  }
  if(f.phase==='dead')vol=0
  master.gain.setTargetAtTime(vol,t,vol?.07:.012)
  if(!vol){
    if(radio)heard=radio.event
    for(const bus of [motor,wind,hull,receiver,vent,electronics])bus.gain.setTargetAtTime(0,t,.012)
    return
  }
  cabin(f,t,ramp,radio,radioVolume)
  if(f.phase==='fall')return fallingAudio(f,ramp,t)
  if(f.body.id===6&&f.local){
    const [x,y,z]=ringPosition(f.pos,f.world)
    if(Math.abs(y)<1.6&&f.speed>.012&&t>nextChip){
      // Only the short vibrations of grains hitting the hull reach the pilot.
      const dust=ringDensity(Math.hypot(x,z))*(1-smooth(Math.abs(y)/1.6))
      if(dust>.02){
        const size=Math.random()**3
        beep(1750-1240*size,.034+.108*size,dust*(.04+.088*size),270-165*size)
        if(size>.55)beep(184,.17,dust*size*.12,62)
        nextChip=t+(.042+Math.random()*.17)/dust
      }
    }
  }
  if(f.deepAtmosphere&&f.alt<500){
    const fraction=Math.min(1,Math.max(0,1-f.alt/500))
    const entry=fraction*fraction*(3-2*fraction)
    const polar=f.body.id===7
    const gust=f.gust
    const strain=.52+.32*Math.sin(f.time*4.6)+.14*Math.cos(f.time*10)
    // High hiss dies away under the polar haze. Let the damped resonance
    // of the cockpit and individual creaks survive into the quiet gaps.
    const hush=polar?smooth((180-f.alt)/175):0
    const windLevel=(.14+f.power*.41)*(1-entry)+entry*.87+.22*gust
    const cutoff=(110+270*f.power)*(1-entry)+entry*(720+126*strain+gust*990)
    ramp(wind.gain,windLevel*(1-.64*hush))
    ramp(filter.frequency,cutoff*(1-.62*hush))
    ramp(hull.gain,entry*(.2+.41*strain+.33*gust))
    ramp(resonance.frequency,(polar?88:f.body.id===6?104:123)+strain*35+gust*157)
    return
  }
  ramp(hull.gain,0)
  // A damaged but parked ship should not sound like a continuous crash.
  const damage=f.locked?f.damage:0
  const top=({2:145,3:125,4:90,12:450})[f.body.id]||0
  const flow=top?smooth(1-f.alt/top)*smooth(f.speed/.21):0
  ramp(wind.gain,flow*(.17+f.power*.42)+damage+.13*f.heat)
  ramp(filter.frequency,110+270*f.power+330*f.heat+480*damage)
}
