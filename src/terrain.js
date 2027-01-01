import {bodies,earthAxes,moonAxes,marsAxes,add,sub,scale,norm,dot,cross,clamp,smooth} from './flight.js'

// Kilometres per repeat, from large ridges to individual grains.
export const earthWidths=[93.7,12.64,1.58,.217,.0271,.00342,.00044]
// Outer satellite tiles share the same projection, material scale and
// sea datum in the collision query and the local fragment shader.
export const satelliteWidths=[72,5.6,.45,.036,.0032]
export const satelliteGains=[4,.195,.016,.00133,.00012]
export const satelliteCoords=(body,n)=>body.landscape.map(axis=>dot(axis,n))
// The 3D noise repeats after 256 cells. Wrap each origin only after
// an integral noise period, even when crossing the seam of a terrain tile.
const patternPeriods=[16,1,1,32,8]
export function satelliteTiles(body,n){
  const local=satelliteCoords(body,n)
  return satelliteWidths.flatMap((w,i)=>[
    ...local.map(x=>(x*body.r/w)%patternPeriods[i]+.5),1/w
  ])
}
export const venusWidths=[45.7,6.21,1.13,.134,.0143,.00172,.000235]

// Stereographic coordinates centred on the sunlit face of Mercury and
// between Earth and the Sun on the Moon. Compute the tile
// origins in double precision so centimetre-scale rocks stay put in flight.
function impactAxes(pole){
  const east=norm(cross([0,1,0],pole))
  return {pole,east,north:cross(pole,east)}
}
const mercuryGrid=impactAxes(norm(sub(bodies[0].pos,bodies[1].pos)))
const marsGrid=impactAxes(norm(sub(bodies[0].pos,bodies[4].pos)))
const lunarGrid=impactAxes(norm(add(moonAxes[2],norm(sub(bodies[0].pos,bodies[9].pos)))))
const layers=[[256,0],[16.7,1.27],[.92,-.65],[.116,2.5],[.011,.37],[.0013,-1.4]]
export function impactFrame(n,body){
  const {pole,east,north}=body.id===9?lunarGrid:body.id===4?marsGrid:mercuryGrid
  const d=1+dot(n,pole)
  const x=dot(n,east),y=dot(n,north)
  const tangent=d>1e-9?norm(sub(east,scale(add(n,pole),x/d))):norm(cross(n,north))
  const tiles=layers.flatMap(([width,angle],i)=>{
    const frequency=2/Math.max(.8,d)/width
    const c=Math.cos(angle)*frequency,s=Math.sin(angle)*frequency
    const u=(x*c-y*s)*body.r,v=(x*s+y*c)*body.r
    return [i?u%1:u,i?v%1:v,c,s]
  })
  const uv=geographic(n,body.id===4?marsAxes:body.id===9?moonAxes:null)
  const basinOrigin=[(tiles[0]+.045*Math.sin(tiles[1]*3.04+4.89))%1,
                     (tiles[1]+.045*Math.sin(tiles[0]*2.73+25.95))%1]
  return {pole,tangent,tiles,uv,basinOrigin}
}

// Snapshot only the required channels of the current planet when its maps
// become available. All subsequent flight queries use this CPU snapshot.
// R8 and RGB8 are both readable as RGBA8. Stripes bound temporary memory.
export function readField(gl,texture,width,height,channels,level=0){
  const prev=gl.getParameter(gl.READ_FRAMEBUFFER_BINDING)
  const target=gl.createFramebuffer()
  try{
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER,target)
    gl.framebufferTexture2D(gl.READ_FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,texture,level)
    if(gl.checkFramebufferStatus(gl.READ_FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)
      throw Error('Could not read the elevation field')
    const stride=channels.length
    const data=new Uint8Array(width*height*stride)
    const rows=Math.min(256,height),bytes=new Uint8Array(width*rows*4)
    for(let y=0,p=0;y<height;y+=rows){
      const h=Math.min(rows,height-y)
      gl.readPixels(0,y,width,h,gl.RGBA,gl.UNSIGNED_BYTE,bytes)
      for(let i=0;i<width*h*4;i+=4){
        data[p++]=bytes[i+channels[0]]
        if(stride>1)data[p++]=bytes[i+channels[1]]
        if(stride>2)data[p++]=bytes[i+channels[2]]
      }
    }
    return {width,height,stride,data}
  }finally{
    gl.bindFramebuffer(gl.READ_FRAMEBUFFER,prev)
    gl.deleteFramebuffer(target)
  }
}

