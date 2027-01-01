import {bodies,dot,norm,sub} from './flight.js'

function model(gl,program){
  gl.useProgram(program)
  const loc=name=>gl.getUniformLocation(program,name)
  const time=loc('clock'),aspect=loc('aspect'),event=loc('event'),body=loc('body'),lamp=loc('lamp')
  const rotation=loc('capsule'),direct=loc('directSun'),seat=loc('seat')
  gl.uniform1i(loc('sceneColor'),15)
  return (f,ratio,shock,illumination=1,offset)=>{
    gl.useProgram(program)
    gl.uniform1f(time,f.time)
    if(direct)gl.uniform1f(direct,illumination)
    if(seat)gl.uniform3fv(seat,offset)
    gl.uniform1f(aspect,ratio)
    gl.uniform1i(body,f.body.id)
    gl.uniform4fv(event,[f.fallProgress,f.overload,shock,f.discharge[2]])
    const sun=norm(sub(bodies[0].pos,f.pos))
    gl.uniform3fv(lamp,[f.right,f.up,f.forward].map(v=>dot(v,sun)))
    if(rotation&&f.body.id===6){
      const {right,up,forward}=f.capsule||f
      gl.uniformMatrix3fv(rotation,false,[right,up,forward].flatMap(v=>[dot(v,f.right),dot(v,f.up),dot(v,f.forward)]))
    }
  }
}

export function createCabin(gl,frame,fragments){
  const hull=model(gl,frame)
  const debris=model(gl,fragments)
  return (f,ratio,shock,illumination=1,offset)=>{
    gl.enable(gl.DEPTH_TEST)
    gl.clear(gl.DEPTH_BUFFER_BIT)
    hull(f,ratio,shock,illumination,offset)
    gl.drawArraysInstanced(gl.TRIANGLE_STRIP,0,770,14)
    const p=f.fallProgress,id=f.body.id
    const count=id===5&&p>=.966&&p<.984?157:id===0&&p>0&&p<.94?173:
      id===6&&p>.18?412:id===8&&p>.704?272:0
    if(count){
      debris(f,ratio,shock)
      gl.drawArraysInstanced(gl.TRIANGLES,0,36,count)
    }
    gl.disable(gl.DEPTH_TEST)
  }
}
