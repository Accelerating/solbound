import test from 'node:test'
import assert from 'node:assert/strict'
import {generateTerrain} from '../src/mercury-terrain.js'

test('Generated terrain matches the original 12-bit height and material samples',()=>{
  const {impacts,blocks}=generateTerrain()
  function samples(tile,size){
    assert.ok(tile instanceof Uint8Array)
    assert.equal(tile.byteLength,size*size*3)
    const points=[[0,0],[1,1],[size/2,size/2],[size-1,size-1],[size-12,191],[483,854],[370,524],[222,245]]
    return points.map(([x,y])=>{
      const i=(y*size+x)*3
      return Buffer.from(tile.subarray(i,i+3)).toString('hex')
    })
  }
  // Reference texels from the previous lossless PNGs, including both edges.
  assert.deepEqual(samples(impacts,1536),[
    '9bbb99','9add95','6b8879','9d0093','87117a','8e996d','b1ee9f','ae00a1'
  ])
  assert.deepEqual(samples(blocks,1024),[
    '21cc7c','245588','2500bb','251185','29553a','22aa89','1f6670','20666d'
  ])
})
