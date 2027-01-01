import {GraphicsError} from './gl.js'

function color(gl,w,h,hdr){
  const tex=gl.createTexture()
  gl.activeTexture(gl.TEXTURE0+15)
  gl.bindTexture(gl.TEXTURE_2D,tex)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.LINEAR)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_S,gl.CLAMP_TO_EDGE)
  gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_WRAP_T,gl.CLAMP_TO_EDGE)
  gl.texImage2D(gl.TEXTURE_2D,0,hdr?gl.RGBA16F:gl.RGBA8,w,h,0,gl.RGBA,hdr?gl.HALF_FLOAT:gl.UNSIGNED_BYTE,null)
  return tex
}

function attach(gl,tex){
  gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,tex,0)
}

// The alpha channel holds logarithmic range for temporal reprojection.
// Keep the second texture only while history is enabled.
export function sceneTarget(gl,allowHDR=true,prepareBloom){
  const target=gl.createFramebuffer()
  let available=allowHDR&&!!gl.getExtension('EXT_color_buffer_float')
  let width,height,current,previous,depth,hdr
  return function begin(w,h,history,ice,atlas,performance=false){
    const wide=available&&!performance
    const resized=w!==width||h!==height||wide!==hdr
    const changed=resized||!!depth!==ice||!!previous!==history
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    if(resized){
      width=w;height=h;hdr=wide
      if(current)gl.deleteTexture(current)
      if(previous)gl.deleteTexture(previous)
      current=color(gl,w,h,hdr)
      previous=null
    }
    if(history){
      if(!previous)previous=color(gl,w,h,hdr)
      const swap=current
      current=previous
      previous=swap
    }else if(previous){
      gl.deleteTexture(previous)
      previous=null
    }
    if(changed||history)attach(gl,current)
    if(depth&&(!ice||resized)){
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.RENDERBUFFER,null)
      gl.deleteRenderbuffer(depth)
      depth=null
    }
    if(ice&&!depth){
      depth=gl.createRenderbuffer()
      gl.bindRenderbuffer(gl.RENDERBUFFER,depth)
      gl.renderbufferStorage(gl.RENDERBUFFER,gl.DEPTH_COMPONENT16,w,h)
      gl.framebufferRenderbuffer(gl.FRAMEBUFFER,gl.DEPTH_ATTACHMENT,gl.RENDERBUFFER,depth)
      gl.bindRenderbuffer(gl.RENDERBUFFER,null)
    }
    if(changed){
      if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE){
        if(!hdr)throw new GraphicsError('graphicsError')
        available=false
        return begin(w,h,history,ice,atlas)
      }
      // Validate reduced targets before the expensive scene draw. A status
      // query after that draw can wait for first-use driver compilation.
      if(resized&&prepareBloom){
        prepareBloom(w,h,hdr)
        gl.bindFramebuffer(gl.FRAMEBUFFER,target)
      }
      gl.activeTexture(gl.TEXTURE0+15)
      gl.bindTexture(gl.TEXTURE_2D,atlas)
    }
    return {current,previous,hdr,reset:changed}
  }
}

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

export function createBloom(gl,program){
  const target=gl.createFramebuffer()
  const loc=name=>gl.getUniformLocation(program,name)
  gl.useProgram(program)
  gl.uniform1i(loc('sourceImage'),15)
  gl.uniform1i(loc('fineImage'),14)
  const stage=loc('stage')
  let width,height,failed=false
  const levels=[]
  function release(){
    for(const level of levels){
      gl.deleteTexture(level.down)
      if(level.up)gl.deleteTexture(level.up)
    }
    levels.length=0
    width=height=0
  }
  function draw(input,level,mode){
    const output=mode===2?level.up:level.down
    attach(gl,output)
    gl.activeTexture(gl.TEXTURE0+14)
    gl.bindTexture(gl.TEXTURE_2D,mode===2?level.down:input)
    gl.activeTexture(gl.TEXTURE0+15)
    gl.bindTexture(gl.TEXTURE_2D,input)
    gl.viewport(0,0,level.w,level.h)
    gl.uniform1i(stage,mode)
    gl.drawArrays(gl.TRIANGLES,0,3)
    return output
  }
  function prepare(w,h,hdr){
    if(!hdr||failed){
      if(levels.length)release()
      return null
    }
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    if(width!==w||height!==h){
      release()
      width=w;height=h
      const sizes=bloomSizes(w,h)
      for(const [i,[x,y]] of sizes.entries()){
        const down=color(gl,x,y,true)
        const up=i<sizes.length-1?color(gl,x,y,true):null
        levels.push({w:x,h:y,down,up})
        for(const tex of up?[down,up]:[down]){
          attach(gl,tex)
          if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE){
            release()
            failed=true
            return null
          }
        }
      }
    }
  }
  function render(w,h,input){
    if(!input||width!==w||height!==h)prepare(w,h,!!input)
    if(!input||failed)return null
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    gl.useProgram(program)
    let src=input
    for(let i=0;i<levels.length;i++)src=draw(src,levels[i],i===0?0:1)
    for(let i=levels.length-2;i>=0;i--)src=draw(src,levels[i],2)
    gl.viewport(0,0,w,h)
    return src
  }
  render.prepare=prepare
  return render
}
