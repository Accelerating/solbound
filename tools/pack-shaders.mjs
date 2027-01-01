import {readdirSync,readFileSync,writeFileSync} from 'node:fs'

// Bundle requests, never shader programs. The two backends import their own
// scene table after launch. The title and lite generator stay independent.
function bundle(dir,suffix,path){
  const shaders={}
  for(const file of readdirSync(dir).sort()){
    if(!file.endsWith(suffix))continue
    const key=file.slice(0,-suffix.length)
    if(key==='title'||key==='lite')continue
    const lines=readFileSync(dir+'/'+file,'utf8').split('\n')
    shaders[key]=lines.map(line=>line.split('//',1)[0].trim()).join('\n')
  }
  writeFileSync(path,'const shaders='+JSON.stringify(shaders)+'\nexport const sceneShader=name=>shaders[name]\n')
}
bundle('src','.glsl',process.argv[2])
if(process.argv[3])bundle('src/gpu','.wgsl',process.argv[3])
