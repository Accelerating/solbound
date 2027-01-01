import {readdirSync,readFileSync,writeFileSync} from 'node:fs'

// Bundle scene sources in one request. The cover and lite generator load separately.
const shaders={}
for(const file of readdirSync('src/gpu').sort()){
  if(!file.endsWith('.wgsl'))continue
  const key=file.slice(0,-5)
  if(key==='title'||key==='lite')continue
  const lines=readFileSync('src/gpu/'+file,'utf8').split('\n')
  shaders[key]=lines.map(line=>line.split('//',1)[0].trim()).join('\n')
}
writeFileSync(process.argv[2],'const shaders='+JSON.stringify(shaders)+'\nexport const sceneShader=name=>shaders[name]\n')
