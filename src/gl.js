import {t} from './i18n.js'

// Only localized errors should reach the loader. Keep raw driver logs in the console.
export class GraphicsError extends Error{
  constructor(key,values){super(t(key,values))}
}

const vertex=`#version 300 es
out vec2 screen;
void main(){
  screen=vec2(gl_VertexID==1?3.:-1.,gl_VertexID==2?3.:-1.);
  gl_Position=vec4(screen,0,1);
}`

export function context(canvas){
  const gl=canvas.getContext('webgl2',{alpha:false,antialias:false,depth:true,powerPreference:'high-performance'})
  if(!gl)throw new GraphicsError('needWebGL')
  return gl
}

export async function shaderSource(name){
  const response=await fetch(new URL(name+'.glsl',import.meta.url))
  if(!response.ok)throw new GraphicsError('shaderError',{name})
  return response.text()
}

function link(gl,source,vertexSource=vertex){
  const program=gl.createProgram()
  const shaders=[]
  for(const [type,code] of [[gl.VERTEX_SHADER,vertexSource],[gl.FRAGMENT_SHADER,source]]){
    const shader=gl.createShader(type)
    gl.shaderSource(shader,code)
    gl.compileShader(shader)
    gl.attachShader(program,shader)
    shaders.push(shader)
  }
  gl.linkProgram(program)
  return {program,shaders}
}

function check(gl,{program,shaders}){
  const ok=gl.getProgramParameter(program,gl.LINK_STATUS)
  const logs=ok?[]:shaders.map(s=>gl.getShaderInfoLog(s))
  for(const s of shaders)gl.deleteShader(s)
  if(!ok){
    logs.push(gl.getProgramInfoLog(program))
    gl.deleteProgram(program)
    throw Error(logs.join('\n'))
  }
  return program
}

export function shaderProgram(gl,source,vertexSource){
  const program=check(gl,link(gl,source,vertexSource))
  gl.useProgram(program)
  return program
}

// Both stages share a source file with the vertex branch behind a define.
export function pairedShaders(source){
  return {vertex:'#version 300 es\n#define VERTEX\n'+source,fragment:'#version 300 es\n'+source}
}

// Queue all startup programs before asking the driver for status.
// Keep the loader responsive while the large planetary tracer is linking.
export async function scenePrograms(gl,sources){
  const ext=gl.getExtension('KHR_parallel_shader_compile')
  const jobs=sources.map(source=>typeof source==='string'?link(gl,source):link(gl,source.fragment,source.vertex))
  if(ext){
    while(jobs.some(({program})=>!gl.getProgramParameter(program,ext.COMPLETION_STATUS_KHR))){
      if(gl.isContextLost())throw new GraphicsError('graphicsError')
      await new Promise(resolve=>setTimeout(resolve,12))
    }
  }
  return jobs.map(job=>check(gl,job))
}