// WebGL LINEAR sampling, including half-texel centres. Tile maps repeat on
// both axes. Planet maps clamp in latitude and wrap across the date line.
function marsElevation(value){
  const h=value/255
  return 18*h-8.5+48*Math.max(0,h-.75)
}
export function bilinear(field,u,v,channel=0,repeat=true,mars=false){
  const {width,height,stride,data}=field
  const x=(u-Math.floor(u))*width-.5
  const y=repeat?(v-Math.floor(v))*height-.5:clamp(v*height-.5,0,height-1)
  const i=Math.floor(x),j=Math.floor(y),a=x-i,b=y-j
  const left=(i<0?width-1:i)*stride+channel,right=(i+1===width?0:i+1)*stride+channel
  const top=(j<0?height-1:j)*width*stride,bottom=(j+1===height?0:j+1)*width*stride
  // The MOLA atlas has two different gains. Apply the gain to each
  // corner before interpolating, like demHeight() at a mountain rim.
  if(mars)return (marsElevation(data[top+left])*(1-a)+marsElevation(data[top+right])*a)*(1-b)+
    (marsElevation(data[bottom+left])*(1-a)+marsElevation(data[bottom+right])*a)*b
  return ((data[top+left]*(1-a)+data[top+right]*a)*(1-b)+
    (data[bottom+left]*(1-a)+data[bottom+right]*a)*b)/255
}
const ramp=(a,b,x)=>smooth((x-a)/(b-a))
const tileHeight=(field,x,y)=>(4080*bilinear(field,x,y)+15*bilinear(field,x,y,1))/4095
const earthScale=[2.66,.416,.045,.0054,.00086,.000092]
const venusScale=[1.21,.113,.0135,.00126,.000322,.000039]
function dunes(x,y,z){
  const tau=2*Math.PI
  const bend=Math.sin((7*x+4*y+5*z)*tau)
  const arc=Math.cos((12*x+9*y-4*z)*tau+.82*bend)
  const wave=23*x-16*y+21*z+.29*bend+.14*arc
  const phase=wave-Math.floor(wave),h=Math.min(phase/.64,(1-phase)/.36)
  return h*h*(2.7-1.7*h)*(.78+.18*arc)
}
function volcanic(field,x,y){return bilinear(field,x,y,2)}
function triplanar(n,r,field,venus,sand){
  const widths=venus?venusWidths:earthWidths,gains=venus?venusScale:earthScale
  const a=Math.abs(n[0]),b=Math.abs(n[1]),c=Math.abs(n[2])
  const edge=Math.max(a,b,c),start=edge-(venus?.205:.24)
  const wx=ramp(start,edge,a),wy=ramp(start,edge,b),wz=ramp(start,edge,c)
  let h=0
  for(let i=0;i<gains.length;i++){
    const k=r/widths[i],x=n[0]*k,y=n[1]*k,z=n[2]*k
    const read=venus&&i>=3?volcanic:tileHeight
    const s=(wx?wx*read(field,z,y):0)+(wy?wy*read(field,x,z):0)+(wz?wz*read(field,y,x):0)
    h+=(s/(wx+wy+wz)-(venus?(i<3?.4:.3):.315))*gains[i]
    if(i===1&&sand>.01)h+=.085*sand*(dunes(x,y,z)-.34)
  }
  return h
}
// Europa's three major fracture systems cross the 72 km tile boundaries.
// Match europaFaults / europaRelief in satellite.glsl. The coordinate
// along a fracture bends the central cut and both lips together.
function europaRelief([u,v,w],radius){
  const x=u*radius,y=v*radius,z=(w-1)*radius
  function distance(across,along,period,width){
    const s=across+9.4*Math.sin(.013*along)-1.3*Math.sin(.088*along)
    const d=s-period*Math.round(s/period)
    if(Math.abs(d)>2.6)return 2
    return Math.abs(d-.17*Math.sin(.9*along)-.045*Math.sin(3.1*along))/(width*(1+.19*Math.sin(.36*along)))
  }
  // The same 2.5 km neighbourhood as the shader. Neither of the other
  // fractures can reach this close to the centre of the first trough.
  let d=distance(x+.11*y+.29*z,y,543,1)
  if(x*x+y*y+z*z>=6.25){
    d=Math.min(d,distance(y-.19*x-.54*z+6,x,367,.82),
      distance(.79*x-.62*y+.43*z-28,.62*x+.79*y,231,.69))
  }
  if(d>=2)return 0
  const edge=(d-.82)*4.1,lip=(d-1.13)*7
  return .109*Math.exp(-edge*edge)+.042*Math.exp(-lip*lip)-.46*(1-ramp(.146,.82,d))
}
function satelliteTerrain(body,n,field){
  const v=satelliteCoords(body,n)
  const edge=Math.max(...v.map(Math.abs))
  const w=v.map(x=>ramp(edge-.22,edge,Math.abs(x)))
  const sum=w[0]+w[1]+w[2]
  let height=body.id===10?europaRelief(v,body.r):0
  for(let i=0;i<satelliteWidths.length;i++){
    const k=body.r/satelliteWidths[i]
    const x=v[0]*k+.5,y=v[1]*k+.5,z=v[2]*k+.5
    const read=i?volcanic:tileHeight
    const value=(w[0]?w[0]*read(field,z,y):0)+(w[1]?w[1]*read(field,x,z):0)+(w[2]?w[2]*read(field,x,y):0)
    height+=(value/sum-(i?.5:.25))*satelliteGains[i]
  }
  // One shield, shared with satLayer. Only the background tile repeats.
  if(body.id===11&&v[2]>.99){
    const d=Math.hypot(v[0]*body.r+3,v[1]*body.r-8)
    if(d<7.8){
      const rim=(d-.8)*4
      height+=1.87*(1-ramp(.52,7.8,d))**1.8-.45*(1-ramp(.52,.83,d))+.18*Math.exp(-rim*rim)
    }
  }
  return body.id===12?Math.max(0,height):height
}
function geographic(n,axes){
  const x=axes?dot(n,axes[0]):n[0],y=axes?dot(n,axes[1]):n[1],z=axes?dot(n,axes[2]):n[2]
  return [.5+Math.atan2(x,z)/(2*Math.PI),.5-Math.asin(clamp(y,-1,1))/Math.PI]
}
function atlas(field,u,v,layer,mars=false){
  const edge=1/field.height
  return bilinear(field,u,.5*(layer+clamp(v,edge,1-edge)),0,false,mars)
}
const rockScale=[163,8.3,.37]
const rotation=layers.map(([width,angle])=>[Math.cos(angle)/width,Math.sin(angle)/width])
function rocky(body,n,field,blocks,gain){
  if(!field)return 0
  const {pole,east,north}=body.id===9?lunarGrid:body.id===4?marsGrid:mercuryGrid
  const k=2*body.r/Math.max(.8,1+dot(n,pole)),x=k*dot(n,east),y=k*dot(n,north)
  const mars=body.id===4,moon=body.id===9
  let h=0
  for(let i=0;i<(blocks?5:3);i++){
    const [c,s]=rotation[i]
    let u=x*c-y*s,v=x*s+y*c
    if(i===0){
      const shift=.045*Math.sin(u*2.73+25.95)
      u+=.045*Math.sin(v*3.04+4.89)
      v+=shift
    }
    if(i<3){
      h+=(tileHeight(field,u,v)*44-26)/1536*rockScale[i]*gain*(mars&&i===1?1.46:1)
      if(mars&&i===2)h+=.0056*bilinear(field,u,v,2)
    }else{
      const amplitude=i===3?(mars?.064:moon?.044:.062):(mars?.0032:moon?.0027:.0053)
      h+=(tileHeight(blocks,u,v)*32-4)/1024*amplitude
    }
  }
  return h
}

