import {createServer} from 'node:http'
import {readFile,stat} from 'node:fs/promises'
import {networkInterfaces} from 'node:os'
import {extname, resolve, sep} from 'node:path'
const mime={'.html':'text/html','.js':'text/javascript','.css':'text/css','.glsl':'text/plain','.wgsl':'text/plain','.avif':'image/avif','.webp':'image/webp','.jpg':'image/jpeg','.png':'image/png','.svg':'image/svg+xml'}
const port=Number(process.env.PORT||5173)
async function serve(req,res){
  try{
    const pathname=new URL(req.url,'http://localhost').pathname
    const path=pathname==='/'?'/index.html':pathname
    const replay=path==='/tools/flight-bench.html'&&process.argv.includes('--local')
    if(!replay&&!['/index.html','/style.css','/mark.svg'].includes(path)&&!path.startsWith('/src/')&&!path.startsWith('/textures/'))throw Error()
    const file=resolve('.'+path)
    if(!file.startsWith(process.cwd()+sep)||!mime[extname(file)]) throw Error()
    const {size,mtimeMs}=await stat(file)
    const etag='W/"'+size+'-'+mtimeMs+'"'
    const headers={'Cache-Control':'no-cache','ETag':etag}
    if(req.headers['if-none-match']===etag){
      res.writeHead(304,headers).end()
      return
    }
    const content=await readFile(file)
    res.writeHead(200,{...headers,'Content-Type':mime[extname(file)],'Content-Length':content.length})
    res.end(content)
  }catch{res.writeHead(404).end()}
}

// Bind each LAN address separately so other interfaces can use the same port.
const local='127.0.0.1'
const hosts=new Set([local])
const lan=/^(10\.|192\.168\.|172\.(1[6-9]|2\d|3[01])\.|169\.254\.)/
if(!process.argv.includes('--local')){
  for(const {address,family,internal} of Object.values(networkInterfaces()).flat()){
    if(!internal&&family==='IPv4'&&lan.test(address))hosts.add(address)
  }
}
for(const host of hosts){
  const server=createServer(serve)
  server.on('error',err=>{
    console.error('SolBound  '+host+':'+port+'  '+err.message)
    process.exitCode=1
  })
  server.listen(port,host,()=>{
    console.log('SolBound  '+(host===local?'本机':'局域网')+'  http://'+host+':'+server.address().port+'/')
  })
}
