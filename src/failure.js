import {t} from './i18n.js'

// Each recorder stops when its instrument bus loses power. The physical
// plunge continues independently until the hull fails.
const scenarios={
  0:{cause:'solarLoss',cut:.7,
    stages:['heatShield','coolant','glass','melting'],
    at:[.23,.49,.84],impacts:[.14,.32,.57,.83]},
  5:{cause:'implosion',cut:.941,
    stages:['stormEye','beam','buckle','implosion'],
    at:[.34,.67,.966],impacts:[.33,.59,.812,.966]},
  6:{cause:'saturnLoss',cut:.72,
    stages:['shear','port','separation','telemetry'],
    at:[.18,.472,.91],impacts:[.18,.304,.472,.674]},
  7:{cause:'pressureLoss',cut:.56,
    stages:['thermal','frost','blackout','collapse'],
    at:[.19,.48,.793],impacts:[.49,.793,.891,.969]},
  8:{cause:'neptuneLoss',cut:.795,
    stages:['crosswind','ice','starboard','exposure'],
    at:[.123,.489,.713],impacts:[.123,.282,.489,.713]}
}
export function failure(f){
  const id=f.body.id
  const scenario=scenarios[id]
  if(!scenario)return null
  const progress=f.fallProgress
  const {at,stages,impacts,cut,cause}=scenario
  const index=impacts.findLastIndex(t=>progress>=t)
  const shock=index<0?0:Math.exp((impacts[index]-progress)*108)
  const pressure=id===0?0:(1+f.depth/(id===8?77:94))**3.5
  return {id,progress,cause:t(cause),pressure,index,shock,cut,
    state:t(stages[at.filter(time=>progress>=time).length])}
}

// The receiver, flight instruments and ventilation each lose power before
// the recorder. A surface impact has its own, shorter failure timeline.
export function powerLoss(f){
  if(f.phase==='dead')return 1
  if(f.phase==='impact')return Math.min(1,f.elapsed/2.3)
  return f.phase==='fall'?Math.min(1,f.fallProgress/scenarios[f.body.id].cut):0
}

export function recordLoss(f){
  if(f.fallProgress<scenarios[f.body.id].cut)return
  const {id,pressure}=failure(f)
  // Freeze the telemetry, but let the player change language before signal loss.
  return {id,pressure,depth:f.depth,speed:f.speed,temperature:f.temperature,
    get cause(){return t(scenarios[id].cause)}}
}
