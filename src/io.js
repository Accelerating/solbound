import {bodies,dot,satelliteSite,smooth,clamp} from './flight.js'

// Active centres from the original orbital basin field, fixed in Io's
// geographical frame. Latitude, longitude (degrees), rim radius (km).
// Keep the positions independent of GPU noise and floating-point rounding.
const sites=[
  [68.73197,-128.6721,14.18],[35.92249,-95.42721,14.03],[63.67499,85.87007,17.17],
  [15.96451,-21.90545,11.02],[28.2324,17.9683,17.8],[26.91582,-163.91889,13.66],
  [3.16491,-122.8686,17.13],[-14.64723,-59.48132,9.93],[-2.73116,-132.75369,18.1],
  [1.22673,99.34119,16.97],[-4.96492,112.61501,16.69],[-49.0915,11.58869,16.69],
  [59.86928,-78.88645,3.83],[56.40253,-51.76162,3.56],[47.58328,-60.05145,5.57],
  [69.58487,10.74036,3.34],[67.12296,22.92187,5.85],[52.31222,-0.40032,5.77],
  [49.88218,-118.13574,4.76],[64.06986,46.30269,5.06],[59.63302,-155.30325,5.54],
  [70.02628,155.02255,5.96],[29.50695,-41.51339,5.59],[67.8423,135.78006,3.04],
  [47.34884,26.78918,5.35],[34.94764,-0.69237,5.43],[39.5367,-127.20975,3.62],
  [20.33451,-50.08148,4.06],[28.4567,3.42427,6.02],[58.31694,136.99421,5.63],
  [15.63461,-57.9672,4.86],[36.04258,-138.00243,5.37],[14.58992,-89.69933,4.96],
  [14.25191,-12.96547,5.49],[23.89068,12.46888,5.31],[8.82312,-76.41251,4.76],
  [48.72335,103.66612,3.56],[20.71949,-127.90655,5.25],[7.18975,-7.95105,5.52],
  [15.94281,-127.3052,5.73],[-0.69142,-43.48006,2.6],[28.35413,54.89848,2.72],
  [9.69093,-118.34811,3.73],[9.37846,-122.87742,5.7],[33.38567,88.39746,5.28],
  [-6.04414,-35.01359,5.3],[2.09645,1.4289,5.61],[21.73709,-163.24441,4.94],
  [34.3069,123.91178,5.35],[28.92333,159.03171,4.5],[-7.5244,-88.83496,5.57],
  [-11.70487,-66.21191,5.86],[-0.5567,8.99699,5.9],[17.00354,-166.34978,5.45],
  [27.48958,160.09957,4.79],[-13.32263,-37.52768,5.97],[8.29629,-146.80593,6.05],
  [26.08229,150.52669,5.68],[25.58821,124.3192,4.65],[11.95415,-173.68134,3.87],
  [22.25823,112.82527,2.83],[22.3378,111.29595,5.65],[-20.79918,-62.11079,5.48],
  [-6.171,-130.87336,5.29],[-7.52136,-132.83996,3.13],[-8.14269,-130.91806,5.18],
  [1.41081,-168.29548,5.79],[11.80632,104.03901,4.66],[7.96538,89.61301,5.77],
  [10.06407,138.36125,5.8],[-16.79394,25.53598,4.47],[-27.41882,-106.45794,5.02],
  [5.08519,140.40427,3.44],[-1.17928,88.89466,5.4],[-20.62281,35.935,3.34],
  [-24.24581,-140.98357,5.9],[-3.96041,88.83814,4.3],[-10.55062,67.0565,5.88],
  [-21.74585,38.88972,4.33],[-41.55523,-13.72904,5.01],[-29.44275,-138.95744,4.37],
  [-42.41754,-3.42572,6.03],[-7.9036,121.19124,5.71],[-15.55385,157.78961,5.63],
  [-54.20402,-98.24058,3.07],[-16.19764,111.17414,5.63],[-20.37052,89.66667,5.86],
  [-38.50279,46.67158,5.78],[-20.54041,146.75533,6.03],[-42.70672,54.30275,5.87],
  [-27.51838,150.79856,5.74],[-35.87819,170.41925,5.6],[-28.32584,128.06846,4.56],
  [-34.47536,96.38146,5.75],[-73.47667,-8.45551,5.48],[-77.203,-101.15013,6.03],
  [-83.12775,-53.12982,5.49],[-67.27474,61.48229,4.17],[-64.00037,178.57289,5.93],
  [-83.00639,61.56298,5.18],[-77.09381,79.85643,5.63],[-78.16737,124.52664,5.66],
  [-79.90264,126.19881,5.66],
]
const io=bodies[11],R=io.r
const coordinates=n=>io.landscape.map(axis=>dot(axis,n)*R)
// The small shield on the guided pass is 3 km left and 8 km ahead.
export const calderas=[
  [-3,8,Math.sqrt(R*R-73),.82],
  ...sites.map(([lat,lon,r])=>[...coordinates(satelliteSite(io,lat,lon)),r])
]

// Use sub-ship offsets for close hits so the terrain trace never has to
// subtract two planet-sized positions in single precision. Only sources
// within the trace range plus their apron can contribute to local rays.
const globalVents=new Float32Array(calderas.flat())
export function ioFrame(normal){
  if(!normal)return {ioVents:globalVents,ioOrigin:[0,0,0,0]}
  const origin=coordinates(normal)
  const vents=new Float32Array(globalVents.length)
  let near=0,far=vents.length
  for(const [x,y,z,r] of calderas){
    const a=x-origin[0],b=y-origin[1],c=z-origin[2]
    const local=a*a+b*b+c*c<(170+Math.max(9,3*r))**2
    if(!local)far-=4
    const i=local?near:far
    if(local)near+=4
    vents[i]=a;vents[i+1]=b;vents[i+2]=c;vents[i+3]=r
  }
  return {ioVents:vents,ioOrigin:[...origin,near/4]}
}

// Match ioRadius and ioHeight in io.wgsl. Keep the lake floor below
// two broken scarps and a low apron. The small shield is much steeper.
export function ioRelief(v){
  const x=v[0]*R,y=v[1]*R,z=v[2]*R
  for(const [a,b,c,r] of calderas){
    const dx=x-a,dy=y-b,dz=z-c
    const shield=r<1
    if(dx*dx+dy*dy+dz*dz>(shield?8:3*r)**2)continue
    const u=dx/r,w=dy/r,t=dz/r
    const d=Math.hypot(u,1.17*w,.93*t)+.12*Math.sin(3*u+2*t)*Math.sin(3*w-t)
      +.052*Math.sin(7*w+2*u+3*t)+.031*Math.sin(11*u-5*w+8*t)
    const ramp=(a,b)=>smooth(clamp((d-a)/(b-a)))
    const ridge=1+.32*Math.sin(4*w+2*t)+.22*Math.sin(7*u-3*w)
    const rim=(.17*(1-ramp(1,1.39))+.09*(1-ramp(1.24,1.64)))*ridge
    const hollow=.38*(1-ramp(.55,.83))+.39*(1-ramp(.84,1.02))
    if(shield){
      const channel=.88*u+.48*w+.27*Math.sin(1.7*(.48*u-.88*w))
      const breach=Math.exp(-5*channel*channel)*smooth(clamp(.48*u-.88*w))*ramp(.5,.96)*(1-ramp(1.16,3.9))
      return 1.94*(1-ramp(1,8))**1.82+rim-hollow-.47*breach
    }
    return 1.24*(.32*(1-ramp(1,2.48))+rim-hollow)
  }
  return 0
}
