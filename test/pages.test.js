import test from 'node:test'
import assert from 'node:assert/strict'
import {execFileSync} from 'node:child_process'
import {mkdtempSync,mkdirSync,readFileSync,rmSync,writeFileSync} from 'node:fs'
import {tmpdir} from 'node:os'
import {dirname,join} from 'node:path'

test('Pages changes the whole resource path when a module, shader or texture changes',t=>{
  const root=mkdtempSync(join(tmpdir(),'solbound-pages-'))
  t.after(()=>rmSync(root,{recursive:true,force:true}))
  const files=['index.html','style.css','mark.svg','src/launch.js','src/gpu/textures.js',
    'src/gpu/title.wgsl','src/mercury-worker.js','textures/preview.webp']
  function build(change){
    const stage=mkdtempSync(join(root,'build-'))
    for(const file of files){
      const dest=join(stage,file)
      mkdirSync(dirname(dest),{recursive:true})
      writeFileSync(dest,readFileSync(file))
    }
    writeFileSync(join(stage,'src/gpu/sources.js'),'// packed shaders')
    if(change)writeFileSync(join(stage,change),'updated')
    execFileSync(process.execPath,['tools/version-assets.mjs',stage])
    const read=file=>readFileSync(join(stage,file),'utf8')
    const html=read('index.html')
    const [,path]=html.match(/src="(assets\/[0-9a-f]+)\/src\/launch\.js"/)
    for(const [,url] of html.matchAll(/(?:href|src)="([^"#]+)"/g)){
      assert.ok(url.startsWith(path+'/'),url)
      assert.ok(readFileSync(join(stage,url)).length)
    }
    assert.ok(html.includes('href="#pilot"'))
    assert.match(read('_headers'),/^\/\n  Cache-Control: no-store/m)
    assert.ok(read('_headers').includes('/'+path+'/*\n  Cache-Control: public, max-age=31536000, immutable'))
    for(const file of files.slice(1)){
      assert.ok(readFileSync(join(stage,path,file)).length)
    }
    return path
  }
  const original=build()
  assert.equal(build(),original)
  for(const file of ['src/gpu/sources.js','src/mercury-worker.js','textures/preview.webp','style.css']){
    assert.notEqual(build(file),original)
  }
})
