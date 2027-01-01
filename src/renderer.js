// Never switch the canvas to another API after the cover has acquired it.
const requested=new URLSearchParams(location.search).get('renderer')
export const webgpu=requested==='webgpu'||(requested!=='webgl'&&!!navigator.gpu)

export async function createRenderer(canvas,flight,options){
  if(webgpu){
    const renderer=await import('./gpu/render.js')
    return renderer.createRenderer(canvas,flight,options)
  }
  const [{createRenderer},{FrameQueue,firstFrameReady},{GraphicsError}]=await Promise.all([
    import('./render.js'),import('./quality.js'),import('./gl.js')
  ])
  const draw=await createRenderer(canvas,flight,options)
  const gl=canvas.getContext('webgl2')
  canvas.dataset.renderer='webgl'
  draw.queue=new FrameQueue(gl)
  draw.ready=async()=>{
    const ready=await firstFrameReady(gl)
    if(gl.isContextLost())throw new GraphicsError('graphicsError')
    return ready
  }
  return draw
}
