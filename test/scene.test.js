import test from 'node:test'
import assert from 'node:assert/strict'
import {sceneTarget,bloomSizes,createBloom} from '../src/scene.js'

// Model only resource lifetimes and bindings. Actual shader output is
// checked in a WebGL browser using the fixed views in LIGHTING.md.
function device({extension=true,complete=true}={}){
  let unit,output
  const gl={
    TEXTURE0:0,RGBA8:8,RGBA16F:16,FRAMEBUFFER_COMPLETE:1,
    bound:[],live:new Set(),passes:[],
    getExtension:()=>extension,
    createFramebuffer:()=>({}),bindFramebuffer(){},
    createTexture(){const t={};this.live.add(t);return t},
    activeTexture(i){unit=i},
    bindTexture(_,t){this.bound[unit]=t},
    texParameteri(){},
    texImage2D(_,level,format,w,h){
      Object.assign(this.bound[unit],{format,w,h})
    },
    deleteTexture(t){assert.ok(this.live.delete(t))},
    framebufferTexture2D(a,b,c,t){output=t},
    checkFramebufferStatus:()=>complete||output.format===8?1:0,
    createRenderbuffer:()=>({}),deleteRenderbuffer(){},bindRenderbuffer(){},
    renderbufferStorage(){},framebufferRenderbuffer(){},
    getUniformLocation:(_,name)=>name,uniform1i(){},useProgram(){},
    viewport(x,y,w,h){this.size=[w,h]},
    drawArrays(){
      assert.deepEqual(this.size,[output.w,output.h])
      for(const i of [14,15])assert.notEqual(this.bound[i],output)
      this.passes.push(output)
    }
  }
  return gl
}

test('HDR history only alternates compatible images and restores the solar atlas',()=>{
  const gl=device(),target=sceneTarget(gl),atlas={}
  const begin=(w=1280,low=false)=>target(w,720,true,false,atlas,low)
  const a=begin(),b=begin()
  assert.ok(a.hdr&&a.reset&&!b.reset)
  assert.equal(a.current.format,gl.RGBA16F)
  assert.equal(b.previous,a.current)
  assert.equal(b.current,a.previous)
  assert.ok(begin(1290).reset)
  assert.equal(gl.live.size,2)
  const low=target(1290,720,false,true,atlas,true)
  assert.equal(low.current.format,gl.RGBA8)
  assert.equal(gl.live.size,1)
  assert.ok(begin(1290).hdr)
  assert.equal(gl.bound[15],atlas)
})

test('No float extension, incomplete framebuffer and explicit SDR all fall back to RGBA8',()=>{
  for(const [gl,allow] of [[device({extension:false}),true],[device({complete:false}),true],[device(),false]]){
    const target=sceneTarget(gl,allow)
    for(const w of [17,9]){
      const images=target(w,5,true,false,{})
      assert.equal(images.hdr,false)
      assert.equal(images.previous.format,gl.RGBA8)
      assert.equal(images.current.format,gl.RGBA8)
      assert.equal(gl.live.size,2)
    }
  }
})

test('Bloom keeps odd edges, reuses reduced targets and restores the viewport',()=>{
  assert.deepEqual(bloomSizes(1,1),[[1,1]])
  assert.deepEqual(bloomSizes(1921,1081),[[481,271],[241,136],[121,68],[61,34]])
  const gl=device(),draw=createBloom(gl,{})
  const glow=draw(1921,1081,{})
  assert.deepEqual(gl.size,[1921,1081])
  assert.equal(gl.passes.length,7)
  assert.equal(gl.passes.at(-1),glow)
  assert.equal(glow,draw(1921,1081,{}))
  assert.equal(gl.live.size,7)
  draw(1,1,{})
  assert.equal(gl.live.size,1)
  assert.equal(draw(1,1,null),null)
  assert.equal(gl.live.size,0)
})

test('Incomplete reduced targets retire bloom without dropping the main scene',()=>{
  const gl=device({complete:false}),draw=createBloom(gl,{})
  assert.equal(draw(640,480,{}),null)
  assert.equal(gl.live.size,0)
  assert.equal(gl.passes.length,0)
})

test('Bloom validation finishes before scene submission and restores the atlas',()=>{
  const gl=device(),draw=createBloom(gl,{}),atlas={}
  const begin=sceneTarget(gl,true,draw.prepare)
  const images=begin(1280,720,false,false,atlas)
  assert.equal(gl.bound[15],atlas)
  assert.equal(gl.live.size,8)
  const check=gl.checkFramebufferStatus
  gl.checkFramebufferStatus=()=>assert.fail('Synchronous check after scene submission')
  assert.ok(draw(1280,720,images.current))
  gl.checkFramebufferStatus=check
  begin(1280,720,false,false,atlas,true)
  assert.equal(gl.live.size,1)
  assert.equal(gl.bound[15],atlas)
})
