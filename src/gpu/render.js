import {session,timed} from './device.js'
import {atlases,rocky} from './textures.js'
import {FrameScheduler,Resolution,History,flightDelta} from '../quality.js'
import {targets} from './targets.js'
import {identity,localVector,worldVector} from '../ephemeris.js'
import {ioFrame} from '../io.js'
import {impactFrame,earthWidths,venusWidths,satelliteTiles,openOcean} from '../terrain.js'
import {failure,portLoss,separation,hullOffset,iceStrikes,breachAt} from '../failure.js'
import {LightMeter} from '../light.js'
import {starCatalogue,galacticAxes} from '../starfield.js'
import {Cockpit,SpeedLines} from '../cockpit.js'
import {iceRows,ringDensity} from '../rings.js'
import {sub,scale,dot,len,norm,cross,clamp,smooth,earthAxes,moonAxes,marsAxes,jupiterAxes,neptuneAxes,neptunePole,uranusAxes,saturnAxes,ringPosition,saturnEquator,saturnPole} from '../flight.js'

const paneHits=iceStrikes.flat()
const axes={solarAxes:identity,mercuryAxes:identity,venusAxes:identity,earthAxes,marsAxes,jupiterAxes,saturnAxes,uranusAxes,neptuneAxes,moonAxes}
const disks=['rockyDisk','venusDisk','giantDisk','outerDisk']
const localPipeline=id=>id===0?'plunge':id===2?'venus':id===3?'earth':rocky(id)?'rock':id>=10?'moon':'storm'
export function closePass(id,alt){
  if(id===3)return null
  const limit=id===0?16700:rocky(id)?275:id===2?270:id>=10?500:1450
  return alt<limit?localPipeline(id):null
}

export class GPUFrameQueue extends FrameScheduler {
  constructor(gpu){
    super()
    this.gpu=gpu
    this.busy=0
  }
  ready(){return this.disabled||this.busy<2}
  disable(){this.disabled=true}
  submitted(){
    if(this.disabled)return
    this.busy++
    timed(this.gpu.device.queue.onSubmittedWorkDone(),'GPU').then(()=>this.busy--,error=>{
      this.disable()
      this.gpu.fail(error)
    })
  }
}

function ringIce(gpu,pass,inputs,eye,f,fov,w,h,fidelity){
  const local=v=>saturnAxes.map(axis=>dot(v,axis))
  const light=local(norm(sub(f.world[0].pos,f.world[6].pos)))
  const shadowRay=norm([light[0],light[1]*saturnEquator/saturnPole,light[2]])
  const shadow=len(cross(eye,shadowRay))/saturnEquator
  const density=ringDensity(Math.hypot(eye[0],eye[2]))
  for(const [cell,span] of [[1.33,34],[.78,10],[.181,8],[.043,9]]){
    const fade=cell<.05?fidelity:1
    const {first,count}=iceRows(eye[1],cell,span)
    if(!fade||!count)continue
    const buffer=gpu.uniforms('ice'+cell,{
      frame:[f.right,f.up,f.forward].flatMap(local),light,clock:f.time,altitude:eye[1],
      lens:[fov*w/h,fov],resolution:[w,h],exposure:dot(eye,light)<0?smooth((shadow-.954)/.09):1,
      planet:local(norm(sub(f.world[6].pos,f.pos))),gridEye:eye.map(x=>(x/cell)%1024),
      firstRow:first,region:[cell,span,density*fade]
    })
    gpu.draw(pass,'ice',buffer,inputs,4,(span*2+1)**2*count)
  }
}

