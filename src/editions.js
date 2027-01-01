// Explicit trial links take precedence over this browser's texture preference.
export function launchOptions(params,standalone,preferred){
  const requested=params.get('mode')
  if(standalone||params.get('lite')==='1'||requested==='lite')return {mode:'lite',direct:true}
  if(requested==='balanced'||requested==='hd')return {mode:'balanced',direct:true}
  return {mode:preferred==='lite'?'lite':'balanced',direct:false}
}

const key='solbound.textures'
export function preferredMode(){
  try{return localStorage.getItem(key)}catch{return null}
}
export function rememberMode(mode){
  try{localStorage.setItem(key,mode)}catch{}
  // Refreshing a trial should keep its coordinates and the new quality.
  const url=new URL(location.href)
  if(url.searchParams.has('mode')||url.searchParams.has('lite')){
    url.searchParams.delete('lite')
    url.searchParams.set('mode',mode)
    history.replaceState(history.state,'',url)
  }
}
