// The release build replaces this loader with a single WGSL source table.
export async function sceneShader(name){
  const response=await fetch(new URL(name+'.wgsl',import.meta.url))
  if(!response.ok)throw Error('Missing shader '+name)
  return response.text()
}
