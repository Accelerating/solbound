import {createHash} from 'node:crypto'
import {mkdirSync,readFileSync,readdirSync,renameSync,statSync,writeFileSync} from 'node:fs'
import {join} from 'node:path'

// Keep relative imports, shaders, workers and CSS URLs together. Only the
// entry document and attribution stay at stable addresses on Pages.
const stage=process.argv[2]
const assets=['src','textures','style.css','mark.svg']
const hash=createHash('sha256')
function add(path){
  const file=join(stage,path)
  if(statSync(file).isDirectory()){
    for(const child of readdirSync(file).sort())add(path+'/'+child)
    return
  }
  const bytes=readFileSync(file)
  hash.update(JSON.stringify([path,bytes.length])).update(bytes)
}
for(const path of assets)add(path)
const prefix='assets/'+hash.digest('hex').slice(0,20)
mkdirSync(join(stage,prefix),{recursive:true})
for(const path of assets)renameSync(join(stage,path),join(stage,prefix,path))

// Leave in-document SVG references (href="#…") and navigation alone.
const index=join(stage,'index.html')
const html=readFileSync(index,'utf8').replace(/\b(src|href)="([^"#]+)"/g,(attr,key,url)=>
  assets.includes(url.split('/')[0]) ? key+'="'+prefix+'/'+url+'"' : attr)
writeFileSync(index,html)
writeFileSync(join(stage,'_headers'),`/
  Cache-Control: no-store
/index.html
  Cache-Control: no-store
/${prefix}/*
  Cache-Control: public, max-age=31536000, immutable
`)
