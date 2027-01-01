// Seamless height fields. All distances, including relief, are in
// texels. Store 12-bit elevation in RG and a material mask in B. An affine
// decode keeps both bilinear filtering and the generated mip chain valid.
const tau=Math.PI*2
const smooth=x=>x<=0?0:x>=1?1:x*x*(3-2*x)
const mix=(a,b,t)=>a+(b-a)*t
const amplitude=Array.from({length:9},(_,k)=>2**(-.83*k))
const ridgeGain=Array.from({length:9},(_,k)=>2**(-.87*k))

export function generateTerrain(){
  // Both tiles share the original seed sequence. Always build impacts first.
  let seed=11773
  function rand(){
    seed=(Math.imul(seed,1664525)+1013904223)>>>0
    return seed/4294967296
  }
  return {impacts:build(1536,false,rand),blocks:build(1024,true,rand)}
}

function build(size,stones,rand){
  const count=size*size
  const index=(x,y)=>(y+size)%size*size+(x+size)%size
  const height=new Float32Array(count)
  const tint=new Float32Array(count)
  const base=new Float32Array(count)
  const grain=new Float32Array(count)
  // Periodic value noise with a separate seed at each octave.
  function layer(n){
    const cells=new Float32Array(n*n)
    const mask=n-1
    for(let i=0;i<cells.length;i++)cells[i]=rand()*2-1
    return (x,y)=>{
      const u=x*n/size+n,v=y*n/size+n,a=Math.floor(u),b=Math.floor(v)
      const s=smooth(u-a),t=smooth(v-b)
      const l=(n&mask)===0?a&mask:a%n,r=l===mask?0:l+1
      const row=(n&mask)===0?b&mask:b%n
      const i=row*n,j=row+1===n?0:i+n
      return mix(mix(cells[i+l],cells[i+r],s),mix(cells[j+l],cells[j+r],s),t)
    }
  }
  const fields=Array.from({length:9},(_,k)=>layer(4<<k))
  const ax=layer(7),ay=layer(9)
  for(let y=0,i=0;y<size;y++)for(let x=0;x<size;x++,i++){
    const u=x+ax(x,y)*43+ay(x*4,y*4)*6
    const v=y+ay(x,y)*43+ax(x*4,y*4)*6
    const mask=smooth(.57+fields[0](u,v))
    let z=0,ridges=0,rough=1
    for(let k=1;k<fields.length;k++){
      const a=fields[k](u,v)
      z+=a*amplitude[k]
      if(!stones){
        const r=1-Math.abs(a)
        ridges+=(r*r-.45)*rough*ridgeGain[k]
        rough=mix(.35,1,r*r)
      }
    }
    const dust=fields[7](x,y)+.56*fields[8](x,y)
    base[i]=mask
    grain[i]=dust
    height[i]=stones?.3*dust+z*.9:11*ridges*(.24+mask)+z*3.4
    tint[i]=.45+.09*z+.045*dust+(rand()-.5)*(stones?.14:.024)
  }
  function stamp(x,y,r,reach,draw){
    const d=Math.ceil(r*reach)
    for(let j=-d;j<=d;j++)for(let i=-d;i<=d;i++){
      if(i*i+j*j>d*d)continue
      draw(index(x+i,y+j),i/r,j/r)
    }
  }
  function impact(x,y,r){
    const fresh=.19+.81*rand(),phase=tau*rand()
    const deep=(.19+.12*fresh)*r/(1+.009*r)
    const old=height[index(x,y)]
    const flat=smooth((r-8)/66)*(.42+rand()*.27)
    const ray=rand()>.94?1:.045
    const eccentric=rand()*.08
    stamp(x,y,r,ray===1?3.6:1.85,(i,u,v)=>{
      const angle=Math.atan2(v,u)
      const a=angle+phase
      const radius=Math.sqrt(u*u+v*v)
      const ripple=Math.sin(13*a)
      const broken=.037*Math.sin(a*3)+.026*Math.cos(7*a)+.014*ripple
      const d=radius*(1+broken+eccentric*Math.sin(2*a)+.006*grain[i])
      const wall=smooth((d-flat)/(1.03-flat))
      const floor=1-wall
      const rim=Math.exp(-Math.abs(1-d)*(6+fresh*6))
      const peak=flat===0?0:flat*.79*Math.exp(-radius*radius*45)
      const ejecta=smooth((2-d)/.92)*smooth((d-.88)*9)
      const azimuth=a+.056*ripple+.014*grain[i]
      const streak=.5+.26*Math.sin(azimuth*37)+.16*Math.sin(azimuth*23)+.08*Math.cos(5*a)
      const slump=flat===0||floor===0?0:(.035*Math.sin(23*d+streak*2)+.094*(streak-.5))*wall*floor*4*flat
      const uplift=rim*(.24+.032*grain[i]+.064*streak)+ejecta*.096*streak
      height[i]=mix(height[i],old,floor*fresh*.88)+deep*fresh*(uplift+peak-floor+slump)
      const spray=d<=.94?0:ray*streak**5*smooth((3.6-d)/2.55)*smooth((d-.94)*8)
      tint[i]+=fresh*(.14*rim-.08*floor+.056*ejecta+.36*spray)
    })
  }
  // Intersect tilted facets to get broken angular rocks rather than spheres.
  // Reuse seven cutting planes. Stamps run synchronously, so the inner
  // texel loop needs neither iterators nor per-rock arrays.
  const cuts=new Float64Array(28)
  function block(x,y,r){
    const h=.23+.58*rand(),k=.48+rand()*.5
    const phase=tau*rand(),ca=Math.cos(phase),sa=Math.sin(phase)
    const color=.17+rand()*.55
    for(let i=0;i<7;i++){
      const a=tau*(i+.46*rand())/7
      cuts[i*4]=Math.cos(a)
      cuts[i*4+1]=Math.sin(a)
      cuts[i*4+2]=.58+.43*rand()
      cuts[i*4+3]=.92+rand()*2
    }
    const tilt=.67*rand()-.33
    stamp(x,y,r,1.2,(i,u,v)=>{
      const a=ca*u+sa*v,b=(ca*v-sa*u)/k
      let z=.85+.26*a+tilt*b
      for(let k=0;k<28;k+=4){
        z=Math.min(z,(cuts[k+2]+cuts[k]*a+cuts[k+1]*b)*cuts[k+3])
        if(z<-.11)return // remaining cuts only lower z, grain adds at most .086
      }
      z+=grain[i]*.055
      if(z<0)return
      const protrusion=r*z*h
      const top=protrusion+.09*grain[i]
      if(top<height[i])return
      height[i]=top
      tint[i]=color+grain[i]*.078+.09*(rand()-.5)
    })
  }
  if(stones){
    for(let j=0;j<19500;j++){
      const x=Math.floor(rand()*size),y=Math.floor(rand()*size)
      if(rand()>.15+.9*base[index(x,y)])continue
      const r=1.3+27*rand()**14
      block(x,y,r)
      for(let k=0;k<r*.5;k++){
        const a=rand()*tau,d=r*(1+rand()*2.6)
        block(x+Math.round(d*Math.cos(a)),y+Math.round(d*Math.sin(a)),1+r*rand()*.31)
      }
    }
  }else{
    for(const [r,n] of [[115,10],[58,27],[31,74],[15,248],[8,720],[4,2050],[2,3800]]){
      for(let j=0;j<n;j++){
        const x=Math.floor(rand()*size),y=Math.floor(rand()*size)
        if(rand()>.43+base[index(x,y)])continue
        impact(x,y,r*(.62+rand()*.6))
      }
    }
  }
  const bytes=new Uint8Array(count*3)
  for(let i=0;i<count;i++){
    const sample=stones?(height[i]+4)/32:(height[i]+26)/44
    const code=Math.max(0,Math.min(4095,Math.round(sample*4095)))
    bytes[i*3]=code>>4
    bytes[i*3+1]=(code&15)*17
    bytes[i*3+2]=Math.max(0,Math.min(255,Math.round(tint[i]*255)))
  }
  return bytes
}
