import {cross,dot,norm} from './vector.js'
import {GraphicsError} from './gl.js'

// A fixed galactic frame for this solar system. Camera translation never
// moves the sky. The same basis projects the diffuse map and the stars.
const pole=norm([.48,.81,-.23])
const east=norm(cross(pole,[-.55,.05,-.85]))
export const galacticAxes=[east,pole,cross(east,pole)]

// Direction, apparent intensity, colour index and fraction of the stellar
// light behind the dust. Keep foreground and disc independent of texture LOD.
const stride=6
export function starCatalogue(){
  let seed=31791
  const rand=()=>{
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    return seed/4294967296
  }
  const tau=Math.PI*2
  const gaussian=()=>Math.sqrt(-2*Math.log(1-rand()))*Math.cos(rand()*tau)
  const foreground=13500,disc=34500,groups=96,members=50
  const data=new Float32Array((foreground+disc+groups*members)*stride)
  let at=0
  function star(lon,y,brightness,colour,depth){
    const r=Math.sqrt(1-y*y)
    data[at++]=Math.sin(lon)*r
    data[at++]=y
    data[at++]=Math.cos(lon)*r
    data[at++]=brightness
    data[at++]=colour
    data[at++]=depth
  }
  // Uniform solid angle for nearby stars. A small bright tail dominates
  // the visible light, while most stars barely clear the black level.
  for(let i=0;i<foreground;i++){
    const k=rand()
    star(tau*rand(),rand()*2-1,.108+.465*k**4+1.33*k**45,
      (rand()+rand())*.5,rand()*.23)
  }
  for(let i=0;i<disc;i++){
    const lon=rand()<.38?gaussian()*.49:tau*rand()
    const width=.063+.16*rand()**2
    star(lon,Math.sin(gaussian()*width),.059+.283*rand()**5+.45*rand()**26,
      rand()*.76+.12,.38+.62*rand())
  }
  for(let i=0;i<groups;i++){
    const lon=rand()*tau,lat=gaussian()*.14
    const radius=.006+.039*rand(),tint=.16+.66*rand(),depth=rand()
    for(let j=0;j<members;j++){
      const spread=radius*(.28+rand())
      star(lon+spread*gaussian(),Math.sin(lat+spread*gaussian()),
        .083+.44*rand()**6,tint+(rand()-.5)*.29,depth)
    }
  }
  return data
}

// One screen-sized layer feeds the ordinary ray tracer. Planets, rings,
// atmospheric extinction and exposure are applied afterwards, exactly once.
export function createStarfield(gl,skyProgram,starProgram,atlas,maps){
  function pass(program){
    gl.useProgram(program)
    const uniform=name=>gl.getUniformLocation(program,name)
    gl.uniform1i(uniform('dust'),15)
    gl.uniform1i(uniform('survey'),0)
    return {program,frame:uniform('frame'),lens:uniform('lens'),size:uniform('size')}
  }
  const background=pass(skyProgram),stars=pass(starProgram)
  const data=starCatalogue(),count=data.length/stride
  const vao=gl.createVertexArray()
  gl.bindVertexArray(vao)
  gl.bindBuffer(gl.ARRAY_BUFFER,gl.createBuffer())
  gl.bufferData(gl.ARRAY_BUFFER,data,gl.STATIC_DRAW)
  for(let i=0;i<2;i++){
    gl.enableVertexAttribArray(i)
    gl.vertexAttribPointer(i,3,gl.FLOAT,false,stride*4,i*12)
    gl.vertexAttribDivisor(i,1)
  }
  gl.bindVertexArray(null)
  gl.bindBuffer(gl.ARRAY_BUFFER,null)
  const target=gl.createFramebuffer(),sky=gl.createTexture()
  let width=0,height=0,zoom,pose,version
  return (basis,fov,w,h,surveySize)=>{
    gl.activeTexture(gl.TEXTURE0)
    gl.bindTexture(gl.TEXTURE_2D,sky)
    const resized=w!==width||h!==height
    if(!resized&&fov===zoom&&version===surveySize&&basis.every((v,i)=>Math.abs(pose[i]-v)<1e-8))return
    gl.bindFramebuffer(gl.FRAMEBUFFER,target)
    if(resized){
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MIN_FILTER,gl.NEAREST)
      gl.texParameteri(gl.TEXTURE_2D,gl.TEXTURE_MAG_FILTER,gl.NEAREST)
      gl.texImage2D(gl.TEXTURE_2D,0,gl.RGBA8,w,h,0,gl.RGBA,gl.UNSIGNED_BYTE,null)
      gl.framebufferTexture2D(gl.FRAMEBUFFER,gl.COLOR_ATTACHMENT0,gl.TEXTURE_2D,sky,0)
      if(gl.checkFramebufferStatus(gl.FRAMEBUFFER)!==gl.FRAMEBUFFER_COMPLETE)throw new GraphicsError('graphicsError')
      width=w;height=h
    }
    zoom=fov;pose=basis;version=surveySize
    // Borrow the solar atlas unit only while rendering the background.
    gl.bindTexture(gl.TEXTURE_2D,maps[0])
    gl.activeTexture(gl.TEXTURE0+15)
    gl.bindTexture(gl.TEXTURE_2D,atlas)
    const frame=[]
    for(let i=0;i<9;i+=3){
      const v=basis.slice(i,i+3)
      for(const axis of galacticAxes)frame.push(dot(v,axis))
    }
    function setup(p){
      gl.useProgram(p.program)
      gl.uniformMatrix3fv(p.frame,false,frame)
      gl.uniform2f(p.size,w,h)
      gl.uniform2f(p.lens,fov*w/h,fov)
    }
    setup(background)
    gl.drawArrays(gl.TRIANGLES,0,3)
    setup(stars)
    gl.enable(gl.BLEND)
    gl.blendFunc(gl.ONE,gl.ONE)
    gl.bindVertexArray(vao)
    gl.drawArraysInstanced(gl.TRIANGLE_STRIP,0,4,count)
    gl.bindVertexArray(null)
    gl.disable(gl.BLEND)
    gl.bindFramebuffer(gl.FRAMEBUFFER,null)
    gl.bindTexture(gl.TEXTURE_2D,maps[15])
    gl.activeTexture(gl.TEXTURE0)
    gl.bindTexture(gl.TEXTURE_2D,sky)
  }
}
