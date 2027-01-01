import {Resolution,History,flightDelta} from './quality.js'
import {sceneTarget,createBloom} from './scene.js'
import {MapCache,maps,initialMap,mapFile} from './resources.js'
import {identity,localVector,worldVector} from './ephemeris.js'
import {impactFrame,earthWidths,venusWidths,satelliteTiles,satelliteGains,readField,openOcean,previewRelief,terrainSampler} from './terrain.js'
import {failure} from './failure.js'
import {LightMeter} from './light.js'
import {createStarfield} from './starfield.js'
import {Cockpit} from './cockpit.js'
import {createCabin} from './cabin.js'
import {iceField,iceShaders,ringDensity} from './rings.js'
import {bodies,sub,scale,dot,len,clamp,earthAxes,moonAxes,marsAxes,jupiterAxes,neptuneAxes,neptunePole,uranusAxes,saturnAxes,ringPosition,saturnEquator,saturnPole} from './flight.js'
import {context,pairedShaders,scenePrograms,shaderProgram,shaderSource,GraphicsError} from './gl.js'
import {sceneShader} from './scene-shaders.js'

async function boundedWait(job){
  let timer
  await Promise.race([job,new Promise(resolve=>{timer=setTimeout(resolve,2500)})])
  clearTimeout(timer)
}
const mapUnit=i=>i===11?12:i
async function image(name){
  const img=new Image()
  img.src='./textures/'+name
  await img.decode()
  return img
}

const cratered=id=>id===1||id===4||id===9
function impactTerrain(){
  return new Promise((resolve,reject)=>{
    const worker=new Worker(new URL('./mercury-worker.js',import.meta.url),{type:'module'})
    worker.onmessage=({data})=>data.error?reject(Error(data.error)):resolve(data)
    worker.onerror=worker.onmessageerror=event=>reject(Error(event.message||'Worker unavailable'))
  }).catch(error=>{
    console.warn('Crater generation failed. Keeping base terrain.',error)
    return null
  })
}

async function slicePreview(source){
  // Decode the compressed atlas once. Repeated crops of an HTML image
  // can otherwise pay for the entire WebP on every call.
  const atlas=await createImageBitmap(source)
  try{
    return await Promise.all(maps.map((_,i)=>
      createImageBitmap(atlas,i%3*512,Math.floor(i/3)*256,512,256)))
  }finally{atlas.close()}
}

// Bake to the texture's own mip chain so expensive synthesis is off the frame loop.
function generateMaps(gl,program,passes){
  gl.useProgram(program)
  const target=gl.createFramebuffer()
  try{
    const layer=gl.getUniformLocation(program,'layer')
    gl.uniform1i(gl.getUniformLocation(program,'randMap'),11)
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    for(const [i,[id,map,w,h]] of passes.entries()){
      gl.activeTexture(gl.TEXTURE0+id)
      gl.bindTexture(gl.TEXTURE_2D,map)
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,null)
      gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,map,0)
      if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw new GraphicsError('graphicsError')
      gl.viewport(0,0,w,h)
      if(layer)gl.uniform1i(layer,i)
      gl.drawArrays(gl.TRIANGLES,0,3)
      gl.generateMipmap(gl.TEXTURE_2D)
    }
  }finally{
    gl.bindFramebuffer(gl.FRAMEBUFFER,null)
    gl.deleteFramebuffer(target)
    gl.deleteProgram(program)
    gl.viewport(0,0,gl.drawingBufferWidth,gl.drawingBufferHeight)
  }
}

