// Start at quarter resolution. Reconstruct into separate targets so a draw
// never samples its own attachment. No depth, mipmaps or float blending.
export function bloomSizes(w,h){
  const sizes=[]
  for(let scale=4;scale<=32;scale*=2){
    const x=Math.max(1,Math.ceil(w/scale)),y=Math.max(1,Math.ceil(h/scale))
    sizes.push([x,y])
    if(Math.min(x,y)<=2)break
  }
  return sizes
}

export function targets(gpu,w,h,hdr){
  const images=[]
  function image(name,format='rgba16float',x=w,y=h){
    const tex=gpu.texture(name,x,y,format)
    images.push(tex)
    return tex.view
  }
  const bloom=hdr?bloomSizes(w,h).map(([x,y],i,levels)=>({
    down:image('down','rgba16float',x,y),
    up:i<levels.length-1?image('up','rgba16float',x,y):null
  })):[]
  const scenes=[image('current'),image('previous')]
  return {w,h,hdr,bloom,scenes,sky:image('sky','rgba8unorm'),depth:image('depth','depth24plus'),
    hit:image('hit','rgba32float'),a:image('a'),b:image('b'),destroy:()=>images.forEach(t=>t.destroy())}
}
