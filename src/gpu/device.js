import {fields} from './layout.js'
import {pipeline} from './programs.js'
import {t} from '../i18n.js'

// Only localized errors should reach the loader. Keep raw driver logs in the console.
export class GraphicsError extends Error{
  constructor(key,values){super(t(key,values))}
}

const offsets={}
let words=0
for(const [name,[type,count]] of Object.entries(fields)){
  offsets[name]=words
  words+=count*(type==='mat3x3f'?12:4)
}

export function pack(values){
  const data=new Float32Array(words)
  const integers=new Int32Array(data.buffer)
  for(const [name,value] of Object.entries(values)){
    const [type,count]=fields[name]
    let at=offsets[name]
    if(type==='i32'||type==='bool')integers[at]=Number(value)
    else if(type==='f32')data[at]=value
    else if(type==='mat3x3f'||type==='vec3f'&&count>1){
      for(let i=0;i<value.length;i+=3,at+=4){
        data[at]=value[i];data[at+1]=value[i+1];data[at+2]=value[i+2]
      }
    }else data.set(value,at)
  }
  return data
}

export async function timed(promise,name,ms=30000){
  let timer
  try{
    return await Promise.race([promise,new Promise((_,reject)=>{
      timer=setTimeout(()=>reject(new GraphicsError('gpuTimeout',{name})),ms)
    })])
  }finally{clearTimeout(timer)}
}

const sessions=new WeakMap()
export function session(canvas){
  if(!sessions.has(canvas))sessions.set(canvas,connect(canvas))
  return sessions.get(canvas)
}

async function connect(canvas){
  const adapter=await timed(navigator.gpu?.requestAdapter({powerPreference:'high-performance'}),'GPU')
  if(!adapter)throw new GraphicsError('needWebGPU')
  const device=await timed(adapter.requestDevice(),'GPU')
  const context=canvas.getContext('webgpu')
  if(!context)throw new GraphicsError('needWebGPU')
  const format=navigator.gpu.getPreferredCanvasFormat()
  context.configure({device,format,alphaMode:'opaque'})
  canvas.dataset.renderer='webgpu'
  const programs={},jobs=new Map(),buffers=new Map()
  let failure
  function fail(reason){
    if(failure)return
    failure=reason instanceof GraphicsError?reason:new GraphicsError('gpuLost')
    console.error(reason)
    canvas.dispatchEvent(new CustomEvent('graphicsfailure',{detail:failure}))
  }
  device.lost.then(info=>fail(info.message))
  device.addEventListener('uncapturederror',e=>fail(e.error))
  function check(){if(failure)throw failure}
  function compile(key){
    if(!jobs.has(key)){
      jobs.set(key,timed(pipeline(device,key,format),key).then(result=>{
        check()
        programs[key]=result
      }).catch(error=>{
        console.error(key,error)
        throw error instanceof GraphicsError?error:new GraphicsError('gpuPipeline',{name:key})
      }))
    }
    return jobs.get(key)
  }
  const samplers=[{}, {addressModeU:'repeat'}, {addressModeU:'repeat',addressModeV:'repeat'}]
    .map(options=>device.createSampler({minFilter:'linear',magFilter:'linear',mipmapFilter:'linear',...options}))
  function uniforms(key,values){
    if(!buffers.has(key))buffers.set(key,device.createBuffer({
      label:key,size:words*4,usage:GPUBufferUsage.UNIFORM|GPUBufferUsage.COPY_DST
    }))
    const buffer=buffers.get(key)
    device.queue.writeBuffer(buffer,0,pack(values))
    return buffer
  }
  function texture(label,w,h,format='rgba8unorm',mips=false){
    const usage=GPUTextureUsage.RENDER_ATTACHMENT|(format==='depth24plus'?0:
      GPUTextureUsage.TEXTURE_BINDING|GPUTextureUsage.COPY_DST|GPUTextureUsage.COPY_SRC)
    const image=device.createTexture({label,format,size:[w,h],usage,
      mipLevelCount:mips?1+Math.floor(Math.log2(Math.max(w,h))):1})
    return {image,view:image.createView(),destroy:()=>image.destroy()}
  }
  function pass(encoder,outputs,depth,load=false){
    return encoder.beginRenderPass({
      colorAttachments:outputs.map(view=>({view,loadOp:load?'load':'clear',storeOp:'store'})),
      depthStencilAttachment:depth?{view:depth,depthClearValue:1,depthLoadOp:'clear',depthStoreOp:'discard'}:undefined
    })
  }
  function draw(pass,key,buffer,inputs={},vertices=3,instances=1){
    const {program,names,layout}=programs[key]
    const resources=[{buffer},...samplers,...names.map(name=>{
      if(!inputs[name])throw Error(key+' needs '+name)
      return inputs[name]
    })]
    const entries=resources.map((resource,binding)=>({binding,resource}))
    pass.setPipeline(program)
    pass.setBindGroup(0,device.createBindGroup({layout,entries}))
    pass.draw(vertices,instances)
  }
  function quad(encoder,key,buffer,inputs,output){
    const p=pass(encoder,[output])
    draw(p,key,buffer,inputs)
    p.end()
  }
  const submit=encoder=>device.queue.submit([encoder.finish()])
  const ready=async()=>{await timed(device.queue.onSubmittedWorkDone(),'GPU');check();return true}
  return {device,context,compile,programs,uniforms,texture,pass,draw,quad,submit,ready,check,fail}
}

export async function backdrop(canvas,signal){
  const gpu=await session(canvas)
  await gpu.compile('title')
  if(signal.aborted)return
  function draw(){
    const w=canvas.clientWidth,h=canvas.clientHeight
    const scale=Math.min(devicePixelRatio,Math.sqrt(2700000/(w*h)))
    canvas.width=Math.max(1,Math.round(w*scale))
    canvas.height=Math.max(1,Math.round(h*scale))
    const portrait=w<720&&h>540||h>=800&&h>=w
    const r=portrait?Math.min(w*.32,h*.144):Math.min(w*.254,h*.365)
    const buffer=gpu.uniforms('title',{size:[canvas.width,canvas.height],planet:[portrait?.69:.792,portrait?.843:.517,r*scale]})
    const encoder=gpu.device.createCommandEncoder()
    gpu.quad(encoder,'title',buffer,{},gpu.context.getCurrentTexture().createView())
    gpu.submit(encoder)
  }
  draw()
  window.addEventListener('resize',draw,{signal})
}
