// The sun is a disc, not a point. Work in angular units so a near horizon,
// a small transit and a total eclipse all use the same contact geometry.
import {bodies,solarAngle,solarCloseRange,saturnAxes,saturnEquator,saturnPole} from './flight.js'
import {add,sub,scale,norm,dot,len,cross,clamp,smooth} from './vector.js'

export function discLight(sun,body,d){
  if(d>=sun+body)return 1
  if(d<=Math.abs(body-sun))return body>=sun?0:1-(body/sun)**2
  const sector=(a,b)=>{
    const x=clamp((d*d+a*a-b*b)/(2*d*a),-1,1)
    return a*a*(Math.acos(x)-x*Math.sqrt(1-x*x))
  }
  return clamp(1-(sector(sun,body)+sector(body,sun))/(Math.PI*sun*sun))
}

export function saturnStretch(v){
  const pole=saturnAxes[1]
  return add(v,scale(pole,dot(pole,v)*(saturnEquator/saturnPole-1)))
}

// Estimate the skyline along the solar azimuth, using the same height
// samples as collision. The eye sits three metres above the landing gear.
function ridgeAngle(f,sun,edge){
  if(f.alt>=3||edge<-.35||edge>.95)return 0
  const n=f.normal,r=f.body.r
  const along=norm(sub(sun,scale(n,dot(sun,n))))
  const eye=len(sub(f.pos,f.body.pos))-r+.003
  const horizon=Math.acos(r/(r+f.alt+.003))
  let slope=-Math.tan(horizon)
  for(let d=.006;d<12;d*=1.42){
    const at=norm(add(n,scale(along,d/r)))
    slope=Math.max(slope,(f.terrain.sample(at)-eye)/d-d/(2*r))
  }
  return (Math.atan(slope)+horizon)*smooth((3-f.alt)/1.5)*smooth((.95-edge)/.32)
}

// Project the discs into the same camera frame as the ray tracer. The
// metering pass is analytical and never reads pixels back from the GPU.
export function sunlightAt(f){
  const star=sub(bodies[0].pos,f.pos),distance=len(star)
  const sun=norm(star),radius=solarAngle(distance),projected=distance>solarCloseRange
  const earth=(f.world||bodies)[3]
  const range=len(sub(f.pos,earth.pos))
  // Lift accelerates with altitude. Spread the fade over the last decade
  // of atmosphere independently of the much longer orbital size correction.
  const skySun=1-smooth(Math.log10(Math.max(1,(range-earth.r)/10)))
  let light=1,gap=Math.PI,blocker=null,glint=sun
  for(const b of f.world||bodies){
    if(!b.id)continue
    const v=b===f.body&&f.hasTerrain?scale(f.normal,-(b.r+f.alt)):sub(b.pos,f.pos)
    const z=dot(v,sun)
    const r=b.id===2?b.r+66:b.id===6?saturnEquator:b.r
    if(z>=distance||z< -r&&len(v)>r*2)continue
    if(b.id===2&&len(v)<r){
      light=0;blocker=b;gap=-Math.PI
      break
    }
    const center=b.id===6?saturnStretch(v):v
    const ray=b.id===6?norm(saturnStretch(sun)):sun
    const angular=Math.asin(clamp(r/len(center)))
    let sep=Math.atan2(len(cross(center,ray)),dot(center,ray))
    if(b===f.body&&f.hasTerrain&&b.id!==2)sep-=ridgeAngle(f,sun,sep-angular)
    const edge=sep-angular
    // A tiny distant transit should not trigger a full sunset flare.
    // Narrow the lens veil for distant planets so a small body many
    // diameters away from the Sun cannot light up the whole sky.
    if(angular>radius*.2)gap=Math.min(gap,edge/Math.min(1,angular/.2))
    if(edge>=radius)continue
    const fraction=discLight(radius,angular,sep)
    if(fraction>=light)continue
    // The strongest glare follows the remaining crescent. It disappears
    // at totality, while the exposed part of the solar corona can remain.
    const away=norm(sub(scale(sun,z),v))
    const offset=clamp((radius-edge)/2,0,radius)*smooth((1-fraction)/.4)*smooth(sep/(radius*.1))
    glint=norm(add(sun,scale(away,Math.tan(offset))))
    light=fraction
    blocker=b
    if(!light)break
  }
  return {sun,radius,projected,skySun,light,gap,blocker,glint}
}

