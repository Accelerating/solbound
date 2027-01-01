import {siteCoordinates} from './flight.js'

export const logLimit=32

// Session history is owned by the current expedition. Opening another
// page, restarting or retrying always begins with an empty log.
export class FlightLog {
  constructor(){this.entries=[]}
  read(){return this.entries}
  step(f,previousPhase){
    let kind
    if(f.phase==='landed'&&previousPhase!=='landed')kind='touchdown'
    else if(f.phase==='impact'&&previousPhase!=='impact')kind='impact'
    else if(f.recording&&this.lastLoss!==f.recording){
      kind='loss'
      this.lastLoss=f.recording
    }else return
    const entry={kind,at:Date.now(),id:f.body.id,...siteCoordinates(f),depth:f.recording?.depth||0}
    this.entries.unshift(entry)
    if(this.entries.length>logLimit)this.entries.pop()
  }
}
