import {readdirSync,readFileSync,writeFileSync} from 'node:fs'

// Loaded by render.js only after an edition is chosen. Keep title and the
// lite-only material generator separate so other starts don't pay for them.
const shaders={}
for(const file of readdirSync('src').sort()){
  if(!file.endsWith('.glsl')||file==='title.glsl'||file==='lite.glsl')continue
  const lines=readFileSync('src/'+file,'utf8').split('\n')
  // Retain line breaks for preprocessor directives and driver diagnostics.
  shaders[file.slice(0,-5)]=lines.map(line=>line.split('//',1)[0].trim()).join('\n')
}
writeFileSync(process.argv[2],
  'const shaders='+JSON.stringify(shaders)+'\nexport const sceneShader=name=>shaders[name]\n')