export async function createRenderer(canvas,initialFlight,{mode='balanced',mark}={}){
  const gl=context(canvas)
  const initialTerrain=cratered(initialFlight?.body.id)?impactTerrain():null
  let lite=mode==='lite'
  let cache=new MapCache()
  if(initialFlight&&!lite)cache.select(initialFlight)
  const startSlot=initialMap(initialFlight,mode)
  const load=i=>image(mapFile(i)).catch(error=>{
    console.warn('Texture unavailable. Keeping preview.',maps[i],error)
    return null
  })
  const startImages=startSlot===null?null:load(startSlot)
  const [base,basalt,earthField,marsField,sky,mercury,moon,mars,craters,venus,sun,terrain,earth,jupiter,saturn,neptune,uranus,giant,ice,resolve,windowLight,cabin,wreck,planet,ground,main,galaxy,stars,landing,satelliteField,satellite,bloom]=await Promise.all([lite?shaderSource('lite'):image('preview.webp'),
    ...['venus-rock','earth-field','mars-field','sky','mercury','moon','mars','craters','venus','sun','earth-terrain','earth','jupiter','saturn','neptune','uranus','giant','ice','jupiter-resolve','glass','cabin','wreck','planet','ground','main','galaxy','starfield','landing','satellite-field','satellite','bloom'].map(sceneShader)])
  mark?.('sources')
  // The preview crops use no GL state. Decode them while the driver
  // links the scene programs, retaining the atomic switch on later edits.
  const [programs,previewTiles]=await Promise.all([scenePrograms(gl,[
    [sky,ground,landing,mercury,moon,mars,craters,venus,sun,earth,terrain,jupiter,saturn,neptune,uranus,giant,satellite,planet,main].join('\n'),
    [sky,windowLight,resolve].join('\n'),bloom,iceShaders(ice),
    pairedShaders(cabin),pairedShaders(wreck),pairedShaders(stars),pairedShaders('#define STARS\n'+stars),
    sky+'\n'+galaxy,[sky,'#define SOLAR_BAKE',sun].join('\n'),
    ...(lite?[sky+'\n'+base]:[])
  ]),lite?[]:slicePreview(base)])
  const [program,glass,bloomProgram,iceProgram,hull,debris,skyProgram,starProgram,
    galaxyBake,solarBake,liteBake]=programs
  mark?.('programsAndPreview')
  const drawIce=iceField(gl,iceProgram)
  const drawCabin=createCabin(gl,hull,debris)
  const meter=new LightMeter(),cockpit=new Cockpit()
  const reduced=matchMedia('(prefers-reduced-motion: reduce)')
  gl.useProgram(program)
  function uniforms(shader){
    const locations={}
    return name=>name in locations?locations[name]:(locations[name]=gl.getUniformLocation(shader,name))
  }
  const sceneLoc=uniforms(program)
  gl.uniform1fv(sceneLoc('radius[0]'),bodies.map(b=>b.r))
  gl.uniform1fv(sceneLoc('satGain[0]'),satelliteGains)
  // Trace in the nearest world's original terrain frame. Only the sky
  // catalogue and unbound ring particles stay in the inertial frame.
  const surfaceAxes=[
    ['solarAxes',0,identity],['mercuryAxes',1,identity],['venusAxes',2,identity],
    ['earthAxes',3,earthAxes],['marsAxes',4,marsAxes],['jupiterAxes',5,jupiterAxes],
    ['saturnAxes',6,saturnAxes],['uranusAxes',7,uranusAxes],['neptuneAxes',8,neptuneAxes],
    ['moonAxes',9,moonAxes]
  ]
  gl.uniform2f(sceneLoc('saturnSize'),saturnEquator,saturnPole)
  let surfaceProgram,surfaceLoc,venusRock
  const textures=[]
  const texture=(id,name)=>{
    gl.activeTexture(gl.TEXTURE0+id)
    gl.bindTexture(gl.TEXTURE_2D,textures[id]??=gl.createTexture())
    gl.uniform1i(sceneLoc(name),id)
  }
  texture(11,'randMap')
  const noise=new Uint8Array(256*256*2)
  let seed=7163
  for(let i=0;i<noise.length;i+=2){
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    const value=seed>>>24
    noise[i]=value
    const x=(i/2-37)&255,y=((i>>9)-17)&255
    noise[(x+256*y)*2+1]=value
  }
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RG8,256,256,0,gl.RG,gl.UNSIGNED_BYTE,noise)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR)
  const max=Math.min(gl.getParameter(gl.MAX_TEXTURE_SIZE),matchMedia('(pointer: coarse)').matches?2048:4096)
  for(let i=0;i<maps.length;i++){
    gl.uniform1i(sceneLoc(i===11?'mercuryDEM':'map'+i),mapUnit(i))
  }
  let revision=0,preview=[]
  const mapSizes=[]
  function bindMap(i,map){
    gl.activeTexture(gl.TEXTURE0+mapUnit(i))
    gl.bindTexture(gl.TEXTURE_2D,map)
  }
  function newMap(i){
    const map=gl.createTexture()
    bindMap(i,map)
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
    return map
  }
  function uploadMap(i,bitmap){
    const mono=i===0||i===4||i===9||i===10||i===11
    gl.texImage2D(gl.TEXTURE_2D,0,mono?gl.R8:gl.RGB8,mono?gl.RED:gl.RGB,gl.UNSIGNED_BYTE,bitmap)
    gl.generateMipmap(gl.TEXTURE_2D)
  }
  // Decode first, then replace all layers in one draw interval. A failed
  // request or shader leaves the current terrain and stream intact.
  async function installMaps(procedural,source,prepared,bake){
    const bitmaps=procedural?[]:prepared??await slicePreview(source)
    const next=maps.map((_,i)=>newMap(i))
    const sizes=maps.map((_,i)=>{
      if(!procedural)return [512,256]
      const w=i===0?2:[1,3,4,5,6,8,9,10,11].includes(i)?1024:512
      return [w,i===4||i===9?w:w/2]
    })
    try{
      if(procedural){
        generateMaps(gl,bake??shaderProgram(gl,sky+'\n'+source),next.map((map,i)=>[mapUnit(i),map,...sizes[i]]))
      }else{
        bitmaps.forEach((bitmap,i)=>{bindMap(i,next[i]);uploadMap(i,bitmap)})
      }
    }catch(error){
      next.forEach((map,i)=>{gl.deleteTexture(map);bindMap(i,textures[mapUnit(i)]||null)})
      throw error
    }finally{
      gl.useProgram(program)
      for(const bitmap of bitmaps)bitmap.close()
    }
    next.forEach((map,i)=>{
      const unit=mapUnit(i)
      if(textures[unit]&&textures[unit]!==preview[i])gl.deleteTexture(textures[unit])
      if(preview[i])gl.deleteTexture(preview[i])
      textures[unit]=map
      mapSizes[i]=sizes[i]
    })
    preview=next
    revision++
  }
  mark?.('setup')
  await installMaps(lite,base,previewTiles,liteBake)
  mark?.('maps')
  const dust=gl.createTexture()
  const dustWidth=Math.min(max,2048)
  generateMaps(gl,galaxyBake,[[0,dust,dustWidth,dustWidth/4]])
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
  const drawSky=createStarfield(gl,skyProgram,starProgram,dust,textures)
  gl.useProgram(program)
  // The solar atlas and Venus rock field are never visible in the same
  // pass. Share the last of WebGL 2's 16 guaranteed fragment texture units.
  texture(15,'solarMap')
  const solarMap=textures[15]
  const solarWidth=Math.min(max,2048)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
  generateMaps(gl,solarBake,[[15,solarMap,solarWidth,solarWidth/2]])
  gl.useProgram(program)
  const history=new History(),drawBloom=createBloom(gl,bloomProgram)
  const target=sceneTarget(gl,new URLSearchParams(location.search).get('hdr')!=='0',drawBloom.prepare)
  gl.useProgram(glass)
  const pass={shader:glass,loc:uniforms(glass)}
  gl.uniform1i(pass.loc('randMap'),11)
  gl.uniform1i(pass.loc('sceneColor'),15)
  gl.uniform1i(pass.loc('historyColor'),14)
  gl.uniform1i(pass.loc('bloomColor'),12)
  gl.useProgram(program)
  function resolveWindow(w,h,strength,f,shock,light,response,hud,fov,images,sample){
    const glow=drawBloom(w,h,images.hdr?images.current:null)
    gl.bindFramebuffer(gl.FRAMEBUFFER,null)
    gl.useProgram(pass.shader)
    gl.uniform1i(pass.loc('hdrScene'),images.hdr)
    gl.uniform1i(pass.loc('bloomActive'),!!glow)
    if(glow){
      gl.activeTexture(gl.TEXTURE0+12)
      gl.bindTexture(gl.TEXTURE_2D,glow)
    }
    gl.activeTexture(gl.TEXTURE0+14)
    gl.bindTexture(gl.TEXTURE_2D,images.previous||images.current)
    gl.activeTexture(gl.TEXTURE0+15)
    gl.bindTexture(gl.TEXTURE_2D,images.current)
    gl.uniform1f(pass.loc('previousFov'),images.reset?0:sample?.previousFov||0)
    if(sample?.rotation){
      gl.uniformMatrix3fv(pass.loc('previousView'),false,sample.rotation)
      gl.uniform3fv(pass.loc('translation'),sample.translation)
    }
    gl.uniform1f(pass.loc('strength'),strength)
    gl.uniform1f(pass.loc('alt'),f.alt)
    gl.uniform1f(pass.loc('fov'),fov)
    gl.uniform3fv(pass.loc('seat'),response.seat)
    const glint=[f.right,f.up,f.forward].map(v=>dot(v,light.glint))
    gl.uniform4fv(pass.loc('optics'),[...glint,light.cabin])
    gl.uniform4fv(pass.loc('instruments'),[hud&&!f.locked?1:0,f.power,1-f.damage,response.lamp])
    gl.uniform2f(pass.loc('size'),w,h)
    gl.uniform1i(pass.loc('nearID'),f.body.id)
    gl.uniform1f(pass.loc('fall'),f.fallProgress)
    gl.uniform1f(pass.loc('time'),f.time)
    gl.uniform4fv(pass.loc('incident'),[f.overload,shock,f.discharge[2],0])
    gl.drawArrays(gl.TRIANGLES,0,3)
    if(glow){
      gl.activeTexture(gl.TEXTURE0+12)
      gl.bindTexture(gl.TEXTURE_2D,textures[12])
      gl.activeTexture(gl.TEXTURE0+15)
    }
  }
  const fieldWidth=1024
  function prepareVenus(){
    const w=fieldWidth
    venusRock=gl.createTexture()
    generateMaps(gl,shaderProgram(gl,sky+'\n'+basalt),[[15,venusRock,w,w]])
    gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
    gl.bindTexture(gl.TEXTURE_2D,solarMap)
    // Below the opaque clouds, the sky, orbits and all other surfaces are
    // occluded. Keep the rock tracer out of the main program entirely.
    surfaceProgram=shaderProgram(gl,[sky,ground,landing,'#define VENUS_SURFACE',venus,main].join('\n'))
    surfaceLoc=uniforms(surfaceProgram)
    gl.uniform1i(surfaceLoc('venusRock'),15)
    gl.uniform1i(surfaceLoc('randMap'),11)
    gl.useProgram(program)
  }
  // Only the nearest planet can display local relief. Reuse the terrain
  // sampler for the detail atlases, including after a worker upload.
  const fields={}
  let lastMoon,moonMaterial
  // Only one outer satellite needs a detailed tile at a time. Its parent
  // keeps the usual gas-giant maps, including while the pilot is landed.
  function prepareField(id){
    if(fields[id])return
    const moon=bodies[id].primary
    if(moon){
      if(lastMoon){
        gl.deleteTexture(fields[lastMoon])
        delete fields[lastMoon]
        gl.deleteTexture(moonMaterial)
      }
      lastMoon=id
    }
    const source=moon?'#define MOON '+id+'\n'+satelliteField:id===4?marsField:earthField
    fields[id]=gl.createTexture()
    const w=fieldWidth
    const passes=[[13,fields[id],w,w]]
    if(moon){
      // The impact rocks and the outer moons are never local together.
      // Reuse unit 14 and discard the previous moon's material on travel.
      moonMaterial=gl.createTexture()
      const size=768
      passes.push([14,moonMaterial,size,size])
    }
    generateMaps(gl,shaderProgram(gl,sky+'\n'+source),passes)
    for(const [unit] of passes){
      gl.activeTexture(gl.TEXTURE0+unit)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
    }
    gl.useProgram(program)
    gl.uniform1i(sceneLoc('terrainMap'),13)
    if(moon)gl.uniform1i(sceneLoc('blockMap'),14)
  }
  let impacts=previewRelief(),blocks
  texture(13,'terrainMap')
  gl.texImage2D(gl.TEXTURE_2D,0,gl.RGB8,impacts.width,impacts.height,0,gl.RGB,gl.UNSIGNED_BYTE,impacts.data)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
  gl.generateMipmap(gl.TEXTURE_2D)
  function uploadTerrain(tiles){
    if(!tiles)return
    revision++
    impacts={data:tiles.impacts,width:1536,height:1536,stride:3}
    blocks={data:tiles.blocks,width:1024,height:1024,stride:3}
    function tile(id,name,size,data){
      texture(id,name)
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGB8,size,size,0,gl.RGB,gl.UNSIGNED_BYTE,data)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR_MIPMAP_LINEAR)
      gl.generateMipmap(gl.TEXTURE_2D)
    }
    tile(13,'terrainMap',1536,tiles.impacts)
    tile(14,'blockMap',1024,tiles.blocks)
    gl.uniform1i(sceneLoc('impactReady'),1)
  }
  // Only keep CPU copies of the current planet's elevation channels.
  // Reuse baked fields when a preview upgrades or a worker finishes.
  let groundCache
  function prepareGround(f){
    const body=f.body,id=body.id
    if(!f.nearGround){
      groundCache=null
      return
    }
    if(id===2&&!surfaceProgram)prepareVenus()
    if(id===3||id===4||body.primary)prepareField(id)
    const slot=id===1?11:id
    const size=body.primary?null:mapSizes[slot]
    if(groundCache?.body!==body){
      groundCache={body}
      if(id===2)groundCache.field=readField(gl,venusRock,fieldWidth,fieldWidth,[0,1,2])
      if(id===3||id===4||body.primary)groundCache.field=readField(gl,fields[id],fieldWidth,fieldWidth,id===3?[0,1]:[0,1,2])
    }
    if(id!==2&&!body.primary&&groundCache.size!==size){
      groundCache.size=size
      const texture=textures[mapUnit(slot)]
      groundCache.map=readField(gl,texture,...size,id===3?[0,2]:[0])
      if(id===9)groundCache.albedo=readField(gl,texture,size[0]>>2,size[1]>>2,[0],2)
      groundCache.sample=null
    }
    if(cratered(id)&&groundCache.blocks!==blocks){
      groundCache.blocks=blocks
      groundCache.sample=null
    }
    if((id===1||id===9)&&!groundCache.sample){
      groundCache.field=impacts
    }
    groundCache.sample??=terrainSampler(body,groundCache)
    f.bindTerrain(body,groundCache.sample)
  }
  // Never overwrite a preview. Rebinding it on eviction is synchronous,
  // even when the browser has discarded its decoded copy of the preview atlas.
  function release(i){
    const unit=mapUnit(i)
    if(textures[unit]===preview[i])return
    gl.deleteTexture(textures[unit])
    bindMap(i,textures[unit]=preview[i])
    mapSizes[i]=[512,256]
  }
  async function upgrade(i,request=load(i)){
    const batch=cache
    const img=await request
    if(batch!==cache)return
    if(!img||!batch.wanted.includes(i)){batch.finish(i);return}
    let bitmap
    try{
      const w=Math.min(max,img.width)
      bitmap=await createImageBitmap(img,{resizeWidth:w,resizeHeight:Math.round(w*img.height/img.width)})
    }catch(error){
      batch.finish(i)
      console.warn('Bitmap unavailable. Keeping preview.',maps[i],error)
      return
    }
    try{
      if(batch!==cache||!batch.finish(i))return
      textures[mapUnit(i)]=newMap(i)
      mapSizes[i]=[bitmap.width,bitmap.height]
      uploadMap(i,bitmap)
      revision++
    }finally{bitmap.close()}
  }
  async function stream(batch){
    while(batch===cache){
      const i=batch.next()
      if(i===undefined)return
      await upgrade(i)
    }
  }
  mark?.('atlases')
  let terrainReady=initialTerrain?.then(uploadTerrain)
  const startup=[]
  if(startSlot!==null){
    cache.pending.add(startSlot)
    startup.push(upgrade(startSlot,startImages))
  }
  if(terrainReady&&initialFlight.alt<275)startup.push(terrainReady)
  if(initialFlight?.body.id===2)prepareVenus()
  if(initialFlight?.body.id===3&&initialFlight.alt<250)prepareField(3)
  if(initialFlight?.body.id===4)prepareField(4)
  if(startup.length)await boundedWait(Promise.all(startup))
  let firstDraw=true
  function requestMaps(f){
    if(!terrainReady&&(cratered(f.body.id)||cratered(f.target.id)))terrainReady=impactTerrain().then(uploadTerrain)
    if(lite||!cache.select(f,release)&&!firstDraw)return
    const batch=cache
    const fillQueue=()=>{
      if(batch!==cache)return
      const available=2-batch.pending.size
      for(let i=0;i<available;i++)stream(batch)
    }
    // Present the preview before starting nonessential image requests.
    if(firstDraw)requestAnimationFrame(fillQueue)
    else fillQueue()
    firstDraw=false
  }
  // Use unit spheres with camera-relative centers to preserve precision at
  // interplanetary distances. Altitude is passed separately near touchdown.
  const resolution=new Resolution()
  function render(f,options,dt,hud=true){
    if(!surfaceProgram&&(f.target.id===2||f.body.id===2&&f.alt<30*f.body.r))prepareVenus()
    if(f.body.id===3&&f.alt<250)prepareField(3)
    if(f.body.id===4||f.body.primary)prepareField(f.body.id)
    prepareGround(f)
    const w=Math.max(1,canvas.clientWidth),h=Math.max(1,canvas.clientHeight)
    const ringEye=ringPosition(f.pos,f.world)
    const nearIce=f.body.id===6&&Math.abs(ringEye[1])<50&&ringDensity(Math.hypot(ringEye[0],ringEye[2]))>0
    const pixels=resolution.budget(f,options.quality,dt,nearIce,w*h*devicePixelRatio**2)
    const advance=flightDelta(dt)
    const fidelity=resolution.detail(pixels,advance)
    const factor=Math.min(devicePixelRatio,Math.sqrt(pixels/w/h))
    if(canvas.width!==Math.round(w*factor)||canvas.height!==Math.round(h*factor)){
      canvas.width=Math.round(w*factor);canvas.height=Math.round(h*factor)
      gl.viewport(0,0,canvas.width,canvas.height)
    }
    const response=cockpit.update(f,advance,options.searchlight,reduced.matches)
    const fov=options.fov*(1+response.seat[2])
    const fall=f.fallProgress
    const flash=f.phase==='impact'?f.elapsed/2.3:0
    const discharge=f.deepAtmosphere?f.discharge:null
    const shock=fall?failure(f).shock:0
    const shake=shock*.047+(discharge ? .001*f.heat+fall**3*.022+discharge[2]*.007 : fall**2*.055+flash*.1+f.heat*.0025)
    const buffeting=f.gust*.008*Math.sin(14.3*f.time)
    const forward=f.forward.map((v,i)=>v+(Math.random()-.5)*shake+buffeting*f.right[i])
    const insideVenus=f.body.id===2&&f.alt<=66
    const basis=[...f.right,...f.up,...forward]
    if(!insideVenus&&(f.body.id!==0||f.alt>100)&&(!f.deepAtmosphere||f.alt>45)){
      drawSky(basis,fov,canvas.width,canvas.height,mapSizes[0])
      gl.useProgram(program)
    }
    const sample=history.sample(f,[f.right,f.up,forward],fov,canvas.width,canvas.height,dt,
      options.antialias!=='off'&&options.quality!=='low'&&!nearIce,revision)
    const images=target(canvas.width,canvas.height,!!sample,nearIce,solarMap,options.quality==='low')
    const loc=insideVenus?surfaceLoc:sceneLoc
    if(insideVenus){
      gl.activeTexture(gl.TEXTURE0+15)
      gl.bindTexture(gl.TEXTURE_2D,venusRock)
      gl.useProgram(surfaceProgram)
    }
    gl.uniform1i(loc('hdrScene'),images.hdr)
    const light=meter.update(f,fov,w/h,advance)
    const local=v=>localVector(f.body,v)
    const normal=local(f.normal)
    if(f.body.id===3&&f.alt<98)gl.uniform1i(loc('openOcean'),openOcean(groundCache?.map,normal))
    const frame=(id,axes)=>id===f.body.id?axes:axes.map(v=>local(worldVector(f.world[id],v)))
    gl.uniformMatrix3fv(loc('view'),false,[f.right,f.up,forward].flatMap(local))
    gl.uniformMatrix3fv(loc('landingFrame'),false,response.frame)
    gl.uniform4fv(loc('engines'),response.engines)
    gl.uniform1f(loc('subpixel'),sample?.shift||0)
    gl.uniform1f(loc('searchlight'),response.lamp)
    if(insideVenus)gl.uniform3fv(loc('venusUp'),normal)
    else{
      const {world}=f
      for(const [name,id,axes] of surfaceAxes)gl.uniformMatrix3fv(loc(name),false,frame(id,axes).flat())
      gl.uniformMatrix3fv(loc('satelliteFrames[0]'),false,world.slice(10).flatMap(b=>frame(b.id,b.landscape).flat()))
      gl.uniform3fv(loc('neptunePole'),local(neptunePole))
      // The near tracer adds the elevation under the eye to clearance itself.
      gl.uniform1f(loc('skySun'),light.skySun)
      gl.uniform3fv(loc('center'),world.flatMap(b=>b.id===0&&light.projected
        ?scale(local(light.sun),1/Math.sin(light.radius))
        :b===f.body&&f.hasTerrain
        ?scale(normal,-1-f.alt/b.r):scale(local(sub(b.pos,f.pos)),1/b.r)))
      const eye=localVector(world[6],sub(f.pos,world[6].pos))
      gl.uniform3fv(loc('ringEye'),saturnAxes.map(axis=>dot(axis,eye)))
    }
    gl.uniform3fv(loc('sun'),local(sub(f.world[0].pos,f.pos)))
    gl.uniform4fv(loc('photometry'),[light.gain,light.starlight,light.light,light.scene])
    gl.uniform4fv(loc('crescent'),[...local(light.glint),light.gap])
    gl.uniform3fv(loc('groundX'),scale(normal,f.body.r).map(x=>x%512))
    gl.uniform2f(loc('size'),canvas.width,canvas.height)
    gl.uniform1i(loc('nearID'),f.body.id)
    gl.uniform1i(loc('detail'),pixels<850000?0:1)
    if(f.body.id===3)gl.uniform1f(loc('cloudDetail'),fidelity)
    if(discharge){
      gl.uniform1f(loc('depthKm'),f.depth)
      gl.uniform3fv(loc('lightning'),discharge)
    }
    const field=fields[f.body.id]||textures[13]
    if(field&&(f.body.id===3||cratered(f.body.id)||f.body.primary)){
      gl.activeTexture(gl.TEXTURE0+13)
      gl.bindTexture(gl.TEXTURE_2D,field)
    }
    if(f.body.primary){
      gl.activeTexture(gl.TEXTURE0+14)
      gl.bindTexture(gl.TEXTURE_2D,moonMaterial)
      gl.uniform4fv(loc('satTile[0]'),satelliteTiles(f.body,normal))
      // Send the actual height above the sphere in double-precision local
      // coordinates. Clearance alone would bob over every intervening ridge.
      gl.uniform1f(loc('satAltitude'),len(sub(f.pos,f.body.pos))-f.body.r)
    }else if(cratered(f.body.id)){
      const {pole,tangent,tiles,uv,basinOrigin}=impactFrame(normal,f.body)
      gl.uniform2fv(loc('impactUV'),uv)
      gl.uniform2fv(loc('basinOrigin'),basinOrigin)
      gl.uniform3fv(loc('impactPole'),pole)
      gl.uniform3fv(loc('impactEast'),tangent)
      gl.uniform4fv(loc('impactTile[0]'),tiles)
    }else if(insideVenus&&f.alt<42||f.body.id===3&&f.alt<120){
      // Reduce planet-fixed coordinates in double precision before sampling
      // centimetre-scale joints. Integer phase wraps are seamless on all axes.
      const tiles=(insideVenus?venusWidths:earthWidths).flatMap(w=>[...normal.map(x=>(x*f.body.r/w)%1),1/w])
      gl.uniform4fv(loc(insideVenus?'venusTile[0]':'earthTile[0]'),tiles)
    }
    for(const [k,v] of Object.entries({fov,time:f.time,alt:f.alt,fall,flash,heat:f.heat,warp:clamp(f.speed/900000)})){
      gl.uniform1f(loc(k),v)
    }
    const resolveWeight=discharge?clamp((1050-f.alt)/670)*clamp((18-f.depth)/17):0
    gl.drawArrays(gl.TRIANGLES,0,3)
    if(nearIce){
      drawIce(ringEye,f,fov,canvas.width,canvas.height,fidelity)
      gl.useProgram(program)
    }
    resolveWindow(canvas.width,canvas.height,resolveWeight,f,shock,light,response,hud,fov,images,sample)
    drawCabin(f,canvas.width/canvas.height,shock,light.cabin,response.seat)
    gl.useProgram(program)
    gl.bindTexture(gl.TEXTURE_2D,solarMap)
    gl.activeTexture(gl.TEXTURE0+14)
    gl.bindTexture(gl.TEXTURE_2D,textures[14]||null)
    requestMaps(f)
    return fov
  }
  // Several physics ticks can fall between draws during boosted entry.
  // Attach on the first local tick, even on a slow GPU.
  render.setTextureMode=async next=>{
    const procedural=next==='lite'
    if(lite===procedural)return
    await installMaps(procedural,await (procedural?shaderSource('lite'):image('preview.webp')))
    // Retire outstanding jobs before requesting the new world's layers.
    cache=new MapCache()
    lite=procedural
    firstDraw=true
  }
  render.prepareGround=prepareGround
  mark?.('startup')
  if(initialFlight)prepareGround(initialFlight)
  mark?.('ground')
  return render
}
