import {fields} from './layout.js'
import {bodies} from '../flight.js'
import {satelliteGains} from '../terrain.js'

const rocks='mercury moon mars craters'
const rings='saturn saturn-rings neptune uranus'
const giants=rings+' jet-deck jupiter saturn-clouds neptune-clouds uranus-clouds'
const terrain='ground landing '
const modules={
  title:'title',mip:'mip',bloom:'bloom',cabin:'cabin',wreck:'film wreck',ice:'ice',
  stars:'starfield',sky:'galaxy-sky',resolve:'sky film glass jupiter-resolve',
  galaxy:'sky galaxy',solar:'sky solar-bake',lite:'sky lite',
  jetField:'sky jet-field',regolith:'sky regolith',earthField:'sky earth-field',marsField:'sky mars-field',
  venusField:'sky venus-rock',moonField:'sky satellite-field',
  visibility:'sky ray saturn venus sun halo visibility',
  rockyDisk:'sky ray hit '+rocks+' rockyDisk',
  venusDisk:'sky ray hit venus venusDisk',
  giantDisk:'sky ray hit '+giants+' giantDisk',
  outerDisk:'sky ray hit io satellite outerDisk',
  rings:'sky ray hit '+rings+' mars rings',
  earth:'sky ray hit '+terrain+'earth earth-terrain earth-pass',
  rock:'sky ray hit '+terrain+rocks+' impact rock-pass',
  moon:'sky ray hit '+terrain+'io satellite satellite-local moon-pass',
  venus:'sky ray '+terrain+'venus venus-local venus-pass',
  storm:'sky ray '+giants+' jupiter-storm saturn-skim polar-haze neptune-jet giant storm-pass',
  plunge:'sky ray sun solar-pass',finish:'sky film finish'
}
export const programs=Object.keys(modules)
const model=['stars','cabin','ice','wreck']
const depth=['cabin','ice','wreck']
const display=['title','resolve','cabin','wreck']
const half=['visibility','rockyDisk','venusDisk','giantDisk','outerDisk','rings','earth','rock','moon','venus','storm','plunge','finish','ice','bloom']
const add={operation:'add',srcFactor:'one',dstFactor:'one'}
const samplers=['clamped','globe','tiled']
// Declare bindings per pipeline, including shared helper functions. No pass
// relies on optional float32 filtering or the adapter's extended limits.
const noise=['randMap']
const bindings={
  mip:['sourceImage'],bloom:['sourceImage','fineImage'],cabin:['sceneColor'],wreck:['sceneColor'],ice:['randomMap'],
  stars:['dust'],sky:['survey','dust'],resolve:['randMap','sceneColor','historyColor','bloomColor'],
  galaxy:noise,solar:noise,lite:noise,jetField:noise,regolith:noise,earthField:noise,marsField:noise,venusField:noise,moonField:noise,
  visibility:['map0','map2','randMap','solarMap'],
  rockyDisk:['map1','map4','map9','mercuryDEM','randMap','terrainMap','intersections'],
  venusDisk:['map2','randMap','intersections'],
  giantDisk:['map5','map6','map7','jetMap','randMap','intersections'],
  outerDisk:['randMap','intersections'],
  rings:['map4','randMap','intersections','exterior'],
  earth:['map3','map8','map10','randMap','terrainMap','intersections','exterior'],
  rock:['map0','map1','map4','map9','mercuryDEM','randMap','terrainMap','blockMap','regolithMap','intersections','exterior'],
  moon:['randMap','terrainMap','blockMap','intersections','exterior'],
  venus:['map2','randMap','terrainMap','venusRock','exterior'],
  storm:['map5','map6','map7','jetMap','randMap','exterior'],
  plunge:['randMap','solarMap','exterior'],finish:['randMap','exterior']
}
const sources=new Map()
function source(name){
  if(!sources.has(name)){
    const job=name==='title'||name==='lite'
      ?fetch(new URL(name+'.wgsl',import.meta.url)).then(r=>r.ok?r.text():null)
      :import('./sources.js').then(m=>m.sceneShader(name))
    sources.set(name,job.then(text=>{
      if(!text)throw Error('Missing shader '+name)
      return text
    }))
  }
  return sources.get(name)
}