// A small, periodic stand-in for the worker tiles. Both the collision
// sampler and the shader read this same packed height field. Do not
// compile a second procedural noise tree into every step of the tracer.
export function previewRelief(){
  const width=128,data=new Uint8Array(width*width*3)
  for(let j=0,k=0;j<width;j++)for(let i=0;i<width;i++){
    const x=i*2*Math.PI/width,y=j*2*Math.PI/width
    const ridge=Math.sin(x*3+1.4*Math.sin(y*5))*.54+Math.sin(y*7-x*4)*.23
      +Math.cos(x*11+y*17)*.12+Math.sin(x*29-y*19)*.06
    const z=Math.round(2420+365*ridge)
    data[k++]=z>>4
    data[k++]=(z&15)*17
    data[k++]=115
  }
  return {width,height:width,stride:3,data}
}

// Full-detail height at a world normal, in kilometres above the datum.
// Pixel LOD and distance fades are intentionally absent from contact tests.
export function terrainSampler(body,{map,field,blocks,albedo}){
  const id=body.id
  if(body.primary)return n=>satelliteTerrain(body,n,field)
  if(id===2)return n=>triplanar(n,body.r,field,true,0)
  if(id===3)return n=>{
    const [u,v]=geographic(n,earthAxes)
    const red=bilinear(map,u,v,0,false),blue=bilinear(map,u,v,1,false)
    const sea=ramp(.045,.213,blue-red)*(1-ramp(.54,.85,red))
    if(sea===1)return 0
    const dry=ramp(.045,.154,red-blue)*ramp(.38,.64,red)
    return (1-sea)*Math.max(.015,.56+(1-.24*dry)*triplanar(n,body.r,field,false,dry))
  }
  const axes=id===4?marsAxes:id===9?moonAxes:null
  return n=>{
    const [u,v]=geographic(n,axes)
    if(id===1)return 1.6*(bilinear(map,u,v,0,false)*10.2-5.44)+rocky(body,n,field,blocks,1)
    const packed=map.width===map.height
    if(id===4){
      const dem=packed?atlas(map,u,v,1,true):0
      return 1.26*dem+rocky(body,n,field,blocks,.61+.55*ramp(-4,3,dem))
    }
    const raw=packed?atlas(map,u,v,1):0
    const a=packed?atlas(albedo,u,v,0):bilinear(albedo,u,v,0,false)
    const brightness=clamp(.514+(a-.56)*1.04,.212,.82)*(1+.005*ramp(.27,.61,a))
    return 1.36*(packed?raw*21-10:0)+rocky(body,n,field,blocks,.38+.55*ramp(.27,.58,brightness))
  }
}

// The local Earth tracer stops at 100 km. Bound the whole disk in atlas
// space, including both bilinear neighbours. Near poles use the general
// tracer. Never infer open water just from the texel below the ship.
export function openOcean(map,n){
  if(!map)return false
  const [u,v]=geographic(n,earthAxes)
  const latitude=(.5-v)*Math.PI,span=102/bodies[3].r
  const cosine=Math.cos(Math.abs(latitude)+span)
  if(cosine<.12)return false
  const {data,width,height,stride}=map
  const du=span/(2*Math.PI*cosine),dv=span/Math.PI
  const x0=Math.floor((u-du)*width-.5),x1=Math.ceil((u+du)*width-.5)
  const y0=Math.floor((v-dv)*height-.5),y1=Math.ceil((v+dv)*height-.5)
  if(y0<0||y1>=height)return false
  for(let y=y0;y<=y1;y++)for(let x=x0;x<=x1;x++){
    const i=(y*width+(x+width)%width)*stride
    if(data[i]>136||data[i+1]-data[i]<56)return false
  }
  return true
}
