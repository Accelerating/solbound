import test from 'node:test'
import assert from 'node:assert/strict'
import {bloomSizes,targets} from '../src/gpu/targets.js'

test('Bloom preserves odd edges and stops shrinking at tiny sizes',()=>{
  assert.deepEqual(bloomSizes(1,1),[[1,1]])
  assert.deepEqual(bloomSizes(1921,1081),[[481,271],[241,136],[121,68],[61,34]])
})

for(const hdr of [false,true]){
  test('WebGPU targets keep separate scene history and release all textures, HDR '+hdr,()=>{
    const live=new Set()
    const gpu={texture(name,w,h,format){
      const view={name,w,h,format}
      live.add(view)
      return {view,destroy:()=>assert.ok(live.delete(view))}
    }}
    const out=targets(gpu,1921,1081,hdr)
    assert.notEqual(out.scenes[0],out.scenes[1])
    assert.equal(out.depth.format,'depth24plus')
    assert.equal(out.hit.format,'rgba32float')
    assert.equal(out.sky.format,'rgba8unorm')
    assert.equal(out.bloom.length,hdr?4:0)
    if(hdr){
      assert.equal(out.bloom.at(-1).up,null)
      assert.deepEqual(out.bloom.map(({down})=>[down.w,down.h]),bloomSizes(1921,1081))
      for(const {down,up} of out.bloom.slice(0,-1)){
        assert.notEqual(up,down)
        assert.equal(up.format,'rgba16float')
      }
    }
    assert.equal(live.size,hdr?14:7)
    out.destroy()
    assert.equal(live.size,0)
  })
}
