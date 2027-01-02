import {maps,mapFile,initialMap,MapCache} from '../resources.js'
import {terrainSampler,previewRelief} from '../terrain.js'

export const rocky=id=>id===1||id===4||id===9

async function bitmap(path){
  const image=new Image()
  image.src=new URL('../../textures/'+path,import.meta.url).href
  await image.decode()
  return createImageBitmap(image)
}

// Transfer a completed elevation atlas once. No synchronous GPU reads in
// the flight loop. Row padding is not part of the collision sampler.
async function snapshot(gpu,texture,channels,mipLevel=0){
  const {device}=gpu
  const width=texture.width>>mipLevel,height=texture.height>>mipLevel
  const bytesPerRow=Math.ceil(width/64)*256
  const buffer=device.createBuffer({size:height*bytesPerRow,usage:GPUBufferUsage.COPY_DST|GPUBufferUsage.MAP_READ})
  try{
    const encoder=device.createCommandEncoder()
    encoder.copyTextureToBuffer({texture,mipLevel},{buffer,bytesPerRow},[width,height])
    gpu.submit(encoder)
    await buffer.mapAsync(GPUMapMode.READ)
    const rgba=new Uint8Array(buffer.getMappedRange())
    const stride=channels.length,data=new Uint8Array(width*height*stride)
    for(let y=0,k=0;y<height;y++){
      for(let p=y*bytesPerRow;p<y*bytesPerRow+width*4;p+=4){
        data[k++]=rgba[p+channels[0]]
        if(stride>1)data[k++]=rgba[p+channels[1]]
        if(stride>2)data[k++]=rgba[p+channels[2]]
      }
    }
    return {width,height,stride,data}
  }finally{buffer.destroy()}
}

