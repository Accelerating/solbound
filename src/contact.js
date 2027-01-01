import {add,sub,scale,dot,len,norm,cross,clamp,turn,perpendicular} from './vector.js'

import {localVector,worldVector} from './ephemeris.js'

// All distances are kilometres. The normal is a planet-fixed direction,
// not a terrain normal. Keep orbital paths unchanged above 140 km.
const pad=.004
const feet=Array.from({length:8},(_,i)=>[Math.cos(i*Math.PI/4),Math.sin(i*Math.PI/4)])
// Landing gear absorbs a small impact. Normal loads hurt more than a
// skid. Use the incoming velocity, independent of where the pilot looks.
export function landingLoad(velocity,n,terrain){
  const vertical=dot(velocity,n)
  const horizontal=sub(velocity,scale(n,vertical))
  const slide=len(horizontal)
  let closing=Math.max(0,-vertical)
  if(terrain&&slide>.001){
    // The pad's average slope can miss the lip of a narrow ridge. Sample
    // the last 30 cm along the track and project onto its uphill face.
    const back=turn(n,norm(horizontal),-.0003/terrain.body.r)
    const grade=(terrain.sample(n)-terrain.sample(back))/.0003
    closing=Math.max(closing,(slide*grade-vertical)/Math.hypot(1,grade))
  }
  // Game tuning in km/s. The first quarter of the load is cushioned.
  const load=Math.hypot(closing/.095,slide/.18)
  const loss=Math.round(100*clamp((load-.25)/.75)**1.7)
  return {strength:clamp(load),loss}
}

export class Surface {
  constructor(body,sample){
    this.body=body
    this.source=sample
    this.sample=body.spin?n=>sample(localVector(body,n)):sample
  }
  radial(n,h){
    return h>=140?h:h+this.sample(n)*clamp((140-h)/100)
  }
  clearance(n,rho){
    if(rho>=140)return rho
    const z=this.sample(n)
    return rho<=40+z?rho-z:40+100*(rho-40-z)/(100-z)
  }
  point(n,h){
    return add(this.body.pos,scale(n,this.body.r+this.radial(n,h)))
  }
  // Test a landing footprint, including the centre. A flat average normal
  // alone would accept a narrow ridge or a boulder between the legs.
  survey(n){
    const x=worldVector(this.body,perpendicular(localVector(this.body,n))),y=cross(n,x),height=this.sample(n)
    let dx=0,dy=0
    const offsets=feet.map(([a,b])=>{
      const q=add(scale(x,a),scale(y,b))
      const dz=this.sample(turn(n,q,pad/this.body.r))-height
      dx+=a*dz/4
      dy+=b*dz/4
      return dz
    })
    let roughness=0
    for(let i=0;i<feet.length;i++){
      const [a,b]=feet[i]
      roughness=Math.max(roughness,Math.abs(offsets[i]-dx*a-dy*b))
    }
    const slope=Math.atan(Math.hypot(dx,dy)/pad)*180/Math.PI
    const reason=slope>16?'tooSteep':roughness>.00085?'unevenGround':null
    return {slope,roughness,reason}
  }
  landingSite(n,vertical){
    const {reason}=this.survey(n)
    if(!reason)return {site:n,distance:0}
    if(vertical)return {reason}
    const x=worldVector(this.body,perpendicular(localVector(this.body,n))),y=cross(n,x)
    for(const distance of [.006,.012,.024,.045,.08,.13,.2,.3]){
      for(let i=0;i<16;i++){
        const dir=turn(x,y,i*Math.PI/8)
        const site=turn(n,dir,distance/this.body.r)
        if(!this.survey(site).reason)return {site,distance}
      }
    }
    return {reason:'noLandingSite'}
  }
  // Sweep the whole segment instead of just testing its endpoint. Shrink
  // steps near terrain and bracket the first hit even when the far end
  // has already cleared a ridge. The reticle casts a longer, coarser ray.
  trace(start,delta,clearance,aim=false){
    const origin=sub(start,this.body.pos),length=len(delta)
    if(!length)return null
    const dir=scale(delta,1/length),r=this.body.r
    const gap=p=>len(p)-r-this.sample(norm(p))
    const step=aim?.003:Math.max(.0004,length/256)
    let d=0
    for(let i=0;i<(aim?380:260)&&d<length;i++){
      const next=Math.min(length,d+Math.max(step,clearance*(aim?.6:.28)))
      const p=add(origin,scale(dir,next))
      clearance=gap(p)
      if(clearance<=0){
        let hi=next
        for(let j=0;j<14&&hi-d>1e-7;j++){
          const mid=(hi+d)/2
          if(gap(add(origin,scale(dir,mid)))>0)d=mid
          else hi=mid
        }
        return norm(add(origin,scale(dir,hi)))
      }
      d=next
    }
    return null
  }
  // A smooth arc clears intervening ridges. The end of the approach is
  // vertical, so small rocks never cause pitch changes during the flare.
  approach(entry,tangent,angle){
    const from=this.sample(entry),to=this.sample(turn(entry,tangent,angle))
    let peak=0
    for(let i=1;i<64;i++){
      const u=i/64
      const z=this.sample(turn(entry,tangent,angle*u))
      peak=Math.max(peak,(z-from-(to-from)*u)/(4*u*(1-u)))
    }
    peak+=Math.min(.08,angle*this.body.r*.12)
    return u=>from+(to-from)*u+4*peak*u*(1-u)
  }
}