const members=Object.entries(fields).map(([name,[type,n]])=>{
  const value=type==='bool'?'i32':type
  return '  @align(16) '+name+': '+(n===1?value:'array<'+value+','+n+'>')+','
})
const globals=`
struct Frame {
${members.join('\n')}
}
@group(0) @binding(0) var<uniform> uFrame: Frame;
@group(0) @binding(1) var clamped: sampler;
@group(0) @binding(2) var globe: sampler;
@group(0) @binding(3) var tiled: sampler;
const radii = array<f32,14>(${bodies.map(b=>b.r).join(',')});
const ioCount = ${fields.ioVents[1]};
const satGain = array<f32,5>(${satelliteGains.join(',')});
var<private> screen: vec2f;
var<private> pixel: vec4f;
var<private> fragCoord: vec4f;
fn wrap1(x:f32,n:f32)->f32 { return x-floor(x/n)*n; }
fn wrap2(x:vec2f,n:vec2f)->vec2f { return x-floor(x/n)*n; }
fn chooseAxes(a:mat3x3f,b:mat3x3f,chooseB:bool)->mat3x3f {
  if(chooseB){return b;}
  return a;
}
`
function fullscreen(key){
  const present=display.includes(key)
  const geometry=key==='visibility'
  return `
struct Quad { @builtin(position) pos: vec4f, @location(0) plane: vec2f }
@vertex fn vertex(@builtin(vertex_index) i:u32) -> Quad {
  let p=vec2f(select(-1.,3.,i==1u),select(-1.,3.,i==2u));
  return Quad(vec4f(p.x,${present?'':'-'}p.y,0.,1.),p);
}
${geometry?'struct Scene { @location(0) color:vec4f, @location(1) hit:vec4f }':''}
@fragment fn fragment(input:Quad) -> ${geometry?'Scene':'@location(0) vec4f'} {
  screen=input.plane;
  fragCoord=input.pos;
  ${present?'fragCoord.y=uFrame.size.y-fragCoord.y;':''}
  main();
  return ${geometry?'Scene(pixel,geometry)':'pixel'};
}
`
}
export async function shader(key){
  const blocks=await Promise.all(modules[key].split(' ').map(source))
  const body=blocks.join('\n')
  const names=bindings[key]||[]
  const bind=names.map((name,i)=>'@group(0) @binding('+(4+i)+') var '+name+': texture_2d<f32>;')
  const code=[globals,...bind,body,model.includes(key)?'':fullscreen(key)].join('\n')
  return {code,names}
}

export async function pipeline(device,key,format){
  const {code,names}=await shader(key)
  const module=device.createShaderModule({label:key,code})
  const entries=[
    {binding:0,visibility:3,buffer:{type:'uniform'}},
    ...samplers.map((_,i)=>({binding:i+1,visibility:3,sampler:{}})),
    ...names.map((name,i)=>({binding:i+4,visibility:3,texture:{
      sampleType:name==='intersections'?'unfilterable-float':'float'
    }}))
  ]
  const layout=device.createBindGroupLayout({label:key,entries})
  const target={format:display.includes(key)?format:half.includes(key)?'rgba16float':'rgba8unorm'}
  if(key==='stars')target.blend={color:add,alpha:add}
  // The solid wreck writes alpha one. Its two luminous sprites add light
  // to the resolved sky or metal underneath without a dark fringe.
  if(key==='wreck')target.blend={color:{srcFactor:'one',dstFactor:'one-minus-src-alpha'},alpha:add}
  const targets=[target]
  if(key==='visibility')targets.push({format:'rgba32float'})
  const buffers=key==='stars'?[{arrayStride:24,stepMode:'instance',attributes:[
    {shaderLocation:0,offset:0,format:'float32x3'},{shaderLocation:1,offset:12,format:'float32x3'}
  ]}]:[]
  const descriptor={
    label:key,layout:device.createPipelineLayout({bindGroupLayouts:[layout]}),
    vertex:{module,entryPoint:'vertex',buffers},
    fragment:{module,entryPoint:'fragment',targets},
    primitive:{topology:['stars','ice','cabin'].includes(key)?'triangle-strip':'triangle-list'}
  }
  if(depth.includes(key))descriptor.depthStencil={format:'depth24plus',depthWriteEnabled:true,depthCompare:'less'}
  try{
    const program=await device.createRenderPipelineAsync(descriptor)
    return {program,names,layout,key}
  }catch(error){
    const lines=code.split('\n')
    const {messages}=await module.getCompilationInfo()
    for(const m of messages)console.error(key,m.lineNum,m.message,lines[m.lineNum-1])
    throw error
  }
}
