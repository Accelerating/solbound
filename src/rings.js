import {bodies,cross,dot,len,norm,saturnAxes,saturnPole,saturnEquator,smooth,sub} from './flight.js'

// Relative abundance of aggregates in the main rings. A thin scattering
// remains in the Cassini Division. In the narrow gaps the field clears.
export function ringDensity(r){
  const band=(a,b,w=18)=>smooth((r-a+w)/(2*w))*smooth((b+w-r)/(2*w))
  const abundance=.34*band(74658,92000)+band(92000,117580)+.16*band(117580,122170)
    +.72*band(122170,136775)+.39*band(140115,140325)
  return abundance*(1-band(133425,133750))*(1-band(136487,136525,5))*
    (1-.74*band(77800,78270))*(1-.71*band(87230,87540))
}

const local=v=>saturnAxes.map(axis=>dot(v,axis))

// Keep one broad layer beyond the near volume, then finer 3D grids.
// The GPU generates stable angular bounds and surface relief per instance.
const layers=[[1.33,34],[.78,10],[.181,8],[.043,9]]
// Cells are jittered within their own row. Intersect the vertical grid
// with the 1.35 km extinction envelope before submitting any instances.
export function iceRows(height,cell,span){
  if(cell>1)return {first:0,count:Math.abs(height)<cell*span+.67?1:0}
  const centre=Math.floor(Math.fround(height/cell))
  const first=Math.max(-span,Math.floor(-1.35/cell)-centre)
  const last=Math.min(span,Math.ceil(1.35/cell)-1-centre)
  return {first,count:Math.max(0,last-first+1)}
}

export function iceShaders(source){
  return {fragment:'#version 300 es\n'+source,vertex:'#version 300 es\n#define VERTEX\n'+source}
}

export function iceField(gl,program){
  gl.useProgram(program)
  const uniform=name=>gl.getUniformLocation(program,name)
  gl.uniform1i(uniform('randomMap'),11)
  const light=uniform('light')
  const frame=uniform('frame'),lens=uniform('lens'),resolution=uniform('resolution')
  const altitude=uniform('altitude'),clock=uniform('clock'),planet=uniform('planet')
  const row=uniform('firstRow')
  const grid=uniform('gridEye'),region=uniform('region'),exposure=uniform('exposure')
  return (eye,f,fov,w,h,fidelity)=>{
    if(Math.abs(eye[1])>50)return
    const density=ringDensity(Math.hypot(eye[0],eye[2]))
    if(!density)return
    const sunlight=local(norm(sub(bodies[0].pos,f.world[6].pos)))
    const shadowRay=norm([sunlight[0],sunlight[1]*saturnEquator/saturnPole,sunlight[2]])
    const shadow=len(cross(eye,shadowRay))/saturnEquator
    gl.useProgram(program)
    gl.uniform3fv(light,sunlight)
    gl.uniformMatrix3fv(frame,false,[f.right,f.up,f.forward].flatMap(local))
    gl.uniform2f(lens,fov*w/h,fov)
    gl.uniform2f(resolution,w,h)
    gl.uniform1f(altitude,eye[1])
    gl.uniform1f(clock,f.time)
    gl.uniform1f(exposure,dot(eye,sunlight)<0?smooth((shadow-.954)/.09):1)
    gl.uniform3fv(planet,local(norm(sub(f.world[6].pos,f.pos))))
    gl.enable(gl.DEPTH_TEST)
    gl.clear(gl.DEPTH_BUFFER_BIT)
    for(const [cell,span] of layers){
      const fade=cell<.05?fidelity:1
      if(!fade)continue
      const {first,count}=iceRows(eye[1],cell,span)
      if(!count)continue
      gl.uniform1i(row,first)
      // Preserve the sub-metre part of the eye position at 100,000 km.
      gl.uniform3fv(grid,eye.map(x=>(x/cell)%1024))
      gl.uniform3f(region,cell,span,density*fade)
      gl.drawArraysInstanced(gl.TRIANGLE_STRIP,0,4,(span*2+1)**2*count)
    }
    gl.disable(gl.DEPTH_TEST)
  }
}