function inFrame(f,dir,extent,fov,aspect){
  const z=dot(f.forward,dir)
  const x=Math.atan2(Math.abs(dot(f.right,dir)),z)-Math.atan(fov*aspect)
  const y=Math.atan2(Math.abs(dot(f.up,dir)),z)-Math.atan(fov)
  const edge=Math.max(x,y)
  return 1-smooth((edge+extent+.14)/(2*extent+.18))
}

// Let a bright parent filling the sky close the aperture even when the
// local terrain is dark. Suppress hidden discs and views beneath Titan haze.
export function parentMeter(f,sun,fov,aspect){
  const id=f.body.id===9?3:f.body.primary
  if(!id)return 0
  const parent=(f.world||bodies)[id]
  const offset=sub(parent.pos,f.pos)
  const dir=norm(offset),angle=Math.asin(clamp(parent.r/len(offset)))
  const horizon=Math.acos(clamp(f.body.r/(f.body.r+Math.max(0,f.alt))))
  const rise=Math.asin(clamp(dot(dir,f.normal),-1,1))+horizon
  const visible=smooth((rise+angle)/Math.max(.001,2*angle))
  const phase=.5-.5*dot(dir,sun)
  return visible*inFrame(f,dir,angle,fov,aspect)*phase*smooth(angle/.52)
}

export class LightMeter {
  update(f,fov,aspect,dt){
    const solar=sunlightAt(f)
    const {light,radius,sun}=solar
    const b=f.body
    const facing=inFrame(f,sun,radius,fov,aspect)
    const limb=Math.asin(clamp(b.r/(b.r+f.alt)))
    const view=inFrame(f,scale(f.normal,-1),limb,fov,aspect)
    const sunUp=dot(f.normal,sun)
    const air=b.id===12?1-smooth(f.alt/125):b.id===3?1-smooth(f.alt/72):b.id===4?1-smooth(f.alt/47):
      b.id===2?1-smooth(f.alt/145):f.deepAtmosphere?1-smooth(f.alt/460):0
    // Suppress the photocell response to the sun inside dense clouds.
    const veil=b.id===2||b.id===12||f.deepAtmosphere?air:0
    const direct=light*facing*(1-veil)*(.66+.34*smooth(radius/.09))
    // During an eclipse the sub-ship point can be in full daylight
    // geometrically while the only direct source is hidden.
    const daylight=solar.blocker&&solar.blocker!==b?light:1
    const phase=smooth((sunUp+.49)/1.34)*daylight
    const reflected=view*smooth(limb/.56)*phase
    const parent=parentMeter(f,sun,fov,aspect)*(1-veil)
    const ambient=Math.max(reflected,air*daylight*smooth((sunUp+.2)/.56),parent)
    // Centre weighting keeps peripheral sunlight from darkening the
    // whole sky as aggressively as looking straight at the photosphere.
    const centre=smooth((dot(f.forward,sun)-.63)/.37)
    const target=1.14-.15*ambient-(.203+.112*centre)*Math.sqrt(direct)
    const stars=(1-.975*smooth(direct**.4/.83))*(1-.77*ambient)
    // Dark adaptation is deliberately slower than adjusting to direct light.
    // Reset for a new flight, freeze in a menu, integrate by elapsed time.
    const fresh=this.flight!==f
    const ease=(now,want,open,close)=>fresh?want:
      want+(now-want)*Math.exp(-Math.max(0,dt)/(want>now?open:close))
    this.gain=ease(this.gain,target,1.8,.22)
    this.stars=ease(this.stars,stars,2.55,.26)
    this.flight=f
    // Leave the existing heat, lightning and failure sequences in charge
    // when there is no longer a clear view of space.
    const scene=b.id===0?smooth(f.alt/70000):f.deepAtmosphere?smooth(f.alt/1600):
      b.id===2?smooth((f.alt-55)/90):1
    return {...solar,gain:this.gain,starlight:this.stars,ambient,scene,
      cabin:light*(1-veil)*(1-f.fallProgress)}
  }
}
