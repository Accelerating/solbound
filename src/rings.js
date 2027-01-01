import {smooth} from './flight.js'

// Relative abundance of aggregates in the main rings. A thin scattering
// remains in the Cassini Division. In the narrow gaps the field clears.
export function ringDensity(r){
  const band=(a,b,w=18)=>smooth((r-a+w)/(2*w))*smooth((b+w-r)/(2*w))
  const abundance=.34*band(74658,92000)+band(92000,117580)+.16*band(117580,122170)
    +.72*band(122170,136775)+.39*band(140115,140325)
  return abundance*(1-band(133425,133750))*(1-band(136487,136525,5))*
    (1-.74*band(77800,78270))*(1-.71*band(87230,87540))
}

// Cells are jittered within their own row. Intersect the vertical grid
// with the 1.35 km extinction envelope before submitting any instances.
export function iceRows(height,cell,span){
  if(cell>1)return {first:0,count:Math.abs(height)<cell*span+.67?1:0}
  const centre=Math.floor(Math.fround(height/cell))
  const first=Math.max(-span,Math.floor(-1.35/cell)-centre)
  const last=Math.min(span,Math.ceil(1.35/cell)-1-centre)
  return {first,count:Math.max(0,last-first+1)}
}