export async function createRenderer(canvas,initialFlight,{mode='balanced',mark,progress}={}){
  const gpu=await session(canvas)
  const {device,compile,uniforms,pass,draw,quad,submit}=gpu
  await compile('mip')
  const maps=atlases(gpu)
  const meter=new LightMeter(),cockpit=new Cockpit(),lines=new SpeedLines(),history=new History(),resolution=new Resolution()
  const reduced=matchMedia('(prefers-reduced-motion: reduce)')
  const allowHDR=new URLSearchParams(location.search).get('hdr')!=='0'
  const catalogue=starCatalogue()
  const stars=device.createBuffer({size:catalogue.byteLength,usage:GPUBufferUsage.VERTEX|GPUBufferUsage.COPY_DST})
  device.queue.writeBuffer(stars,0,catalogue)
  const stages=[0,1,2].map(stage=>uniforms('bloom'+stage,{stage}))
  mark?.('device')
  const startup=['sky','stars','visibility',...disks,'rings','earth','finish','bloom','resolve','cabin']
  const id=initialFlight.body.id
  if(closePass(id,initialFlight.alt))startup.push(localPipeline(id))
  if(id===6)startup.push('ice')
  if(initialFlight.locked)startup.push('wreck')
  const jobs=[timed(maps.init(mode,initialFlight),'maps'),...startup.map(compile)]
  let count=0
  progress?.(count,jobs.length)
  try{
    await Promise.all(jobs.map(job=>job.then(()=>progress?.(++count,jobs.length))))
  }finally{progress=null}
  mark?.('pipelines')
  let targetsNow,here,there
  const warmed=new Map()
  function warm(body){
    if(!warmed.has(body)){
      const jobs=[compile(localPipeline(body)),maps.prepare(body)]
      if(body===6)jobs.push(compile('ice'))
      if(body===0||body>=5&&body<=8)jobs.push(compile('wreck'))
      const job=timed(Promise.all(jobs),localPipeline(body))
      job.catch(gpu.fail)
      warmed.set(body,job)
    }
    return warmed.get(body)
  }
  function prepare(f){
    if(here!==f.body.id||there!==f.target.id){
      here=f.body.id;there=f.target.id
      warm(here)
      warm(there)
    }
    maps.prepareGround(f)
  }
  function render(f,options,dt,hud=true){
    gpu.check()
    prepare(f)
    const id=f.body.id
    const width=Math.max(1,canvas.clientWidth),height=Math.max(1,canvas.clientHeight)
    const ringEye=ringPosition(f.pos,f.world)
    const ice=id===6&&Math.abs(ringEye[1])<50&&ringDensity(Math.hypot(ringEye[0],ringEye[2]))>0
    const pixels=resolution.budget(f,options.quality,dt,ice,width*height*devicePixelRatio**2)
    const advance=flightDelta(dt),fidelity=resolution.detail(pixels,advance)
    const factor=Math.min(devicePixelRatio,Math.sqrt(pixels/width/height),device.limits.maxTextureDimension2D/Math.max(width,height))
    const w=Math.max(1,Math.round(width*factor)),h=Math.max(1,Math.round(height*factor))
    const hdr=allowHDR&&options.quality!=='low'
    if(w!==targetsNow?.w||h!==targetsNow.h||hdr!==targetsNow.hdr){
      targetsNow?.destroy()
      canvas.width=w;canvas.height=h
      targetsNow=targets(gpu,w,h,hdr)
      history.last=null
    }
    const out=targetsNow
    const response=cockpit.update(f,advance,options.searchlight,reduced.matches)
    const fov=options.fov*(1+response.seat[2])
    const fall=f.fallProgress,flash=f.phase==='impact'?f.elapsed/2.3:0
    const discharge=f.deepAtmosphere?f.discharge:null
    // Insulating haze swallows the last distant flashes as the bus dies.
    if(id===7)discharge[2]*=1-smooth((fall-.39)/.17)
    const shock=fall?failure(f).shock:0
    const shake=reduced.matches?0:shock*.047+(discharge ? .001*f.heat+fall**3*.022+discharge[2]*.007 : fall**2*.024+flash*.1+f.heat*.0025)
    const buffeting=f.gust*.008*Math.sin(14.3*f.time)
    const forward=f.forward.map((v,i)=>v+(Math.random()-.5)*shake+buffeting*f.right[i])
    const view=[f.right,f.up,forward]
    const sample=history.sample(f,view,fov,w,h,dt,options.antialias!=='off'&&options.quality!=='low'&&!ice,maps.revision)
    const light=meter.update(f,advance)
    const local=v=>localVector(f.body,v)
    const normal=local(f.normal)
    const frame=(i,axes)=>i===id?axes:axes.map(v=>local(worldVector(f.world[i],v)))
    const ringLocal=localVector(f.world[6],sub(f.pos,f.world[6].pos))
    const values={
      size:[w,h],fov,time:f.time,nearID:id,alt:f.alt,fall,flash,heat:f.heat,
      ...lines.update(f,view),
      subpixel:sample?.shift||0,view:view.flatMap(local),groundX:scale(normal,f.body.r).map(x=>x%512),
      detail:pixels<850000?0:1,cloudDetail:fidelity,depthKm:f.depth,lightning:discharge||[0,0,0],
      landingFrame:response.frame,engines:response.engines,searchlight:response.lamp,
      saturnSize:[saturnEquator,saturnPole],neptunePole:local(neptunePole),venusUp:normal,
      ringEye:saturnAxes.map(axis=>dot(axis,ringLocal)),
      ...ioFrame(id===11&&f.alt<180?normal:null),
      satelliteFrames:f.world.slice(10).flatMap(b=>frame(b.id,b.landscape).flat()),
      skySun:light.skySun,photometry:[light.gain,light.starlight,light.light,light.scene],
      crescent:[...local(light.glint),light.gap],sun:local(sub(f.world[0].pos,f.pos)),
      center:f.world.flatMap(b=>b.id===0&&light.projected?scale(local(light.sun),1/Math.sin(light.radius)):
        b===f.body&&f.hasTerrain?scale(normal,-1-f.alt/b.r):scale(local(sub(b.pos,f.pos)),1/b.r)),
      impactReady:maps.ready,regolithReady:maps.hasRegolith,hdrScene:hdr,bloomActive:hdr,seat:response.seat,
      frame:view.flatMap(v=>galacticAxes.map(axis=>dot(v,axis))),lens:[fov*w/h,fov],
      previousFov:sample?.previousFov||0,previousView:sample?.rotation||identity.flat(),translation:sample?.translation||[0,0,0],
      strength:discharge?clamp((1050-f.alt)/670)*clamp((18-f.depth)/17):0,
      optics:[...view.map(v=>dot(v,light.glint)),light.cabin],
      instruments:[hud&&!f.locked?1:0,f.power,1-f.damage,response.lamp],incident:[f.overload,shock,discharge?.[2]||0,0],
      aspect:w/h,body:id,clock:f.time,directSun:light.cabin,event:[fall,f.overload,shock,discharge?.[2]||0],
      lamp:view.map(v=>dot(v,light.sun))
    }
    Object.entries(axes).forEach(([key,base],i)=>{values[key]=frame(i,base).flat()})
    if(id===8)values.iceStrikes=paneHits
    if(id===6){
      const c=f.breakFrame||f
      values.joints=[portLoss,separation]
      values.hull=hullOffset(fall)
      values.capsule=[c.right,c.up,c.forward].flatMap(v=>view.map(u=>dot(v,u)))
    }
    if(f.body.primary){
      values.satTile=satelliteTiles(f.body,normal)
      values.satAltitude=len(sub(f.pos,f.body.pos))-f.body.r
    }else if(rocky(id)){
      const {pole,tangent,tiles,uv,basinOrigin}=impactFrame(normal,f.body)
      Object.assign(values,{impactUV:uv,basinOrigin,impactPole:pole,impactEast:tangent,impactTile:tiles})
    }else if(id===2||id===3){
      if(id===3&&f.alt<98)values.openOcean=openOcean(maps.earth,normal)
      values[id===2?'venusTile':'earthTile']=(id===2?venusWidths:earthWidths).flatMap(w=>[...normal.map(x=>(x*f.body.r/w)%1),1/w])
    }
    const buffer=uniforms('flight',values)
    const input=maps.views(id)
    input.map0=out.sky
    input.intersections=out.hit
    const encoder=device.createCommandEncoder()
    const key=closePass(id,f.alt)
    const localReady=key&&gpu.programs[key]&&(!f.nearGround||f.hasTerrain)
    // storm-pass discards the entire orbital background below 45 km.
    // Still draw it during warm-up if the local pipeline isn't ready.
    let p
    if(!(id===8&&f.alt<=45&&localReady)){
      p=pass(encoder,[out.sky])
      draw(p,'sky',buffer,input)
      p.setVertexBuffer(0,stars)
      draw(p,'stars',buffer,input,4,catalogue.length/6)
      p.end()
      p=pass(encoder,[out.a,out.hit])
      draw(p,'visibility',buffer,input)
      p.end()
      p=pass(encoder,[out.a],null,true)
      for(const key of disks)draw(p,key,buffer,input)
      p.end()
      // Ping-pong the exterior. No pass samples its own render attachment.
      input.exterior=out.a
      quad(encoder,'rings',buffer,input,out.b)
      input.exterior=out.b
      quad(encoder,'earth',buffer,input,out.a)
    }
    input.exterior=out.a
    if(localReady){
      quad(encoder,key,buffer,input,out.b)
      input.exterior=out.b
    }
    out.scenes.reverse()
    const [current,previous]=out.scenes
    quad(encoder,'finish',buffer,input,current)
    if(ice&&gpu.programs.ice){
      p=pass(encoder,[current],out.depth,true)
      ringIce(gpu,p,input,ringEye,f,fov,w,h,fidelity)
      p.end()
    }
    let glow=current
    for(const [i,{down}] of out.bloom.entries()){
      quad(encoder,'bloom',stages[i===0?0:1],{sourceImage:glow,fineImage:glow},down)
      glow=down
    }
    for(let i=out.bloom.length-2;i>=0;i--){
      const {up,down}=out.bloom[i]
      quad(encoder,'bloom',stages[2],{sourceImage:glow,fineImage:down},up)
      glow=up
    }
    Object.assign(input,{sceneColor:current,historyColor:previous,bloomColor:glow})
    const screen=gpu.context.getCurrentTexture().createView()
    quad(encoder,'resolve',buffer,input,screen)
    p=pass(encoder,[screen],out.depth,true)
    draw(p,'cabin',buffer,input,770,14)
    const count=id===5&&fall>=.868&&fall<.984?(fall>=.966?157:9):id===0&&fall>0&&fall<.94?104:
      id===6&&fall>=portLoss&&fall<.88?412:id===8&&fall>=breachAt&&fall<.935?192:0
    if(count&&gpu.programs.wreck)draw(p,'wreck',buffer,input,id===6?36:96,count)
    p.end()
    submit(encoder)
    maps.request(f)
    return fov
  }
  render.prepareGround=prepare
  render.setTextureMode=maps.install
  render.queue=new GPUFrameQueue(gpu)
  render.ready=gpu.ready
  render.warm=warm
  return render
}
