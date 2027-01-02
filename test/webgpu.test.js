import test from 'node:test'
import assert from 'node:assert/strict'
import {readFile} from 'node:fs/promises'
import {setImmediate} from 'node:timers/promises'
import {GraphicsError,pack,timed,session} from '../src/gpu/device.js'
import {fields} from '../src/gpu/layout.js'
import {shader,programs} from '../src/gpu/programs.js'
import {closePass,GPUFrameQueue} from '../src/gpu/render.js'

test('An unavailable WebGPU adapter fails before requesting a canvas context',async t=>{
  t.mock.getter(globalThis,'navigator',()=>({gpu:{requestAdapter:async()=>null}}))
  const canvas={getContext(){assert.fail('No adapter')}}
  await assert.rejects(session(canvas),GraphicsError)
})

test('WGSL frame layout preserves signed IDs, flags, mat3 columns and vec3 array stride',()=>{
  const data=pack({alt:12.5,nearID:9,firstRow:-3,hdrScene:true,regolithReady:true,center:[1,2,3,4,5,6],
    view:[1,2,3,4,5,6,7,8,9],satelliteFrames:Array.from({length:36},(_,i)=>i+1)})
  const ints=new Int32Array(data.buffer)
  let at=0
  for(const [name,[type,count]] of Object.entries(fields)){
    if(name==='alt')assert.equal(data[at],12.5)
    if(name==='nearID')assert.equal(ints[at],9)
    if(name==='firstRow')assert.equal(ints[at],-3)
    if(name==='hdrScene'||name==='regolithReady')assert.equal(ints[at],1)
    if(name==='center')assert.deepEqual([...data.slice(at,at+8)],[1,2,3,0,4,5,6,0])
    if(name==='view')assert.deepEqual([...data.slice(at,at+12)],[1,2,3,0,4,5,6,0,7,8,9,0])
    if(name==='satelliteFrames')assert.equal(data[at+46],36)
    at+=count*(type==='mat3x3f'?12:4)
  }
  assert.equal(data.length,at)
  assert.ok(data.byteLength<=65536)
})

test('Each WebGPU pipeline has a self-contained scene and a bounded texture set',async t=>{
  t.mock.method(globalThis,'fetch',async url=>({ok:true,text:()=>readFile(url,'utf8')}))
  for(const name of programs){
    const {code,names}=await shader(name)
    assert.equal(code.match(/@vertex\b/g)?.length,1,name)
    assert.equal(code.match(/@fragment\b/g)?.length,1,name)
    assert.ok(names.length<=16,name)
    assert.equal(names.length,new Set(names).size)
    for(const [,key] of code.matchAll(/uFrame\.(\w+)/g))assert.ok(key in fields,key)
    // Each WGSL swizzle must use one alphabet, including packed maps.
    for(const [,channels] of code.replace(/\/\/[^\n]*/g,'').matchAll(/\.([xyzwrgba]{2,4})\b/g)){
      assert.match(channels,/^(?:[xyzw]+|[rgba]+)$/,name+' .'+channels)
    }
    if(name==='visibility')assert.doesNotMatch(code,/fn (satTrace|impactTrace|earthGround|giantClouds)\(/)
    if(name==='title')assert.deepEqual(names,[])
  }
})

test('Only rocky close passes sample the shared procedural material',async t=>{
  t.mock.method(globalThis,'fetch',async url=>({ok:true,text:()=>readFile(url,'utf8')}))
  assert.ok(programs.includes('regolith'))
  for(const key of programs){
    const {names}=await shader(key)
    assert.equal(names.includes('regolithMap'),key==='rock',key)
    if(key==='regolith')assert.deepEqual(names,['randMap'])
  }
  for(const id of [1,4,9])assert.equal(closePass(id,.012),'rock')
})

test('Local pipelines switch at their corresponding approach distances',()=>{
  for(const [id,limit,pass] of [[0,16700,'plunge'],[2,270,'venus'],[4,275,'rock'],[6,1450,'storm'],[10,500,'moon']]){
    assert.equal(closePass(id,limit),null)
    assert.equal(closePass(id,limit-.01),pass)
  }
  assert.equal(closePass(3,0),null)
})

test('WebGPU limits pending frames and releases the scheduler on device error',async()=>{
  const pending=[],errors=[]
  const queue=new GPUFrameQueue({device:{queue:{
    onSubmittedWorkDone:()=>new Promise((resolve,reject)=>pending.push({resolve,reject}))
  }},fail:e=>errors.push(e)})
  queue.submitted()
  assert.ok(queue.ready())
  queue.submitted()
  assert.ok(!queue.ready())
  pending[0].resolve()
  await setImmediate()
  assert.ok(queue.ready())
  pending[1].reject(Error('lost'))
  await setImmediate()
  assert.ok(queue.disabled)
  assert.equal(errors[0].message,'lost')
})

test('A stalled WebGPU pipeline reports its name to the loader',async()=>{
  await assert.rejects(timed(new Promise(()=>{}),'visibility',1),e=>e instanceof GraphicsError&&e.message.includes('visibility'))
})
