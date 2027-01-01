import {generateTerrain} from './mercury-terrain.js'

// Increment when the seed, packing or synthesis changes. Overwrite the one
// entry on upgrade so previous releases don't accumulate in browser storage.
const version=1

function openCache(){
  return new Promise((resolve,reject)=>{
    const request=indexedDB.open('cosmos-terrain',1)
    request.onupgradeneeded=()=>request.result.createObjectStore('tiles')
    request.onblocked=()=>reject(new Error('Cache blocked'))
    request.onerror=()=>reject(request.error)
    request.onsuccess=()=>resolve(request.result)
  })
}

function readCache(db){
  return new Promise((resolve,reject)=>{
    const request=db.transaction('tiles').objectStore('tiles').get('mercury')
    request.onerror=()=>reject(request.error)
    request.onsuccess=()=>{
      const data=request.result
      const valid=data?.version===version&&
        data.impacts instanceof Uint8Array&&data.impacts.length===1536*1536*3&&
        data.blocks instanceof Uint8Array&&data.blocks.length===1024*1024*3
      resolve(valid?data:null)
    }
  })
}

function store(db,tiles){
  return new Promise((resolve,reject)=>{
    const tx=db.transaction('tiles','readwrite')
    tx.oncomplete=resolve
    tx.onabort=()=>reject(tx.error)
    tx.objectStore('tiles').put({version,...tiles},'mercury')
  })
}

async function prepare(){
  // Storage is optional, including in private windows and embedded pages.
  const db=await openCache().catch(()=>null)
  const cached=db&&await readCache(db).catch(()=>null)
  const tiles=cached||generateTerrain()
  // put() clones synchronously. Transfer ownership without waiting for disk I/O.
  const pending=db&&!cached?store(db,tiles).catch(()=>{}):null
  const {impacts,blocks}=tiles
  self.postMessage({impacts,blocks,cached:!!cached},[impacts.buffer,blocks.buffer])
  await pending
  db?.close()
}

prepare().catch(error=>self.postMessage({error:error.message})).finally(()=>self.close())
