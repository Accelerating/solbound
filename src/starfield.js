import {cross,norm} from './vector.js'

// A fixed galactic frame for this solar system. Camera translation never
// moves the sky. The same basis projects the diffuse map and the stars.
const pole=norm([.48,.81,-.23])
const east=norm(cross(pole,[-.55,.05,-.85]))
export const galacticAxes=[east,pole,cross(east,pole)]

// Direction, apparent intensity, colour index and fraction of the stellar
// light behind the dust. Keep foreground and disc independent of texture LOD.
const stride=6
export function starCatalogue(){
  let seed=31791
  const rand=()=>{
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    return seed/4294967296
  }
  const tau=Math.PI*2
  const gaussian=()=>Math.sqrt(-2*Math.log(1-rand()))*Math.cos(rand()*tau)
  const foreground=13500,disc=34500,groups=96,members=50
  const data=new Float32Array((foreground+disc+groups*members)*stride)
  let at=0
  function star(lon,y,brightness,colour,depth){
    const r=Math.sqrt(1-y*y)
    data[at++]=Math.sin(lon)*r
    data[at++]=y
    data[at++]=Math.cos(lon)*r
    data[at++]=brightness
    data[at++]=colour
    data[at++]=depth
  }
  // Uniform solid angle for nearby stars. A small bright tail dominates
  // the visible light, while most stars barely clear the black level.
  for(let i=0;i<foreground;i++){
    const k=rand()
    star(tau*rand(),rand()*2-1,.108+.465*k**4+1.33*k**45,
      (rand()+rand())*.5,rand()*.23)
  }
  for(let i=0;i<disc;i++){
    const lon=rand()<.38?gaussian()*.49:tau*rand()
    const width=.063+.16*rand()**2
    star(lon,Math.sin(gaussian()*width),.059+.283*rand()**5+.45*rand()**26,
      rand()*.76+.12,.38+.62*rand())
  }
  for(let i=0;i<groups;i++){
    const lon=rand()*tau,lat=gaussian()*.14
    const radius=.006+.039*rand(),tint=.16+.66*rand(),depth=rand()
    for(let j=0;j<members;j++){
      const spread=radius*(.28+rand())
      star(lon+spread*gaussian(),Math.sin(lat+spread*gaussian()),
        .083+.44*rand()**6,tint+(rand()-.5)*.29,depth)
    }
  }
  return data
}