export function atlases(gpu){
  const {device,uniforms,quad,texture,submit}=gpu
  const empty=uniforms('empty',{})
  const noise=texture('noise',256,256,'rg8unorm')
  const data=new Uint8Array(256*256*2)
  let seed=7163
  for(let i=0;i<data.length;i+=2){
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    const x=(i/2-37)&255,y=((i>>9)-17)&255
    data[i]=data[(x+256*y)*2+1]=seed>>>24
  }
  device.queue.writeTexture({texture:noise.image},data,{bytesPerRow:512},[256,256])
  function mipmaps(tex,encoder=device.createCommandEncoder()){
    const level=baseMipLevel=>tex.image.createView({baseMipLevel,mipLevelCount:1})
    let src=level(0)
    for(let i=1;i<tex.image.mipLevelCount;i++){
      const dst=level(i)
      quad(encoder,'mip',empty,{sourceImage:src},dst)
      src=dst
    }
    submit(encoder)
    return tex
  }
  function bake(key,w,h,layer=0,moonId=0){
    const tex=texture(key,w,h,'rgba8unorm',true)
    const encoder=device.createCommandEncoder()
    const view=tex.image.createView({mipLevelCount:1})
    quad(encoder,key,uniforms('bake',{layer,moonId}),{randMap:noise.view},view)
    return mipmaps(tex,encoder)
  }
  function upload(field){
    const {width,height,data}=field
    const tex=texture('relief',width,height,'rgba8unorm',true)
    const rgba=new Uint8Array(width*height*4)
    for(let i=0,j=0;i<data.length;i+=3,j+=4){
      rgba[j]=data[i];rgba[j+1]=data[i+1];rgba[j+2]=data[i+2];rgba[j+3]=255
    }
    device.queue.writeTexture({texture:tex.image},rgba,{bytesPerRow:width*4},[width,height])
    tex.field=field
    return mipmaps(tex)
  }
  let revision=0,cache,base=[],active=[],lite
  let impacts=upload(previewRelief()),debris,worker,regolith,materialJob
  const fields=new Map(),pending=new Map()
  function craters(){
    worker??=new Promise((resolve,reject)=>{
      const job=new Worker(new URL('../mercury-worker.js',import.meta.url),{type:'module'})
      job.onmessage=({data})=>data.error?reject(Error(data.error)):resolve(data)
      job.onerror=job.onmessageerror=e=>reject(Error(e.message))
    }).then(result=>{
      const previous=impacts
      impacts=upload({data:result.impacts,width:1536,height:1536,stride:3})
      debris=upload({data:result.blocks,width:1024,height:1024,stride:3})
      previous.destroy()
      revision++
    }).catch(e=>console.warn('Keeping preview relief',e))
    return worker
  }
  async function buildField(id){
    const key=id===2?'venusField':id===3?'earthField':id===4?'marsField':'moonField'
    await gpu.compile(key)
    const tex=bake(key,1024,1024,0,id)
    if(id>=10)tex.material=bake(key,768,768,1,id)
    tex.field=await snapshot(gpu,tex.image,id===3?[0,1]:[0,1,2])
    fields.set(id,tex)
    revision++
  }
  function prepare(id){
    const work=[]
    if(rocky(id)){
      // Prepare geometry independently so a material failure cannot disable landing.
      materialJob??=gpu.compile('regolith').then(()=>{
        regolith=bake('regolith',1024,1024)
        revision++
      }).catch(error=>console.warn('Keeping base rock material',error))
      work.push(craters(),materialJob)
    }
    if(id===2||id===3||id===4||id>=10){
      if(!pending.has(id))pending.set(id,buildField(id))
      work.push(pending.get(id))
    }
    return Promise.all(work)
  }
  async function tile(i,source,preview=false){
    let tex
    if(source){
      const w=preview?512:source.width
      const h=preview?256:source.height
      const origin=preview?[i%3*w,Math.floor(i/3)*h]:[0,0]
      tex=texture(maps[i],w,h,'rgba8unorm',true)
      device.queue.copyExternalImageToTexture({source,origin},{texture:tex.image},[w,h])
      mipmaps(tex)
    }else{
      const w=i===0?2:[2,7].includes(i)?512:1024
      tex=bake('lite',w,i===4||i===9?w:w/2,i)
    }
    if([3,4,9,11].includes(i))tex.map=await snapshot(gpu,tex.image,i===3?[0,2]:[0])
    if(i===9)tex.albedo=await snapshot(gpu,tex.image,[0],2)
    return tex
  }
  async function install(mode){
    const procedural=mode==='lite'
    if(lite===procedural)return
    if(procedural)await gpu.compile('lite')
    const atlas=procedural?null:await bitmap('preview.webp')
    try{
      const next=await Promise.all(maps.map((_,i)=>tile(i,atlas,true)))
      gpu.check()
      for(const tex of new Set([...base,...active]))tex.destroy()
      base=next
      active=next.slice()
      cache=new MapCache()
      lite=procedural
      revision++
    }finally{atlas?.close()}
  }
  async function upgrade(batch,i){
    let source,next
    try{
      source=await bitmap(mapFile(i))
      if(batch===cache&&batch.wanted.includes(i))next=await tile(i,source)
    }catch(error){console.warn('Keeping preview',maps[i],error)}
    finally{source?.close()}
    if(batch!==cache||!batch.finish(i)){next?.destroy();return}
    if(next){active[i]=next;revision++}
  }
  async function stream(batch){
    while(batch===cache){
      const i=batch.next()
      if(i===undefined)return
      await upgrade(batch,i)
    }
  }
  function request(f){
    if(lite)return
    if(!cache.select(f,i=>{
      // A failed upgrade is marked resident to avoid a request loop.
      if(active[i]===base[i])return
      active[i].destroy()
      active[i]=base[i]
      revision++
    })&&cache.started)return
    cache.started=true
    const available=2-cache.pending.size
    for(let i=0;i<available;i++)stream(cache)
  }
  let ground
  function prepareGround(f){
    const {body}=f,id=body.id
    if(!f.nearGround){ground=null;return}
    const tile=id===1?active[11]:[3,4,9].includes(id)?active[id]:null
    const field=(id===1||id===9?impacts:fields.get(id))?.field
    if(!field)return
    const blocks=rocky(id)?debris?.field:null
    if(ground?.body!==body||ground.tile!==tile||ground.field!==field||ground.blocks!==blocks){
      const data={field,map:tile?.map,albedo:tile?.albedo,blocks}
      ground={body,tile,field,blocks,sample:terrainSampler(body,data)}
    }
    f.bindTerrain(body,ground.sample)
  }
  let dust,solarMap,jetMap
  async function init(mode,f){
    await Promise.all(['galaxy','solar','jetField'].map(gpu.compile))
    jetMap=bake('jetField',1024,1024).view
    dust=bake('galaxy',2048,512).view
    solarMap=bake('solar',2048,1024).view
    await Promise.all([install(mode),f.nearGround?prepare(f.body.id):null])
    const slot=initialMap(f,mode)
    if(slot!==null){
      cache.select(f)
      cache.pending.add(slot)
      await upgrade(cache,slot)
    }
    prepareGround(f)
  }
  function views(id){
    const input={randMap:noise.view,randomMap:noise.view,dust,solarMap,jetMap,survey:active[0].view,
      regolithMap:regolith?.view||impacts.view,
      terrainMap:impacts.view,blockMap:debris?.view||impacts.view,venusRock:fields.get(2)?.view||impacts.view}
    for(let i=1;i<active.length;i++)input[i===11?'mercuryDEM':'map'+i]=active[i].view
    if(id>=10&&fields.has(id))input.blockMap=fields.get(id).material.view
    if(fields.has(id))input.terrainMap=fields.get(id).view
    return input
  }
  return {init,prepare,request,install,views,prepareGround,
    get ready(){return !!debris},get hasRegolith(){return !!regolith},
    get revision(){return revision},get earth(){return active[3].map}}
}
