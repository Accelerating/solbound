import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync,statSync} from 'node:fs'
import {Flight,bodies} from '../src/flight.js'
import {initialMap,mapFile,maps} from '../src/resources.js'
import {launchOptions} from '../src/editions.js'
import {messages} from '../src/messages.js'

test('Normal launches and orbital starts never wait on a planet map',()=>{
  for(const mode of ['balanced','lite']){
    assert.equal(initialMap(new Flight(),mode),null)
    for(const body of bodies){
      assert.equal(initialMap({body,nearGround:false},mode),null)
      const slot=mode==='lite'?null:({1:11,3:3,4:4,9:9})[body.id]??null
      assert.equal(initialMap({body,nearGround:true},mode),slot)
    }
  }
})

const launch=(query='',preferred,standalone=false)=>launchOptions(new URLSearchParams(query),standalone,preferred)
test('The cover starts balanced and remembers only supported preferences',()=>{
  assert.deepEqual(launch(),{mode:'balanced',direct:false})
  assert.deepEqual(launch('trial=moon','lite'),{mode:'lite',direct:false})
  assert.deepEqual(launch('mode=foo','hd'),launch())
})
test('Direct links override saved quality, including legacy HD and lite links',()=>{
  for(const query of ['mode=hd','mode=balanced','trial=mars&mode=hd']){
    assert.deepEqual(launch(query,'lite'),{mode:'balanced',direct:true})
  }
  for(const query of ['mode=lite','lite=1','mode=hd&lite=1']){
    assert.deepEqual(launch(query,'balanced'),{mode:'lite',direct:true})
  }
})
test('Standalone lite cannot enable texture requests, even via old links',()=>{
  for(const query of ['','mode=balanced','mode=hd','trial=moon&lite=0']){
    assert.deepEqual(launch(query,'balanced',true),{mode:'lite',direct:true})
  }
})
test('Only medium tiles and the preview are used and the advertised size matches',()=>{
  const html=readFileSync('index.html','utf8')
  assert.doesNotMatch(html,/value="hd"|data-mode="hd"/)
  const files=maps.map((_,i)=>mapFile(i))
  assert.equal(new Set(files).size,files.length)
  for(const path of files)assert.match(path,/^medium\/[\w-]+\.(webp|jpg)$/)
  assert.equal(mapFile(4),'medium/mars.jpg')
  assert.equal(mapFile(9),'medium/moon.jpg')
  const size=file=>statSync('textures/'+file).size
  assert.ok(size('preview.webp')<120000)
  const total=files.reduce((sum,file)=>sum+size(file),size('preview.webp'))
  for(const text of messages.balancedInfo)assert.ok(text.includes((total/1e6).toFixed(2)+' MB'))
})
