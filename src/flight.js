import {t} from './i18n.js'
import {recordLoss} from './failure.js'

import {add,sub,scale,dot,len,norm,cross,clamp,mix,smooth,turn,perpendicular} from './vector.js'
import {Surface,landingLoad} from './contact.js'
import {LandingSpring} from './landing.js'
import {Ephemeris,worldVector,localVector,timeRates,identity} from './ephemeris.js'
export {add,sub,scale,dot,len,norm,cross,clamp,smooth}
const sunDir=norm([-.89,.485,-.12]), side=norm(cross(sunDir,[0,1,0]))
const sun=scale(sunDir,3600000)
// Radius (km) and GM (km³/s²), rounded from JPL DE440 system values.
// https://ssd.jpl.nasa.gov/astro_par.html
const data=[
  ['Sun',696340,132712440041.28,0,0,'#ffad4b','star'],
  ['Mercury',2440,22031.869,2.51,1.8,'#b4aaa1','rocky'],
  ['Venus',6052,324858.592,2.94,-1.1,'#e7b47b','rocky'],
  ['Earth',6371,398600.436,3.6,0,'#589deb','rocky'],
  ['Mars',3390,42828.376,5.48,2.9,'#cd7650','rocky'],
  ['Jupiter',69911,126712764.1,10.8,-.42,'#e2b591','gasGiant'],
  ['Saturn',58232,37940584.842,16,1.16,'#e3cc9c','gasGiant'],
  ['Uranus',25362,5794556.4,23,2.25,'#9ad9e1','iceGiant'],
  ['Neptune',24622,6836527.101,32,-2,'#557ffe','iceGiant'],
  ['Moon',1737,4902.8,0,0,'#bfc1c8','satellite'],
  // JPL satellite mean radii and GM. The positions are staged below.
  // https://ssd.jpl.nasa.gov/sats/phys_par/
  ['Europa',1560.8,3202.7121,0,0,'#c6dae2','satellite'],
  ['Io',1821.49,5959.91547,0,0,'#e1ad55','satellite'],
  ['Titan',2574.76,8978.1371,0,0,'#e8a15d','satellite'],
  ['Enceladus',252.1,7.21037,0,0,'#d4e9ff','satellite']
]
export const bodies=data.map(([en,r,mu,orbit,angle,color,type],id)=>({
  get name(){return t(en)},
  get destination(){return t(id===0?'theSun':id===9?'theMoon':en)},
  get type(){return t(type)},
  get desc(){return t('info'+en)},
  en,r,mu,color,id,fatal:id===0||id>=5&&id<=8,
  pos:id===9?[-29400,8500,-27500]:add(sun,scale(turn(sunDir,side,angle),-orbit*1e6))
}))


// World-space axes of the equirectangular Earth maps. The renderer and
// optional geographical starts must use the same tilt and prime meridian.
export const earthAxes=[[1,0,0],[0,1,0],[0,0,1]].map(axis=>{
  for(const [i,j,a] of [[0,2,1.53],[1,2,.35],[0,1,-.35]]){
    const x=axis[i],y=axis[j]
    axis[i]=x*Math.cos(a)-y*Math.sin(a)
    axis[j]=x*Math.sin(a)+y*Math.cos(a)
  }
  return axis
})
// At the reference epoch the lunar prime meridian faces Earth.
const subEarth=norm(sub(bodies[3].pos,bodies[9].pos))
const lunarEast=norm(cross([0,1,0],subEarth))
export const moonAxes=[lunarEast,cross(subEarth,lunarEast),subEarth]
// Initial season and rotation in the compressed solar system. From Earth's
// approach, Tharsis and Valles Marineris are both on the sunlit hemisphere.
const marsNorth=norm([.36,1,.23])
const marsEast=norm(cross(marsNorth,sub(sun,bodies[4].pos)))
const marsPrime=turn(cross(marsEast,marsNorth),marsEast,82*Math.PI/180)
export const marsAxes=[cross(marsNorth,marsPrime),marsNorth,marsPrime]
// Put the same vortex under the reticle, on the photographic map and in
// procedural mode. The third axis points straight at its centre.
const jovianEntry=norm(sub(bodies[3].pos,bodies[5].pos))
const jovianEast=norm(cross([0,1,0],jovianEntry))
const redSpot=turn(jovianEntry,cross(jovianEntry,jovianEast),.132)
export const jupiterAxes=[jovianEast,cross(redSpot,jovianEast),redSpot]
// Fixed northern summer. Tilt the rotation axis relative to the normal
// of the game's actual orbital plane, independently of camera orientation.
const ecliptic=norm(cross(side,sunDir))
const uranusSun=norm(sub(sun,bodies[7].pos))
const season=turn(uranusSun,cross(ecliptic,uranusSun),.89)
const uranusPole=turn(ecliptic,season,97.77*Math.PI/180)
const uranusEast=norm(cross(uranusPole,uranusSun))
export const uranusAxes=[uranusEast,uranusPole,cross(uranusEast,uranusPole)]
const passLongitude=.89,capLatitude=68.5*Math.PI/180
const equatorTime=10,polarTime=23
// The Voyager-era vortex is fixed in the southern hemisphere. Aim at
// the methane-ice clouds on its northern rim, not at the centre of the oval.
const neptuneEntry=norm(sub(bodies[3].pos,bodies[8].pos))
const darkSpot=turn(neptuneEntry,norm(cross([0,1,0],neptuneEntry)),.31)
const iceEast=norm(cross([.27,1,0],darkSpot))
export const neptuneAxes=[iceEast,cross(darkSpot,iceEast),darkSpot]
const northIce=neptuneAxes[1]
export const neptunePole=turn(northIce,darkSpot,-22*Math.PI/180)
const neptuneGeo=[iceEast,neptunePole,cross(iceEast,neptunePole)]
export const cloudFront=norm(add(darkSpot,add(scale(northIce,.132),scale(iceEast,-.04))))
// Ring plane, northern jet and cloud bands share this fixed seasonal frame.
// The prime meridian faces the Sun. Ring distances are in kilometres.
const saturnNorth=norm([.34,.88,-.36])
const saturnEast=norm(cross(saturnNorth,sub(sun,bodies[6].pos)))
export const saturnAxes=[saturnEast,saturnNorth,cross(saturnEast,saturnNorth)]
// Initial placement on compressed orbits. The facing meridian and the landscape are
// body-fixed. Looking away or flying over the horizon really hides the giant.
export const outerMoons=bodies.slice(10)
function placeMoon(moon,primary,axes,distance,azimuth,tilt,latitude,elevation,bank){
  const [east,north,zero]=axes
  const outward=turn(turn(zero,east,azimuth),north,tilt)
  moon.pos=add(primary.pos,scale(outward,distance))
  moon.primary=primary.id
  const prime=scale(outward,-1)
  const x=norm(cross(north,prime)),pole=cross(prime,x)
  moon.axes=[x,pole,prime]
  const light=norm(sub(sun,moon.pos))
  const toward=dot(x,light)>0?x:scale(x,-1)
  const up=turn(turn(toward,pole,latitude),prime,elevation)
  const along=norm(sub(prime,scale(up,dot(prime,up))))
  const forward=turn(along,cross(along,up),bank)
  moon.landscape=[cross(forward,up),forward,up]
}
placeMoon(bodies[10],bodies[5],jupiterAxes,109000,.51,-.19,.64,.235,-.17)
placeMoon(bodies[11],bodies[5],jupiterAxes,96500,-1.07,.085,-.38,.29,.24)
placeMoon(bodies[12],bodies[6],saturnAxes,224000,1.54,.18,.48,.17,-.28)
placeMoon(bodies[13],bodies[6],saturnAxes,157000,-.85,.21,-.53,.25,-.15)
// Spin axes in the inertial frame. The storm normal is not the pole.
const poles=[ecliptic,[0,1,0],[0,1,0],earthAxes[1],marsNorth,
  turn(jupiterAxes[1],redSpot,-.354),saturnNorth,uranusPole,neptunePole,
  moonAxes[1],...outerMoons.map(b=>b.axes[1])]
// One-bar radii. Stretch polar components to intersect a sphere, using
// the identical transform for the cockpit reticle, contact and rendering.
export const saturnEquator=60268,saturnPole=54364
const polarScale=saturnEquator/saturnPole
function radiusAt(b,n){
  if(b.id!==6)return b.r
  return saturnEquator/Math.sqrt(1+(polarScale**2-1)*dot(n,saturnNorth)**2)
}
export function height(pos,b){
  const p=sub(pos,b.pos)
  return len(p)-(b.id===6?radiusAt(b,norm(p)):b.r)
}
const ringRadial=turn(saturnAxes[2],saturnEast,1.02)
const ringAlong=cross(saturnNorth,ringRadial)
const ringCrossing=15,ringExit=29
// At the southern end of the arc the B ring hangs over the equator.
// Ease into a glancing pass, then carry the remaining momentum into the fall.
const skimSink=2.5,skimSpeed=17
const saturnDepth=t=>skimSink*t+1.37*Math.max(0,t-3.6)**2
export function ringPosition(pos,world=bodies){
  const delta=sub(pos,world[6].pos)
  return saturnAxes.map(axis=>dot(axis,delta))
}
const plungeDuration=body=>body.id===5?18:12.6
const skimDuration=23,skimDistance=16800
const plungeDepth=t=>t*(12+.5*t)
// Flash phase is shared by the volume lighting, hull vibration and audio.
const jovianPeaks=[.55,.87,1,.73,.6,.23]
const strikesByPlanet={
  5:[1.85,4.96,7.42,8.38,10.72,13.28],
  6:[2.47,5.83,8.09,10.1,11.86],
  7:[3.1,7.48,10.88],
  8:[2.18,5.42,8.66,11.18]
}
// Density coefficient and scale height (km) in accelerated free fall.
const cloudDrag={5:[.085,62],6:[.1875,16],7:[.085,38],8:[.089,52]}
// Spend the last third of the pass in the cloud banks. Match radial
// velocity at the reference radius to the first instant of the plunge.
const cloudFraction=(p,duration,alt)=>{
  const rate=Math.min(1,12*duration/Math.max(.001,alt))
  return (1-smooth(p))**2.4+rate*(1-p)*smooth(p)
}
function earthNearHorizon(n){
  const up=dot(n,subEarth)
  return up>0&&up<.46
}
function mapSite(axes,latitude,longitude){
  if(!Number.isFinite(latitude)||!Number.isFinite(longitude)||Math.abs(latitude)>90||Math.abs(longitude)>180)return null
  const lat=latitude*Math.PI/180,lon=longitude*Math.PI/180
  const [east,pole,prime]=axes
  return turn(turn(prime,east,lon),pole,lat)
}
export const satelliteSite=(b,lat,lon)=>mapSite(b.axes,lat,lon)
export const earthSite=(lat,lon)=>mapSite(earthAxes,lat,lon)
export const moonSite=(lat,lon)=>mapSite(moonAxes,lat,lon)
export const marsSite=(lat,lon)=>mapSite(marsAxes,lat,lon)
export const uranusSite=(lat,lon)=>mapSite(uranusAxes,lat,lon)
export const neptuneSite=(lat,lon)=>mapSite(neptuneGeo,lat,lon)
export const saturnSite=(lat,lon)=>mapSite(saturnAxes,lat,lon)
// Inverse of mapSite in the rotating surface frame. On Jupiter the storm
// is on the prime meridian, away from the equator.
const coordinates=[
  [side,ecliptic,cross(side,ecliptic)],identity,identity,earthAxes,marsAxes,
  [jovianEast,poles[5],cross(jovianEast,poles[5])],saturnAxes,uranusAxes,neptuneGeo,moonAxes
]
export function siteCoordinates(f){
  const [east,pole,prime]=f.body.axes||coordinates[f.body.id]
  const n=localVector(f.body,f.normal)
  return {lat:Math.asin(clamp(dot(n,pole),-1,1))*180/Math.PI,
    lon:Math.atan2(dot(n,east),dot(n,prime))*180/Math.PI}
}
export function nearest(pos,world=bodies){
  // A distant satellite should not take over the giant's orbit or
  // ring pass just because its centre happens to be closer to the eye.
  let best=world[0],gap=height(pos,best)
  for(const b of world){
    const h=height(pos,b)
    if(b.primary&&h>6*b.r+1200)continue
    if(h<gap){best=b;gap=h}
  }
  return best
}
// First sighting and the final parking orbit are different distances.
// The altitude grows more slowly than radius, so giants fill much more sky.
export const approachRadius=b=>b.r*(b.id===7?4.05:b.id===6?3.75:2.25)
export const orbitRadius=b=>b.r+Math.min(.94*b.r,Math.max(850,Math.sqrt(b.r)*19))
export const withinApproach=(pos,b,world=bodies)=>len(sub(pos,b.pos))<=approachRadius(b)*1.04&&
  (!(b.id===5||b.id===6)||nearest(pos,world)===b)
// Work in the planet's local frame during approach. Between bodies their
// display distances are compressed (~42x), especially important for the Sun.
// Blend out of each local field before reaching the next one.
export function gravityAt(pos,world=bodies){
  // The compressed giant fields encompass their moons. Enter the moon's
  // local reference frame smoothly, including when coasting outwards.
  for(let i=10;i<world.length;i++){
    const moon=world[i]
    const delta=sub(moon.pos,pos)
    const distance=Math.max(moon.r,len(delta))
    const ratio=distance/approachRadius(moon)
    if(ratio>=1.44)continue
    const local=scale(delta,moon.mu/distance**3)
    return ratio<=1.04?local:mix(local,systemGravity(pos,world),smooth((ratio-1.04)/.4))
  }
  return systemGravity(pos,world)
}
function systemGravity(pos,world){
  const far=[0,0,0]
  let local,weight=0
  for(const b of world){
    const delta=sub(b.pos,pos)
    const distance=Math.max(b.r,len(delta))
    const factor=b.mu/(distance**3)
    const ratio=distance/approachRadius(b)
    if(ratio<=1.04&&!b.primary)return scale(delta,factor)
    if(ratio<1.44&&!b.primary){
      weight=1-smooth((ratio-1.04)/.4)
      local=scale(delta,factor)
    }
    for(let i=0;i<3;i++)far[i]+=delta[i]*factor/(42*42)
  }
  return local?mix(far,local,weight):far
}
// Enlarge the apparent diameter across all planetary orbits for readability.
const solarMagnification=4
export const earthSunRadius=.53*solarMagnification*Math.PI/360
// One visual radius for all planetary orbits. Inside Mercury's orbit,
// blend back to the collision sphere before the close solar flyby.
const visualSun=len(sun)*Math.sin(earthSunRadius)
export const solarCloseRange=1200000
export function solarAngle(distance){
  const blend=smooth((2450000-distance)/(2450000-solarCloseRange))
  const size=visualSun*Math.pow(bodies[0].r/visualSun,blend)
  return Math.asin(clamp(size/distance))
}
const sunSize=b=>solarAngle(len(sub(sun,b.pos)))
const limb=(b,h)=>Math.asin(b.r/(b.r+h))
// At the limb the observer is one planetary radius off the Sun axis.
const sunsetAngle=(b,h)=>Math.PI-limb(b,h)-Math.asin(b.r/len(sub(sun,b.pos)))-sunSize(b)*.9
const heightFraction=(b,p)=>b.fatal?(1-smooth(p))*.84+.16*(1-p*p):(1-smooth(p))**2
const hoverHeight=.025 // km of ground clearance after a short takeoff tap
const lowFlightCeiling=2
const terrainRange=180
const moonSink=1.1 // km/s across the handoff to the landing controller
const descentAssistCeiling=80
// Compress the otherwise minutes-long fall near the Sun and giant planets.
// Falling the same distance in 1/20 the time takes 20² the acceleration.
// Fade in over the approach, keeping the physical field for the g meter.
const fallTimeScale=20
function gravityScale(body,alt){
  if(!body.fatal){
    // Compress the final approach, but keep true surface gravity in the
    // hover envelope and unscaled orbital motion farther out.
    const extent=Math.min(400,.2*body.r)
    return 1+48*smooth((alt-lowFlightCeiling)/16)*smooth(1-alt/extent)
  }
  const weight=smooth((1.25-alt/body.r)/1.1)
  return 1+(fallTimeScale**2-1)*weight
}
const approach=(value,target,step)=>value+clamp(target-value,-step,step)

// Each axis builds thrust independently, sampled at the middle of a tick.
function driveRate(held,dt,limit,low,alt){
  const t=held-dt*.5
  const start=low?(.03+.045*smooth(alt/.35))/1.75:Math.min(.17*limit,.05+.00025*limit,2)
  const full=low?limit/1.75:.75*limit
  const gain=low?smooth((t-.25)/1.25):clamp(t/4)**2
  return start+(full-start)*gain
}
// Slow taps glide briefly. Full-speed maneuvers take longer to settle.
const coastRate=(speed,limit,response)=>speed/(.4+(response-.4)*clamp(speed/limit))

// The game spans metres per second to interplanetary cruise. Size the
// retro burn when it starts, then keep that force as the local drive
// ceiling drops. A short tap stays precise, a fast dive takes seconds.
function brakeDuration(speed){
  return Math.min(4.4,.24+.49*speed/(speed+.24)+.32*Math.log1p(speed))
}
const brakeForce=speed=>speed/brakeDuration(speed)
const trimForce=(g,alt)=>.08+1.8*g+.45*smooth(alt/100)
const trimRate=(speed,alt)=>brakeForce(speed)*smooth((alt-80)/300)

// First intersection with the visible hemisphere, in planet-relative km.
// Used for distant targets. Close to solid ground the local height field takes over.
export function surfaceDistance(pos,dir,b){
  let toCenter=sub(b.pos,pos),unit=1,r=b.r
  if(b.id===6){
    const stretch=v=>add(v,scale(saturnNorth,(polarScale-1)*dot(saturnNorth,v)))
    toCenter=stretch(toCenter)
    const ray=stretch(dir)
    unit=len(ray)
    dir=scale(ray,1/unit)
    r=saturnEquator
  }
  const forward=dot(toCenter,dir)
  if(forward<=0)return Infinity
  const offset=cross(toCenter,dir)
  const d=r*r-dot(offset,offset)
  return d<0?Infinity:Math.max(0,(forward-Math.sqrt(d))/unit)
}
function levelHeading(n,right){
  const across=cross(n,right)
  return len(across)>.0001?norm(across):perpendicular(n)
}
function heading(n,forward,right){
  const flat=sub(forward,scale(n,dot(n,forward)))
  return len(flat)>.0001?norm(flat):levelHeading(n,right)
}

// Split obstructed legs outside the exclusion sphere. In particular, a course
// to an outer planet may initially lead straight through Earth or the Sun.
export function planRoute(start,target,world=bodies){
  let points=[start,target.pos]
  for(let n=0;n<80;n++){
    let changed=false
    for(let i=1;i<points.length;i++){
      const p=points[i-1],q=points[i],d=sub(q,p)
      for(const b of world){
        if(b===target)continue
        const rad=Math.min(b.r*1.2,len(sub(p,b.pos)),len(sub(q,b.pos)))
        const t=clamp(dot(sub(b.pos,p),d)/dot(d,d))
        const offset=sub(mix(p,q,t),b.pos)
        if(len(offset)>=rad-1e-5)continue
        const outward=len(offset)<.001?perpendicular(norm(d)):norm(offset)
        points.splice(i,0,add(b.pos,scale(outward,b.r*1.56)))
        changed=true
        break
      }
      if(changed)break
    }
    if(!changed)break
  }
  points.shift()
  return points
}

export const eclipseDuration=38

export class Flight {
  constructor(assisted=true){
    this.assisted=assisted
    this.world=bodies
    this.pos=[-2850,950,12550]
    this.forward=[0,0,-1];this.up=[0,1,0];this.right=[1,0,0]
    this.target=bodies[3]
    this.resetDrive()
    this.speed=0;this.verticalSpeed=0;this.power=0;this.time=0
    this.phase='free';this.elapsed=0;this.heat=0;this.damage=0;this.depth=0
    this.refresh()
  }
  // Replay constructors describe the epoch and can seek without advancing
  // orbital time. Attach a private clock when the pilot enters the scene.
  startClock(){
    if(this.clock)return this
    this.clock=new Ephemeris(bodies,poles,ecliptic)
    this.world=this.clock.world
    this.body=this.world[this.body.id]
    this.target=this.world[this.target.id]
    if(this.terrain)this.terrain=new Surface(this.body,this.terrain.source)
    return this
  }
  get observing(){return !!this.clock&&this.clock.rate!==1}
  setRate(rate){
    if(this.locked||!timeRates(this).includes(rate))return
    this.startClock()
    if(rate!==1){
      this.cancel()
      this.resetDrive()
      this.speed=this.verticalSpeed=this.horizontalSpeed=this.power=0
      this.observationStart=this.time
      this.obstacle=this.groundMessage=null
    }
    const resume=this.observing&&rate===1
    this.clock.rate=rate
    if(resume)this.refresh()
  }
  refresh(){
    if(!this.observing)this.body=nearest(this.pos,this.world)
    this.normal=norm(sub(this.pos,this.body.pos))
    const rho=height(this.pos,this.body)
    if(this.terrain&&(this.terrain.body!==this.body||rho>=terrainRange)){
      this.terrain=null
      this.obstacle=null
      this.groundMessage=null
    }
    this.alt=Math.max(0,this.terrain?this.terrain.clearance(this.normal,rho):rho)
    this.gravity=gravityAt(this.pos,this.world)
    this.gravityScale=gravityScale(this.body,this.alt)
  }
  get nearGround(){return !this.body.fatal&&this.alt<terrainRange}
  get hasTerrain(){return !!this.terrain}
  radialHeight(n,h){return this.terrain?this.terrain.radial(n,h):h}
  bindTerrain(body,sample){
    if(body!==this.body||!this.nearGround||sample===this.terrain?.source)return
    this.terrain=new Surface(body,sample)
    // A streaming upgrade must not bury the ship or make it jump in AGL.
    let n=this.normal,h=this.alt
    if(this.phase==='landed'){
      const result=this.terrain.landingSite(n,false)
      if(result.site)n=result.site
      else{
        this.setPhase('hover')
        this.notifyGround(result.reason)
        h=hoverHeight
      }
    }
    this.pos=this.terrain.point(n,h)
    this.refresh()
    this.sunsetSite=null
    if(this.phase==='descent'&&!this.sunset)this.planLanding()
  }
  notifyGround(key){
    this.groundMessage=key
    this.messageUntil=this.time+3
  }
  get recentDamage(){
    return this.touchdown&&!this.locked&&this.time-this.touchdown.at<3?this.touchdown.loss:0
  }
  get groundNotice(){return this.time<this.messageUntil?this.groundMessage:null}
  get strongGravity(){return this.body.fatal&&this.gravityScale>1}
  get stabilized(){return this.assisted&&!this.strongGravity}
  get view(){return {forward:this.forward,right:this.right,up:this.up}}
  get guided(){return ['route','orbit','descent','launch'].includes(this.phase)}
  get locked(){return ['fall','dead','impact'].includes(this.phase)}
  get deepAtmosphere(){return this.body.id>=5&&this.body.id<=8}
  // The hull and the sound field respond to the same passing gusts.
  get gust(){
    if(this.body.id!==8||this.alt>260)return 0
    const t=this.time
    const pulse=.48+.26*Math.sin(2.9*t+Math.sin(t))+.16*Math.cos(t*6.7)+.1*Math.sin(t*11.3)
    return pulse*smooth((260-this.alt)/197)*(1-.65*smooth(this.depth/120))
  }
  // Recoverable loss of thrust above the reference surface. Use altitude
  // rather than the approach script, including after a manual takeover.
  get overload(){
    if(!this.body.fatal)return 0
    const warning=this.body.id===0?8800:175
    return smooth(1-this.alt/warning)
  }
  get engineAuthority(){
    if(this.locked)return 0
    return 1-this.overload*(this.body.id===8?.52:.41)
  }
  get temperature(){
    if(this.body.id===7)return 22-204*this.fallProgress
    return 22+this.heat*360
  }
  get fallProgress(){
    if(this.phase==='dead'&&this.body.fatal)return 1
    return this.phase==='fall'?clamp(this.elapsed/(this.deepAtmosphere?plungeDuration(this.body):this.solarFall.duration)):0
  }
  get discharge(){
    if(this.phase!=='fall'||!this.deepAtmosphere)return [0,0,0]
    const strikes=strikesByPlanet[this.body.id]
    const index=strikes.findLastIndex(start=>this.elapsed>=start)
    if(index<0)return [0,0,0]
    const age=this.elapsed-strikes[index]
    if(this.body.id===5){
      // Short return strokes illuminate the same channel. The last cells
      // recede before the frame gives way, leaving only the sound of strain.
      const peak=jovianPeaks[index]
      const flash=Math.exp(-age*5.8)+.58*Math.exp(-Math.abs(age-.19)*28)
      return [index+1,plungeDepth(strikes[index]),age<1?peak*Math.min(1,flash):0]
    }
    const pulse=Math.exp(-age*6)+.42*Math.exp(-Math.abs(age-.16)*25)
    const depth=this.ringSkim?saturnDepth:plungeDepth
    return [index+1,depth(strikes[index]),age<1?pulse:0]
  }
  get close(){return this.body===this.target&&this.local}
  get local(){return withinApproach(this.pos,this.body,this.world)}
  speedLimit(boost=false){
    if(this.phase==='hover')return .1+.2*smooth(this.alt/.35)
    if(boost)return Math.min(3e6,Math.max(3000,this.alt*3))
    return clamp(.06+this.alt*1.12,.1,1.6e6)
  }
  // Estimate altitude lost under a full retro burn with the current
  // authority. Use the velocity, never the reticle, to reject flybys.
  get brakeWarning(){
    const sink=-this.verticalSpeed
    if(this.phase!=='free'||this.observing||sink<.05||this.alt<.001)return null
    const drive=this.driveForward?this.cruiseVelocity():[0,0,0]
    const speed=len(drive)
    const time=speed?speed/((this.brakeRate||brakeForce(speed))*this.engineAuthority):0
    const fall=-dot(this.drift,this.normal)
    const g=len(this.gravity)*this.gravityScale
    const coast=Math.max(0,(sink-fall)*time*.5)
    let drop
    if(this.stabilized){
      const decel=trimForce(g,this.alt)-g+(this.stopRate||trimRate(len(this.drift),this.alt))
      drop=Math.max(0,fall)*len(this.drift)/(2*decel)
    }else{
      // In manual flight or a giant's gravity well the fall continues
      // after the main drive stops. Allow time for the lift jets to ramp.
      const burn=Math.max(time,1.5)
      drop=fall*burn+.5*g*burn*burn
    }
    const distance=Math.max(0,coast+drop)
    const lead=this.thrustTime||this.strafeTime?9:3
    if(this.alt>distance+sink*lead)return null
    const motion=add(drive,this.drift)
    if(!Number.isFinite(surfaceDistance(this.surfaceOrigin,norm(motion),this.body))&&drop<this.alt)return null
    return {distance,urgent:this.alt<distance*1.12+sink*.25}
  }
  resetDrive(){
    this.burning=false
    this.forwardSpeed=this.sideSpeed=this.horizontalSpeed=this.brakeRate=0
    this.thrustTime=this.strafeTime=0
    this.reverseCoast=this.sideCoast=this.reverseRate=this.swapRate=0
    this.driveForward=this.driveRight=this.driveUp=this.guideVelocity=null
    this.guideView=null
    this.drift=[0,0,0]
    this.liftTime=this.stopRate=this.launchTime=0
    this.rising=false
  }
  get surfaceOrigin(){
    return this.terrain?add(this.body.pos,scale(this.normal,this.body.r+this.alt)):this.pos
  }
  get aimed(){return !!this.aimSite}
  get aimSite(){
    if(this.terrain&&this.alt<5){
      const eye=add(this.pos,scale(this.normal,.003))
      return this.terrain.trace(eye,scale(this.forward,20),this.alt+.003,true)
    }
    const origin=this.surfaceOrigin
    const d=surfaceDistance(origin,this.forward,this.body)
    return Number.isFinite(d)?norm(add(sub(origin,this.body.pos),scale(this.forward,d))):null
  }
  get siteLight(){
    const n=this.aimSite||this.normal
    const light=norm(sub(sun,add(this.body.pos,scale(n,radiusAt(this.body,n)))))
    const cosine=dot(light,n)
    return t(cosine>.08?'day':cosine<-.08?'night':'terminator')
  }
  get action(){
    if(this.locked)return t('disabled')
    if(this.guided)return t('cancel')
    if(this.phase==='landed')return t(this.target===this.body?'returnOrbit':'launchCruise')
    if(!this.close)return t('route')
    return this.target.fatal?t('dive',{body:this.target.destination}):t(this.aimed?'landAt':'landBelow')
  }
  setPhase(name,velocity){
    if(name==='fall'&&this.body.id===0)this.enterSun(velocity??[0,0,0])
    this.phase=name;this.elapsed=0
    if(this.locked)this.leveling=false
    if(name!=='landed')this.settling=null
    if(name==='fall'||name==='impact')this.entryDamage=this.damage
    this.entrySink=0
    if(name!=='orbit')this.eclipsePass=this.satellitePass=false
    if(!this.guided)this.guideView=this.guideVelocity=null
  }
  cancel(){
    if(!this.guided)return
    // Take over along the flight path, even when looking out the side.
    const velocity=this.guideVelocity
    this.vortexPass=this.polarGlide=this.ringSkim=false
    this.setPhase('free')
    if(velocity&&this.speed>0)this.setCruise(velocity)
  }
  setCruise(velocity){
    this.sideSpeed=0
    this.speed=this.forwardSpeed=len(velocity)
    this.verticalSpeed=dot(velocity,this.normal)
    this.power=clamp(this.speed/this.speedLimit())
    this.driveForward=norm(velocity)
    const right=cross(this.driveForward,this.up)
    this.driveRight=len(right)>.0001?norm(right):perpendicular(this.driveForward)
    this.driveUp=cross(this.driveRight,this.driveForward)
  }
  landBelow(){
    if(!this.local||this.locked||this.phase==='landed')return
    this.cancel()
    this.guide(this.body,{vertical:true})
  }
  guide(target=this.target,{sunset=false,vertical=false,skim=false}={}){
    if(this.locked)return
    if(this.observing)this.setRate(1)
    target=this.world[target.id]
    if(this.guided){this.cancel();return}
    let request
    this.groundMessage=this.obstacle=null
    if(this.terrain&&target===this.body&&!sunset&&this.phase!=='landed'){
      const aim=vertical?null:this.aimSite
      const result=this.terrain.landingSite(aim||this.normal,vertical)
      if(!result.site){
        this.notifyGround(result.reason)
        return
      }
      request={aim,result}
    }
    this.target=target
    this.vortexPass=this.polarGlide=this.ringSkim=this.stormPass=this.ringPass=this.polarPass=this.solarPass=false
    this.sunset=sunset
    this.solarSkim=skim&&target.id===0&&sunset
    this.resetDrive()
    this.speed=this.power=this.verticalSpeed=0
    this.initialAltitude=this.alt
    if(this.phase==='landed'){
      this.depart=target!==this.body
      this.setPhase('launch')
    }else if(this.close){
      this.setPhase('descent')
      if(sunset)this.sunsetFrame()
      else this.chooseSite(vertical,request)
    }else{
      this.points=planRoute(this.pos,target,this.world)
      // A moon may already lie inside its parent's usual insertion radius.
      this.arrival=approachRadius(target)
      if(target.id===5||target.id===6){
        const path=this.points.at(-2)||this.pos
        const from=sub(path,target.pos)
        this.arrival=Math.min(this.arrival,len(from))
        if(nearest(add(target.pos,scale(norm(from),this.arrival)),this.world)!==target)
          this.arrival=1.14*target.r
      }
      this.setPhase('route')
    }
  }
  chooseSite(vertical,request){
    this.entry=this.normal
    const b=this.body
    this.strictLanding=vertical
    const site=request?request.aim:vertical?null:this.aimSite
    this.verticalLanding=!site
    this.site=site||this.entry
    this.tangent=heading(this.entry,this.forward,this.right)
    if(this.deepAtmosphere){
      const across=cross(this.tangent,this.entry)
      this.entryRoll=Math.atan2(dot(this.up,across),dot(this.right,across))
    }
    this.siteAngle=Math.atan2(dot(this.tangent,this.site),dot(this.entry,this.site))
    this.requestedSite=this.site
    this.landingTrack=this.landingArc=this.holdReason=null
    this.diversion=0
    if(this.terrain)this.planLanding(request?.result)
    this.initialPitch=Math.acos(clamp(-dot(this.entry,this.forward),-1,1))
    this.duration=clamp(2.4+Math.log1p(this.alt)*1.62,2.4,b.fatal?14:17)
    if(this.deepAtmosphere)this.duration+=b.id>=7?5.5*smooth(this.alt/2900):4.6*smooth(this.alt/4500)
  }
  planLanding(result=this.terrain.landingSite(this.requestedSite,this.strictLanding)){
    // Orbital approaches receive the local maps during the descent.
    // If L is unsafe, hold above the requested spot without relocating.
    this.holdReason=result.reason
    this.diversion=result.distance||0
    this.site=result.site||this.requestedSite
    const axis=sub(this.site,scale(this.entry,dot(this.entry,this.site)))
    this.siteAngle=Math.atan2(len(axis),dot(this.entry,this.site))
    // A short sideways diversion must not turn the cockpit around.
    this.landingTrack=this.siteAngle>1e-10?norm(axis):null
    this.landingArc=this.initialAltitude<5&&this.landingTrack?
      this.terrain.approach(this.entry,this.landingTrack,this.siteAngle):null
  }
  descendToSite(b,h,p,dt){
    // Keep the chosen direction fixed relative to the surface. Finish lateral
    // travel before touchdown so the last metres are a vertical flare.
    // Keep crossing the cloud banks even at low altitude. Their motion
    // past the windows supplies scale as the horizon disappears.
    const remaining=this.deepAtmosphere?h/Math.max(.001,this.initialAltitude)*(1-.2*smooth((p-.23)/.45))*smooth(h/48):
      heightFraction(b,clamp(p/.9))
    const glide=this.ringSkim?smooth((p-.52)/.35):0
    const secondsLeft=this.duration*(1-p)
    const angle=this.siteAngle*(1-remaining*(1-glide))-glide*skimSpeed*secondsLeft/b.r
    if(this.ringSkim)h-=(12-skimSink)*secondsLeft*Math.exp(-secondsLeft*.92)
    const n=turn(this.entry,this.landingTrack||this.tangent,angle)
    const along=this.diversion?heading(n,this.tangent,this.right):turn(this.tangent,this.entry,-angle)
    let rho=this.radialHeight(n,h)
    if(this.landingArc)rho=Math.max(rho,h+this.landingArc(1-remaining))
    const radial=scale(n,radiusAt(b,n)+rho)
    this.pos=add(b.pos,radial)
    // A short G/L descent only guides the position. Preserve the pilot's
    // pitch and bank all the way to the landing gear taking the load.
    if(!b.fatal&&this.initialAltitude<=lowFlightCeiling)return
    const towardSite=sub(scale(this.site,radiusAt(b,this.site)+this.radialHeight(this.site,0)),radial)
    const pitchToSite=this.verticalLanding?Math.min(1.47,this.initialPitch):
      Math.atan2(Math.max(0,dot(towardSite,along)),-dot(towardSite,n))
    const flare=b.fatal?0:smooth((p-.54)/.39)
    const pitch=this.initialPitch+(pitchToSite-this.initialPitch)*smooth(p/.32)
    let viewPitch=pitch+(1.47-pitch)*flare
    if(this.deepAtmosphere){
      // Skim the crests long enough to see their height against the limb.
      const flareTime=(b.id===5&&!this.verticalLanding) ? .34 : .3
      const skim=(b.id===8?.79:b.id===7?.736:.675)*smooth(this.initialAltitude/800)*(1-smooth((p-1+flareTime)/flareTime))
      viewPitch=pitch+(.57+skim-pitch)*smooth((p-.23)/.43)
      if(b.id===5&&!this.verticalLanding){
        // Hold the opposite bank above the nose, then follow the opening.
        viewPitch+=.15*smooth((p-.36)/.27)*(1-smooth((p-.61)/.39))
      }
    }
    let up=turn(along,n,viewPitch)
    if(this.deepAtmosphere)up=turn(up,cross(along,n),this.entryRoll*(1-smooth(p/.23)))
    if(b.id===8)up=turn(up,cross(along,n),-.26*smooth((p-.29)/.4)*(1-smooth((p-.72)/.28)))
    let forward=turn(scale(n,-1),along,viewPitch)
    if(this.ringSkim){
      const sky=norm(add(n,scale(saturnNorth,(polarScale**2-1)*dot(n,saturnNorth))))
      const east=norm(cross(saturnNorth,sky))
      const bearing=turn(cross(sky,east),east,-.26)
      const level=smooth((p-.25)/.51)
      forward=norm(mix(forward,turn(bearing,sky,-.22+.21*glide),level))
      up=norm(mix(up,sky,level))
    }
    if(this.vortexPass){
      // Look across the northern rim as the jet overtakes the ship.
      // Leave the flight path and the free-look axes independent.
      const skim=smooth((p-.38)/.39)
      const bearing=turn(along,cross(along,n),-.44*skim)
      const dip=(Math.PI/2-viewPitch)*(1-skim)+(.35-.266*smooth((p-.69)/.31))*skim
        +.22*smooth(p/.38)*(1-skim)
      const bank=this.entryRoll*(1-smooth(p/.23))-.1*skim
      forward=turn(bearing,n,-dip)
      up=turn(turn(n,bearing,dip),cross(bearing,n),bank)
    }
    if(this.polarGlide){
      // Turn back toward the low-contrast summer collar. The cap stays
      // fixed under the ship even if the pilot is watching the rings.
      const east=norm(cross(uranusPole,n))
      const bearing=turn(cross(n,east),east,-2.49*smooth(p/.93))
      const elevation=this.initialPitch-Math.PI/2+.47*smooth(p/.55)+.64*smooth((p-.48)/.46)
      const bank=this.entryRoll+.18*smooth(p/.67)
      forward=turn(bearing,n,elevation)
      up=turn(turn(n,bearing,-elevation),cross(bearing,n),bank)
    }
    this.aim(forward,dt,up)
  }
  sunsetFrame(){
    this.sunsetSite=this.holdReason=null
    this.diversion=0
    this.entry=this.normal
    const light=norm(sub(sun,this.body.pos))
    const cosine=clamp(dot(light,this.entry),-1,1)
    const horizontal=sub(light,scale(this.entry,cosine))
    this.tangent=len(horizontal)>.001?norm(horizontal):levelHeading(this.normal,this.right)
    this.startAngle=Math.acos(cosine)
    this.bank=this.rollFrom(this.tangent)
  }
  rollFrom(tangent){
    const up=cross(this.entry,this.right)
    return Math.atan2(dot(up,cross(tangent,this.entry)),dot(up,tangent))
  }
  // Ordinary transfers only change the view on arrival, never the landing site.
  insertOrbit(){
    const b=this.target
    this.insertionHeight=len(sub(this.pos,b.pos))-b.r
    this.entry=norm(sub(this.pos,b.pos))
    const light=norm(sub(sun,b.pos))
    const cosine=clamp(dot(this.entry,light),-1,1)
    this.arc=!this.sunset||b.id===0?0:Math.acos(cosine)-sunsetAngle(b,orbitRadius(b)-b.r)
    this.lateral=!this.sunset||b.id===0?levelHeading(this.entry,this.right):
      Math.abs(cosine)>.99999?perpendicular(this.entry):norm(sub(light,scale(this.entry,cosine)))
    if(b.id===6&&this.sunset){
      // The parking orbit has a fixed centre distance. Solve its horizon
      // angle using the latitude-dependent clearance above the oblate deck.
      for(let i=0;i<4;i++){
        const end=turn(this.entry,this.lateral,this.arc)
        this.arc=Math.acos(cosine)-sunsetAngle(b,orbitRadius(b)-radiusAt(b,end))
      }
    }
    const spot=worldVector(b,redSpot)
    this.spotAngle=b.id===5&&!this.sunset&&dot(this.entry,spot)>.975?
      Math.acos(clamp(dot(this.entry,spot),-1,1)):0
    if(this.spotAngle)this.lateral=heading(this.entry,spot,this.right)
    this.bank=this.rollFrom(this.lateral)
    this.setPhase('orbit')
  }
  // A clear flight path with room to coast and look around at speed.
  static cruiseTrial(yaw=0,assisted=true){
    const f=new Flight(assisted)
    f.pos=[0,20000000,0]
    f.refresh()
    f.setCruise(scale(f.forward,720000))
    f.rotate(yaw,0)
    return f
  }
  // Free flight in the Earth's umbra, far enough out to see past the limb.
  static earthShadow(assisted=true){
    const f=new Flight(assisted)
    const earth=bodies[3]
    f.pos=add(earth.pos,scale(norm(sub(earth.pos,sun)),earth.r*3.1))
    f.refresh()
    return f
  }
  // Follow the shadow cone on a curved, accelerated flyby. The Earth
  // crosses near the solar centre. At Jupiter the Sun grazes a vast limb.
  static eclipseApproach(body,assisted=true){
    const f=new Flight(assisted)
    f.target=body
    f.eclipsePass=true
    f.setPhase('orbit')
    f.crossShadow(0)
    f.refresh()
    return f
  }
  crossShadow(t){
    const b=this.target,giant=b.id===5
    const p=t>=eclipseDuration-1e-8?1:clamp(t/eclipseDuration)
    let u=-Math.cos(Math.PI*p)
    {
      // Slow the camera track around both contacts of each apparent disc.
      // Match the slope on either side of totality and keep the original arc.
      const x=Math.abs(2*p-1)
      const contact=giant?.60008:.5288,drift=giant?.072:.044
      u=Math.sign(u)*(drift*x+(contact-drift*.36)*(1-(1-clamp(x/.24))**2)
        +(1-contact-drift*.64)*smooth((x-.48)/.52))
    }
    const axis=norm(sub(b.pos,sun)),across=perpendicular(axis)
    const north=cross(axis,across)
    const angle=(giant?.96:.86)*u*(.34+.66*u*u)
    const radius=b.r*(giant?1.84:4.44-2.33*u**4)
    const grazing=giant?Math.asin(b.r/radius)-.089:.012
    const n=turn(turn(axis,across,angle),north,grazing)
    this.pos=add(b.pos,scale(n,radius))
    const star=norm(sub(sun,this.pos))
    const sight=norm(mix(star,scale(n,-1),giant?.36:.5))
    const bank=(giant?.27:-.24)+.19*u
    this.orient(sight,turn(north,across,bank))
    if(p===1)this.setPhase('free')
  }
  static solarApproach(assisted=true){
    const f=new Flight(assisted)
    f.guide(bodies[0],{sunset:true})
    while(f.phase==='route')f.step(1/60)
    f.solarPass=true
    return f
  }
  static solarDive(assisted=true){
    const f=Flight.trial(bodies[0],assisted)
    const inward=scale(f.normal,-1)
    f.orient(inward,f.up)
    f.setCruise(scale(inward,2200))
    return f
  }
  static stormApproach(assisted=true){
    const f=new Flight(assisted)
    const b=f.target=bodies[5]
    const track=turn(jupiterAxes[0],jupiterAxes[1],.33)
    const entry=turn(redSpot,track,-.62)
    f.pos=add(b.pos,scale(entry,approachRadius(b)))
    f.refresh()
    f.insertOrbit()
    f.stormPass=true
    f.lateral=heading(entry,redSpot,f.right)
    f.arc=.62-.132
    f.spotAngle=.62
    f.bank=-1.65
    f.approachOrbit(0)
    return f
  }
  static uranusApproach(assisted=true){
    const f=new Flight(assisted)
    f.target=bodies[7]
    f.polarPass=true
    f.setPhase('orbit')
    f.flyPolarArc(0)
    f.refresh()
    return f
  }
  flyPolarArc(t){
    // At the equator pass halfway between the Beta and Eta rings. Match
    // radial and angular rates on both sides, even at a slow frame rate.
    const b=this.target
    if(t>polarTime-1e-8)t=polarTime
    const u=t-equatorTime,before=u<0,span=before?equatorTime:polarTime-equatorTime
    const edge=smooth(Math.abs(u)/span)
    const ease=u-(before?-span:span)*edge
    const end=before?approachRadius(b):orbitRadius(b)
    // Gain latitude before dropping in altitude so the collar comes into
    // view as an arc across the day side before it fills the viewport.
    const radial=before?edge:edge*edge
    const radius=46400+(end-46400)*radial-(330+(before?0:42*edge))*ease
    const latitude=before?-.423*edge+.006*ease:(capLatitude-.18)*smooth(u/10)+(.006+.016*edge)*ease
    const longitude=passLongitude+.37*(1-smooth(t/polarTime))
    const meridian=turn(uranusAxes[2],uranusEast,longitude)
    const n=turn(meridian,uranusPole,latitude)
    const north=turn(uranusPole,meridian,-latitude)
    const east=cross(uranusPole,meridian)
    this.pos=add(b.pos,scale(n,radius))
    // Keep the rings upright during the crossing. Bank into the luminous
    // collar, matching the tangent and sightline of the selected descent.
    const a=capLatitude-latitude
    const targetPitch=Math.atan2(b.r*Math.sin(a),radius-b.r*Math.cos(a))
    const bank=smooth((t-9.5)/13.5)
    const track=smooth((t-12)/11)
    const pitch=.104*smooth(t/9)*(1-track)+targetPitch*track
    const roll=1.53-1.85*bank
    this.orient(turn(scale(n,-1),north,pitch),turn(turn(north,n,pitch),east,roll))
    if(t>=polarTime){
      this.setPhase('free')
      this.refresh()
      this.guide()
      this.polarGlide=true
    }
  }
  static neptuneApproach(assisted=true){
    const f=new Flight(assisted)
    const b=f.target=bodies[8]
    const track=heading(cloudFront,turn(iceEast,northIce,-.61),iceEast)
    const entry=turn(cloudFront,track,.64)
    f.pos=add(b.pos,scale(entry,approachRadius(b)))
    f.refresh()
    f.insertOrbit()
    f.stormPass=true
    f.lateral=heading(entry,cloudFront,f.right)
    f.arc=.64-.34
    f.spotAngle=.64
    f.bank=1.24
    f.approachOrbit(0)
    return f
  }
  // Matched viewpoints for inspecting ring shadows and panning into the Sun.
  static saturnView(view,assisted=true){
    const f=new Flight(assisted)
    f.target=bodies[6]
    f.pos=add(f.target.pos,scale(saturnSite(view==='winter'?-32:42,90),190000))
    f.refresh()
    const planet=norm(sub(f.target.pos,f.pos)),star=norm(sub(sun,f.pos))
    f.orient(view==='sun'?star:view==='pan'?add(planet,star):planet,saturnAxes[1])
    return f
  }
  static ringApproach(assisted=true){
    const f=new Flight(assisted)
    f.target=bodies[6]
    f.ringPass=true
    f.setPhase('orbit')
    f.crossRings(0)
    f.refresh()
    return f
  }
  crossRings(t){
    const b=this.target
    // Creep through the plane at a few hundred metres per second. Both
    // legs ease into the same linear path through the resolved ice field.
    const u=ringCrossing-t,above=u>=0
    const span=above?ringCrossing:ringExit-ringCrossing
    const far=smooth((Math.abs(u)-3)/(span-3))**4
    const endHeight=above?b.r*1.24:-b.r*.746
    const endRadius=above?approachRadius(b):orbitRadius(b)+saturnEquator-b.r
    const endRadial=Math.sqrt(endRadius**2-endHeight**2)
    const offset=u-(above?span:-span)*far
    const h=endHeight*far+offset*.205
    const radius=98400+(endRadial-98400)*far+offset*.37
    const radial=add(scale(ringRadial,radius),scale(ringAlong,offset*.16))
    const delta=add(radial,scale(saturnNorth,h))
    this.pos=add(b.pos,delta)
    const n=norm(delta),north=norm(cross(n,ringAlong))
    const approach=smooth(t/10),exit=smooth((t-18)/(ringExit-18))
    const sweep=smooth((t-8)/14)
    const path=turn(scale(ringAlong,-1),north,-.16+.9*exit)
    const pitch=.395*approach-.225*sweep+.66*exit
    const up=turn(north,ringAlong,-.38-.31*approach+.24*sweep+.04*exit)
    this.orient(turn(scale(n,-1),path,pitch),up)
    if(t>=ringExit){
      this.setPhase('free')
      this.refresh()
      this.guide()
      this.ringSkim=true
    }
  }
  // Turn from the limb down a shallow approach, then pass the last
  // kilometres to the normal terrain-aware landing controller.
  static satelliteApproach(moon,assisted=true){
    const f=new Flight(assisted)
    f.target=moon
    f.setPhase('orbit')
    f.satellitePass=true
    f.crossMoon(0)
    f.refresh()
    return f
  }
  crossMoon(t){
    const b=this.target
    const [right,forward,up]=b.landscape.map(v=>worldVector(b,v))
    // Brake along the arc as we lose altitude. Keep the vent or shoreline
    // ahead of the ship instead of racing over the last tiles at 6 km.
    const duration=17,p=clamp(t/duration),u=smooth(p),rest=1-u
    const angle=-.87*rest**1.8-84/b.r*u*u*rest
    const n=turn(up,forward,angle),along=turn(forward,up,-angle)
    // Ease onto the destination datum, without following every peak on
    // the way in. Keep the fractional frame past the 6 km handoff.
    const h=6+(1.25*b.r-6)*rest**2.3+46*u*u*rest+moonSink*(duration-t)*p**6
    const datum=this.terrain&&h<32?this.terrain.sample(up)*smooth((32-h)/26):0
    this.pos=add(b.pos,scale(n,b.r+h+datum))
    const horizon=Math.acos(b.r/(b.r+h))
    const dip=smooth((p-.34)/.32)*(1-smooth((p-.8)/.2))
    const finalPitch=Math.max(.12,Math.acos(b.r/(b.r+6)))
    const level=smooth((p-.86)/.14)
    const pitch=-horizon-.29*rest-.176*dip+(horizon-finalPitch)*level
    this.orient(turn(along,n,pitch),turn(turn(n,along,-pitch),right,.26*(1-u)))
    if(p===1){
      this.setPhase('free')
      this.refresh()
      this.guide(b,{vertical:true})
      if(this.phase==='descent')this.entrySink=moonSink
    }
  }
  approachOrbit(t){
    if(this.satellitePass)return this.crossMoon(t)
    if(this.eclipsePass)return this.crossShadow(t)
    if(this.polarPass)return this.flyPolarArc(t)
    if(this.ringPass)return this.crossRings(t)
    const b=this.target
    const duration=this.stormPass?13:7+Math.abs(this.arc)*2.3+(b.fatal?3:0)
    const p=clamp(t/duration)
    const angle=this.arc*smooth(p)
    const n=turn(this.entry,this.lateral,angle)
    const along=turn(this.lateral,this.entry,-angle)
    const h0=this.insertionHeight
    const h=h0*Math.pow((orbitRadius(b)-b.r)/h0,smooth(p))
    this.pos=add(b.pos,scale(n,b.r+h))
    // Let the disk grow past the frame, then follow the last sunlit edge.
    const lift=smooth((p-.22)/.7)
    const inset=this.sunset&&b.id!==0?Math.min(.26,.49-1.8*sunSize(b)):.24
    const a=this.spotAngle-angle
    const trackTarget=this.stormPass&&b.id===8?smooth(p/.675):smooth(p/.78)
    const pitch=this.spotAngle?Math.atan2(b.r*Math.sin(a),h+b.r*(1-Math.cos(a)))*trackTarget:(limb(b,h)-inset)*lift
    const forward=turn(scale(n,-1),along,pitch)
    const up=turn(along,n,pitch)
    const roll=this.stormPass?this.bank+(b.id===8?-.94:1.25)*lift:this.bank*(1-smooth(p/.88))+.27*lift
    this.orient(forward,turn(up,cross(along,n),roll))
    if(p===1){
      this.setPhase('free')
      if(this.stormPass||this.solarPass){
        this.refresh()
        const vortex=this.stormPass&&b.id===8
        this.guide(b,{sunset:this.solarPass,skim:this.solarPass})
        this.vortexPass=vortex
      }
    }
  }
  skimSun(b,p,dt){
    // Approach the active region along its meridian, perpendicular to the
    // arch. Carry tangential speed across the photosphere, even in free look.
    const across=norm(cross(this.entry,[.26844439,.25569959,-.92873857]))
    const angle=skimDistance*p*p*(2-p)/b.r
    const n=turn(this.entry,across,angle)
    const along=turn(across,this.entry,-angle)
    const height=this.initialAltitude*((1-smooth(p))**2+.22*p*p*(1-p*p))
    this.pos=add(b.pos,scale(n,b.r+height))
    const pitch=limb(b,height)-.24+.17*smooth((p-.32)/.25)-.39*smooth((p-.66)/.29)
    const bank=this.bank*(1-smooth(p/.4))-.12*Math.sin(Math.PI*p)
    const up=turn(turn(along,n,pitch),cross(along,n),bank)
    this.aim(turn(scale(n,-1),along,pitch),dt,up)
    // Differentiate the arc and altitude, including the partial last tick.
    const rate=skimDistance*p*(4-3*p)/skimDuration
    const climb=this.initialAltitude*p*(.44*(1-2*p*p)-12*(1-p)*(1-smooth(p)))/skimDuration
    return add(scale(along,rate*(1+height/b.r)),scale(n,climb))
  }
  enterSun(velocity){
    // Use incoming velocity, not the clipped distance travelled in the last tick.
    const sink=Math.max(0,-dot(velocity,this.normal))
    const tangent=add(velocity,scale(this.normal,sink))
    const lateral=len(tangent)
    const duration=5+5/(1+sink/850)+3*lateral/(len(velocity)+250)
    this.solarFall={duration,sink,lateral,along:norm(tangent),entry:this.normal,
      gravity:len(this.gravity)*this.gravityScale}
    this.verticalSpeed=-sink
  }
  plungeSun(b,p){
    // Closed form drag keeps the track independent of tick rate. The
    // incoming radial speed relaxes towards a terminal fall under gravity.
    const {duration,sink,lateral,along,entry,gravity}=this.solarFall
    const t=p*duration
    // Even a boosted interplanetary impact must dissipate its speed
    // inside the star rather than crossing the centre in one frame.
    const drag=Math.min(2.6,.08*b.r/Math.max(1,sink,lateral))
    const coast=-drag*Math.expm1(-t/drag)
    const terminal=gravity*drag
    const depth=sink*coast+terminal*(t-coast)
    this.normal=turn(entry,along,lateral*coast/b.r)
    this.pos=add(b.pos,scale(this.normal,b.r-depth))
    this.verticalSpeed=-(sink+(terminal-sink)*coast/drag)
    this.speed=Math.hypot(this.verticalSpeed,lateral*(1-coast/drag)*(1-depth/b.r))
  }
  descendAtSunset(b,h,p,dt,duration){
    const horizon=limb(b,h)
    // Finish the lateral transit before diving. Chasing the instantaneous
    // horizon all the way down would send the ship skidding along the clouds.
    const crossing=.51
    const eclipse=smooth((p-.065)/(crossing-.065))
    const crossingHeight=this.deepAtmosphere?cloudFraction(crossing,duration,this.initialAltitude):heightFraction(b,crossing)
    const night=Math.PI-limb(b,this.initialAltitude*crossingHeight)+sunSize(b)+.04
    const sweep=clamp(this.initialAltitude/(orbitRadius(b)-b.r))
    const angle=b.id===0?0:clamp(this.startAngle-night,-1.05,.52)*eclipse*sweep
    let n=turn(this.entry,this.tangent,angle)
    const along=turn(this.tangent,this.entry,-angle)
    // The sunset pass has a fixed final track after the eclipse. Check its
    // endpoint once, then blend in any small diversion before the flare.
    if(this.terrain&&p>=crossing){
      if(!this.sunsetSite){
        const result=this.terrain.landingSite(n,false)
        this.sunsetSite=result.site||n
        this.diversion=result.distance||0
        this.holdReason=result.reason
        this.shiftStart=p
      }
      if(this.diversion)n=norm(mix(n,this.sunsetSite,smooth((p-this.shiftStart)/.15)))
    }
    this.pos=add(b.pos,scale(n,radiusAt(b,n)+this.radialHeight(n,h)))
    const dive=smooth((p-.38)/.46)
    const level=b.fatal?0:smooth((p-.77)/.22)
    const inset=b.id===0?.24:Math.min(.26,.49-1.8*sunSize(b))
    const pitch=(horizon-inset)*(1-dive)+.08*dive+1.39*level
    const bank=this.bank*(1-smooth(p/.53))
    const up=turn(turn(along,n,pitch),cross(along,n),bank)
    this.aim(turn(scale(n,-1),along,pitch),dt,up)
  }
  orient(f,u){
    const r=norm(cross(f,u))
    this.forward=norm(f)
    this.right=len(r)>.5?r:perpendicular(f)
    this.up=norm(cross(this.right,this.forward))
  }
  look(yaw,pitch){
    // The detached service module keeps its course when the pilot looks
    // away. Store the capsule attitude separately only for that sequence.
    if(this.phase==='fall'&&this.body.id===6)this.capsule??=this.view
    this.rotate(yaw,pitch)
  }
  viewVertical(){
    return this.settling?this.settling.frame(this,this.settling.time)[1]:this.normal
  }
  levelView(){
    if(!this.locked)this.leveling=true
  }
  advanceView(dt,yaw=0,pitch=0,roll=0){
    if(yaw||pitch||roll)this.rotate(yaw,pitch,roll)
    if(!this.leveling)return
    const sky=this.viewVertical()
    const x=dot(this.right,sky),y=dot(this.up,sky)
    // Straight up or down has no unique horizon. Preserve the bearing.
    if(x*x+y*y<1e-8){this.leveling=false;return}
    const correction=Math.atan2(x,y)
    if(this.guided)this.guideView??=this.view
    const remaining=correction*Math.exp(-7*dt)
    this.leveling=Math.abs(remaining)>.001
    const angle=this.leveling?correction-remaining:correction
    this.up=turn(this.up,this.right,angle)
    this.right=cross(this.forward,this.up)
  }
  rotate(yaw,pitch,roll=0){
    // Keep the autopilot's own attitude when the pilot starts looking around.
    if(this.guided)this.guideView??=this.view
    if(roll)this.leveling=false
    // Scripted climbs can point straight up. Keep their free-look axes.
    if(this.phase==='hover'||this.phase==='landed'||this.phase==='free'&&this.nearGround){
      // Carry the pilot's look with the landing spring while it settles.
      // Yaw about the horizon, never about the pitched camera's up axis.
      const sky=this.viewVertical()
      const level=heading(sky,this.forward,this.right)
      const right=cross(level,sky)
      const bearing=turn(level,right,yaw)
      const bank=Math.atan2(dot(this.up,right),dot(this.right,right))+roll
      const elevation=Math.asin(clamp(dot(this.forward,sky),-1,1))
      const angle=pitch?clamp(elevation+pitch,-1.54,1.54):elevation
      const up=turn(turn(sky,bearing,-angle),cross(bearing,sky),bank)
      this.orient(turn(bearing,sky,angle),up)
      return
    }
    const f=turn(this.forward,this.right,yaw)
    this.orient(turn(f,this.up,pitch),this.up)
    if(roll)this.orient(this.forward,turn(this.up,this.right,roll))
  }
  aim(dir,dt,up=this.up){
    const a=Math.acos(clamp(dot(this.forward,dir),-1,1))
    const axis=a>3.1415?this.right:norm(sub(dir,scale(this.forward,Math.cos(a))))
    const f=a<.00001?dir:turn(this.forward,axis,a*(1-Math.exp(-5*dt)))
    this.orient(f,mix(this.up,up,1-Math.exp(-4*dt)))
  }
  takeOff(){
    if(this.phase!=='landed')return
    if(this.observing)this.setRate(1)
    this.setPhase('hover')
    this.rising=this.assisted
    // A short launch burn builds speed from rest, even on a quick tap.
    if(!this.assisted)this.launchTime=1
  }
  // Optional coordinate link. Start with the complete disc in view
  // and the chosen site under the reticle for the normal guided descent.
  static mapOrbit(body,assisted,site){
    const f=new Flight(assisted)
    f.target=body
    f.pos=add(f.target.pos,scale(site,approachRadius(f.target)))
    f.refresh()
    const geo=body.axes||(body.id===8?neptuneGeo:body.id===7?uranusAxes:body.id===6?saturnAxes:null)
    const up=geo?(Math.abs(dot(site,geo[1]))>.99?geo[2]:geo[1]):
      body.id===4?marsAxes[1]:earthNearHorizon(site)?subEarth:moonAxes[1]
    f.orient(scale(site,-1),up)
    return f
  }
  static lunarOrbit(assisted,site){
    return Flight.mapOrbit(bodies[9],assisted,site)
  }
  // A repeatable, unpowered dive. All subsequent motion uses normal controls.
  static diveTrial(body,assisted=true){
    const f=new Flight(assisted)
    const n=body.id===0?norm([1,-.2,.6]):norm(sub(sun,body.pos))
    const height=body.id===0?14000:body.fatal?1200:Math.min(140,body.r*.08)
    f.target=body
    f.pos=add(body.pos,scale(n,radiusAt(body,n)+height))
    f.refresh()
    const pitch=.58
    f.orient(turn(perpendicular(n),n,-pitch),n)
    f.setCruise(scale(f.forward,height/(7*Math.sin(pitch))))
    return f
  }
  // Start with a banked cockpit and a vertical approach. Braking, the
  // terrain under the gear and hull damage use the ordinary flight model.
  static tiltTrial(body,assisted=true,site=null){
    const f=Flight.trial(body,assisted,site,body)
    if(body.fatal)return f
    f.pos=add(body.pos,scale(f.normal,body.r+.084))
    f.refresh()
    f.setPhase('free')
    f.rotate(0,0,.5)
    f.setCruise(scale(f.normal,-.042))
    return f
  }
  static sunwardTrial(assisted){
    const earth=bodies[3],n=norm(sub(sun,earth.pos))
    const f=Flight.trial(earth,assisted,n)
    f.orient(n,perpendicular(n))
    return f
  }
  static trial(body,assisted,site=null,siteBody=bodies[3]){
    const f=new Flight(assisted)
    if(body.fatal){
      // Hand control over at the same altitude and heading as a map flight.
      f.guide(body)
      while(f.guided)f.step(1/60)
      return f
    }
    f.target=body
    const light=norm(sub(sun,body.pos))
    const atSite=site&&body===siteBody
    const n=atSite?site:body.landscape?.[2]||norm(add(light,[0,0,1]))
    f.pos=add(body.pos,scale(n,body.r+.18))
    f.refresh()
    // Frame Earth on a low horizon for explicit near-side lunar starts.
    const earthrise=atSite&&body.id===9&&earthNearHorizon(n)
    const bearing=body.primary?heading(n,atSite?body.axes[2]:body.landscape[1],f.right):
      heading(n,earthrise?subEarth:light,f.right)
    f.orient(turn(bearing,n,body.primary?.035:earthrise?-.065:-.22),n)
    f.setPhase('hover')
    return f
  }
  setAssist(enabled){
    this.assisted=enabled
    this.rising=false
    this.liftTime=this.stopRate=this.launchTime=0
  }
  // Drift stays in world coordinates even when the pilot turns the ship.
  // The cruise control regulates the engine contribution independently.
  updateDrift(dt,lift,brake,low){
    // Follow the live cockpit even when coasting on an earlier heading.
    // Takeoff, low flight and the brake-assisted escape keep local vertical.
    const viewLift=lift>0&&!low&&!brake
    const axis=viewLift?this.up:(low||this.local?this.normal:this.driveUp||this.up)
    const gravity=scale(this.gravity,this.gravityScale)
    const g=len(gravity)
    if(lift<0)this.launchTime=0
    let burn=this.engineAuthority
    if(this.launchTime>1e-9){
      if(!lift)burn=Math.min(1,this.launchTime/dt)
      lift=1
      this.launchTime=Math.max(0,this.launchTime-dt)
    }
    // Short taps deliver a small correction. Only sustained burns engage
    // the high thrust needed to cross the compressed distances in space.
    this.liftTime=lift&&Math.sign(this.liftTime)===lift?this.liftTime+lift*dt:lift*dt
    const sustained=smooth((Math.abs(this.liftTime)-.65)/1.5)
    const thrust=Math.max(.021,1.85*g)+sustained*Math.min(8000,this.alt*.85)
    const climbLimit=Math.min(8000,.045+this.alt*.72)
    if(!this.stabilized){
      // Outside the stabilizers' range Space can trim the drive, but only
      // a powered climb can counter the accumulated inward velocity.
      this.stopRate=0
      this.drift=add(this.drift,scale(gravity,dt))
      if(lift){
        let impulse=lift*thrust*burn*dt
        // Limit the assisted escape burn, never the incoming fall speed.
        if(this.assisted&&lift>0)impulse=Math.min(impulse,Math.max(0,climbLimit-dot(this.drift,axis)))
        this.drift=add(this.drift,scale(axis,impulse))
      }
      if(this.deepAtmosphere&&this.alt<900){
        // Drag on the inward fall scales with density and speed squared.
        // Integrate the drag term analytically so a very fast approach can
        // never reverse direction. Steering and powered escape stay intact.
        const inward=Math.max(0,-dot(this.drift,this.normal))
        const [coefficient,scaleHeight]=cloudDrag[this.body.id]
        const drag=coefficient*Math.exp(-this.alt/scaleHeight)
        const after=inward/(1+dt*drag*inward)
        this.drift=add(this.drift,scale(this.normal,inward-after))
      }
      return
    }
    if(brake&&!lift){
      // Low flight has dedicated hover jets. In space gravity keeps
      // acting and the stabilizers have a finite acceleration budget.
      if(!low)this.drift=add(this.drift,scale(gravity,dt))
      const speed=len(this.drift)
      this.stopRate ||= low?Math.max(.017,1.8*g,speed/.68):trimRate(speed,this.alt)
      const stop=(this.stopRate+(low?0:trimForce(g,this.alt)))*dt
      this.drift=speed<=stop?[0,0,0]:scale(this.drift,1-stop/speed)
      return
    }
    this.stopRate=0
    if(this.rising||lift){
      // Limit the change of velocity, including when reversing the jets.
      // A tap on takeoff uses the stopping distance to flare at 25 metres.
      const rate=low?.016+this.alt*.69:climbLimit
      const target=this.rising&&!lift?Math.sqrt(2*thrust*Math.max(0,hoverHeight-this.alt)):lift*rate
      if(!low)this.drift=add(this.drift,scale(gravity,dt))
      const change=sub(scale(axis,target),this.drift)
      this.drift=add(this.drift,scale(change,Math.min(1,thrust*dt/Math.max(len(change),1e-12))))
      return
    }
    const near=1-smooth(this.alt/2)
    const acceleration=scale(gravity,1-.4*near)
    // Let inward momentum build in orbit. Resume descent assistance on
    // approach to landable terrain, or when damping an upward burn.
    const descent=dot(this.drift,gravity)>=0?smooth((this.alt-lowFlightCeiling)/(descentAssistCeiling-lowFlightCeiling)):0
    const damping=(1-descent)*(.18+.45*near+2*smooth((len(this.drift)-.025)/.12))
    const falling=add(this.drift,scale(acceleration,dt))
    const damp=1-Math.exp(-dt*damping)
    // Cushion a gentle approach. Automatic trim has less authority than
    // the pilot's retro burn and cannot rescue an unchecked plunge.
    const trim=Math.max(.032,g*.76)*dt/Math.max(len(falling),1e-9)
    this.drift=scale(falling,1-(low||dot(falling,gravity)<0?damp:Math.min(damp,trim)))
    if(low){
      const maxSink=Math.max(0,this.alt-.005)*.9
      this.drift=scale(axis,Math.max(-maxSink,dot(this.drift,axis)))
    }
  }
  updateThrottle(dt,input,low,limit){
    const forward=input.thrust||0,side=input.strafe||0
    const responseTime=low?1.75:.85
    const speed=Math.hypot(this.forwardSpeed,this.sideSpeed)
    const duration=dt/Math.max(1,Math.hypot(forward,side))
    const boost=input.boost&&!low
    const ramp=!input.brake&&!boost
    const reverse=forward*this.forwardSpeed<0
    const swapSide=side*this.sideSpeed<0
    this.thrustTime=ramp&&forward&&!reverse?this.thrustTime+dt:0
    this.strafeTime=ramp&&side&&!swapSide?this.strafeTime+dt:0
    if(!reverse||input.brake)this.reverseRate=0
    if(!swapSide||input.brake)this.swapRate=0
    if(forward||input.brake)this.reverseCoast=0
    if(side||input.brake)this.sideCoast=0
    if(input.brake){
      if(low){
        this.brakeRate ||= Math.abs(this.forwardSpeed)/1.08
        this.forwardSpeed=approach(this.forwardSpeed,0,this.brakeRate*dt)
        this.sideSpeed=approach(this.sideSpeed,0,limit*dt*3.5)
      }else if(speed){
        this.brakeRate ||= brakeForce(speed)
        // One retro burn, opposite the entire cruise vector. Neither
        // turning the camera nor releasing boost changes its direction.
        const retain=Math.max(0,1-this.brakeRate*this.engineAuthority*dt/speed)
        this.forwardSpeed=retain?this.forwardSpeed*retain:0
        this.sideSpeed=retain?this.sideSpeed*retain:0
      }
      return
    }
    this.brakeRate=0
    // Stop before reversing. A fresh direction always starts at low thrust.
    const counter=()=>low?1.5*limit/responseTime:Math.max(.12,brakeForce(speed)*1.45)
    const turnStep=duration*(low?1:this.engineAuthority)
    const step=held=>duration*this.engineAuthority*(boost?limit/responseTime:driveRate(held,dt,limit,low,this.alt))
    if(reverse)this.forwardSpeed=approach(this.forwardSpeed,0,(this.reverseRate ||= counter())*turnStep)
    else if(forward){
      if(low||Math.abs(this.forwardSpeed)<limit)this.forwardSpeed=approach(this.forwardSpeed,forward*limit,step(this.thrustTime))
    }
    else if(this.forwardSpeed<0){
      // Only forward cruise holds its setting. Scale coasting to release
      // speed so even a gentle tap has inertia far below the local limit.
      this.reverseCoast ||= low?coastRate(-this.forwardSpeed,limit,responseTime):brakeForce(-this.forwardSpeed)*.72
      this.forwardSpeed=approach(this.forwardSpeed,0,this.reverseCoast*dt)
    }
    if(swapSide)this.sideSpeed=approach(this.sideSpeed,0,(this.swapRate ||= counter())*turnStep)
    else if(side){
      if(low||Math.abs(this.sideSpeed)<limit)this.sideSpeed=approach(this.sideSpeed,side*limit,step(this.strafeTime))
    }
    else if(this.sideSpeed){
      this.sideCoast ||= low?coastRate(Math.abs(this.sideSpeed),limit,responseTime):brakeForce(Math.abs(this.sideSpeed))*.72
      this.sideSpeed=approach(this.sideSpeed,0,this.sideCoast*dt)
    }
    if(!low){
      // Limit new thrust, never clip existing momentum. Even the flight
      // computer needs time to bleed off excess speed near a planet.
      const next=Math.hypot(this.forwardSpeed,this.sideSpeed)
      const decay=this.engineAuthority*(this.assisted?.18:.08)
      const target=speed>limit?limit+(speed-limit)*Math.exp(-dt*decay):limit
      if(next>target){
        this.forwardSpeed*=target/next
        this.sideSpeed*=target/next
      }
    }
  }
  cruiseVelocity(){
    return add(scale(this.driveForward,this.forwardSpeed),scale(this.driveRight,this.sideSpeed))
  }
  steerCruise(dt,view){
    // Rotate the drive frame without shrinking the velocity vector on
    // tight turns. At high speed the hull can turn well ahead of its path.
    const speed=Math.hypot(this.forwardSpeed,this.sideSpeed)
    const heavy=smooth((speed/this.speedLimit()-.08)/.92)
    const response=1-Math.exp(-dt/(.23+.55*heavy))
    const f=this.driveForward,r=this.driveRight
    const cosine=clamp(dot(f,view.forward),-1,1)
    if(cosine>1-1e-12&&dot(r,view.right)>1-1e-12)return
    const arc=Math.acos(cosine)
    const angle=Math.min(arc*response,dt*(6-4.7*heavy))
    const offset=sub(view.forward,scale(f,cosine))
    const tangent=len(offset)>1e-8?norm(offset):r
    const next=turn(f,tangent,angle)
    // Carry the right axis through the same arc, then ease into the roll.
    const carry=a=>add(r,scale(sub(turn(tangent,f,-a),tangent),dot(r,tangent)))
    const right=carry(angle),aligned=carry(arc)
    const roll=Math.atan2(dot(cross(aligned,view.forward),view.right),dot(aligned,view.right))
    this.driveForward=norm(next)
    const up=norm(cross(right,next))
    this.driveRight=turn(cross(this.driveForward,up),up,roll*response)
  }
  driveVelocity(dt,input,low,lift){
    if(!this.forwardSpeed&&!this.sideSpeed){
      this.driveForward=this.driveRight=null
      this.driveUp=lift?(this.driveUp||this.up):null
      return [0,0,0]
    }
    const steering=!input.brake&&(input.thrust||input.strafe)
    const view=input.tapView||this
    if(steering||!this.driveForward)this.driveUp=view.up
    if(low){
      // Ground flight follows the tangent even while looking elsewhere.
      const follow=steering||!this.driveForward
      const forward=follow?heading(this.normal,view.forward,view.right):
        heading(this.normal,this.driveForward,this.driveRight)
      const right=cross(forward,this.normal)
      const response=1-Math.exp(-dt/.38)
      this.driveForward=this.driveForward?mix(this.driveForward,forward,response):forward
      this.driveRight=this.driveRight?mix(this.driveRight,right,response):right
    }else if(!this.driveForward){
      this.driveForward=view.forward
      this.driveRight=view.right
    }else if(steering)this.steerCruise(dt,view)
    return this.cruiseVelocity()
  }
  scanAhead(dt,velocity,assist){
    if(!this.terrain||this.alt>.65||len(velocity)<.002)return
    const radial=sub(this.pos,this.body.pos),rho=len(radial)-this.body.r
    const up=this.phase==='hover'?0:dot(velocity,this.normal),drift=dot(this.drift,this.normal)
    const horizontal=sub(velocity,scale(this.normal,up))
    // A vertical touchdown has no obstacle ahead of the ship.
    if(len(horizontal)<.002)return
    // Predict along the actual ground track, even while looking sideways.
    // Leave a finite climb budget: steep cliffs must still be flown around.
    let climb=0
    for(const t of [.12,.27,.5,.85,1.3,1.9,2.6]){
      const n=norm(add(radial,scale(horizontal,t)))
      const gap=rho+up*t-this.terrain.sample(n)
      climb=Math.max(climb,(.007-gap)/t)
      if(gap+drift*t<.003&&this.obstacle==null)this.obstacle=len(velocity)*t
    }
    if(assist&&climb>0&&drift<.032){
      const lift=clamp(Math.min(climb,.032)-drift,0,.036*dt)
      this.drift=add(this.drift,scale(this.normal,lift))
    }
  }
  advance(next){
    if(this.terrain){
      const delta=sub(next,this.pos)
      if(this.alt<40+len(delta)){
        const n=this.terrain.trace(this.pos,delta,this.alt)
        if(n){
          this.pos=this.terrain.point(n,0)
          this.groundHit=true
          return
        }
      }
    }
    this.pos=next
  }
  fly(dt,input,lift){
    const low=this.phase==='hover'
    // The throttle timers reset during boost and reversal, but those burns
    // still excite the engine mounts. Coasting preserves velocity alone.
    this.burning=!!(input.thrust||input.strafe||lift||input.brake&&this.speed>.001)
    const limit=this.speedLimit(input.boost)
    const previousDrive=!low&&this.driveForward?this.cruiseVelocity():null
    this.updateThrottle(dt,input,low,limit)
    const move=this.driveVelocity(dt,input,low,lift)
    const velocity=low?scale(move,1/Math.max(1,len(move)/limit)):move
    if(lift<0||input.brake||lift>0&&this.alt>=hoverHeight*.5)this.rising=false
    const previousDrift=this.drift
    this.updateDrift(dt,lift,input.brake,low)
    this.scanAhead(dt,velocity,low&&this.stabilized&&!lift&&!this.rising)
    if(low){
      this.verticalSpeed=dot(this.drift,this.normal)
      const climb=(dot(previousDrift,this.normal)+this.verticalSpeed)*.5
      // Maintain radial altitude, not clearance. Cross a valley without
      // diving into it and let the rising wall intercept the flight path.
      const radial=sub(this.pos,this.body.pos)
      const next=norm(add(radial,scale(velocity,dt)))
      let h=this.terrain?len(radial)-this.body.r+dt*climb:Math.max(0,this.alt+dt*climb)
      const clearance=this.terrain?this.terrain.clearance(next,h):h
      if(this.rising&&clearance>=hoverHeight-1e-7){
        this.rising=false
        if(!lift){
          if(!this.terrain||clearance<hoverHeight+.001)h=this.radialHeight(next,hoverHeight)
          this.verticalSpeed=0
        }
      }
      this.advance(add(this.body.pos,scale(next,this.body.r+h)))
      this.drift=scale(next,this.verticalSpeed)
      this.horizontalSpeed=len(velocity)
      this.speed=Math.hypot(this.horizontalSpeed,this.verticalSpeed)
      if(clearance>=lowFlightCeiling&&!this.groundHit){
        this.thrustTime=this.strafeTime=this.brakeRate=this.stopRate=0
        this.setPhase('free')
      }
      return add(velocity,this.drift)
    }
    const motion=add(velocity,this.drift)
    this.speed=len(motion)
    this.verticalSpeed=dot(motion,this.normal)
    const cruise=previousDrive?mix(previousDrive,velocity,.5):velocity
    const path=add(cruise,mix(previousDrift,this.drift,.5))
    let travel=dt*len(path)
    if(!travel)return motion
    const dir=norm(path)
    for(const body of this.world){
      if(!this.terrain||body!==this.body)travel=Math.min(travel,surfaceDistance(this.pos,dir,body))
    }
    this.advance(add(this.pos,scale(dir,travel)))
    return motion
  }
  step(dt,input={}){
    if(this.clock&&!this.locked){
      if(this.observing&&(input.thrust||input.strafe||input.lift||input.brake))this.setRate(1)
      this.clock.advance(this,dt*this.clock.rate,this.observing)
      if(this.observing){
        this.time+=dt
        this.advanceView(dt,input.yaw,input.pitch,input.roll)
        this.refresh()
        if(this.phase==='landed')this.alt=0
        return
      }
      if(this.phase==='landed'){this.refresh();this.alt=0}
    }
    const t=this.elapsed+=dt
    this.time+=dt
    const b=this.body, prev=this.pos
    this.groundHit=false
    this.obstacle=null
    if(this.phase==='dead')return
    if(this.locked){
      if(this.phase==='fall'&&(input.yaw||input.pitch))this.look(input.yaw||0,input.pitch||0)
      const p=this.phase==='impact'?clamp(t/2.3):this.fallProgress
      this.damage=this.entryDamage+(1-this.entryDamage)*smooth(p)
      this.heat=b.id===0?p*4+1:p
      if(this.deepAtmosphere){
        // The reference sphere is the cloud deck. Continue below it in km,
        // independent of frame rate, while the unpowered hull rolls in shear.
        const seconds=p*plungeDuration(b)
        this.depth=plungeDepth(seconds)
        this.speed=12+seconds
        this.verticalSpeed=-this.speed
        this.power=0
        if(b.id===8){
          // From here the engines are gone. Integrate the crosswind from
          // the point of entry so the same gust arrives at every frame rate.
          const drift=.53*seconds+.12*(1-Math.cos(2*seconds))
          this.normal=turn(this.fallPoint,this.fallAlong,drift/b.r)
          this.speed=Math.hypot(this.verticalSpeed,.53+.24*Math.sin(2*seconds))
          const hit=smooth((p-.15)/.19)*(1-smooth((p-.66)/.28))
          const gust=this.gust
          this.rotate(dt*(.13*Math.sin(2.4*t)+.11*hit),dt*(.096*Math.cos(1.67*t)-.034),
            dt*(-.042-.12*p+hit*(.22+.37*gust)*Math.sin(t*2.16)))
        }else if(b.id===7){
          const list=smooth((p-.18)/.6)
          this.rotate(dt*.031*Math.sin(t*1.08),-dt*(.022+.051*list),dt*(.021*Math.sin(1.5*t)-.148*list))
        }else if(b.id===6){
          if(this.ringSkim){
            const coast=Math.exp(-seconds/4)
            this.depth=saturnDepth(seconds)
            this.normal=turn(this.fallPoint,this.fallAlong,skimSpeed*4*(1-coast)/b.r)
            this.verticalSpeed=-skimSink-2.74*Math.max(0,seconds-3.6)
            this.speed=Math.hypot(this.verticalSpeed,skimSpeed*coast)
          }
          const spin=smooth((p-.36)/.25)
          const yaw=dt*(.024*Math.sin(2*t)+.086*spin)
          const pitch=dt*(.045*Math.sin(1.7*t)-.104*spin)
          const roll=dt*(.061*Math.sin(t*2.3)+.29*spin)
          if(this.capsule){
            const view=this.view
            Object.assign(this,this.capsule)
            this.rotate(yaw,pitch,roll)
            this.capsule=this.view
            Object.assign(this,view)
          }
          this.rotate(yaw,pitch,roll)
        }else{
          // The far wall rises into view. Keep the lightning field in
          // front of a passive pilot while the powerless hull lists.
          const sway=1-smooth((p-.68)/.23)
          this.rotate(dt*.045*Math.sin(t*1.31)*sway,
            dt*(.21*Math.exp(-t*.38)+.047*Math.sin(t*1.34))*sway,
            dt*(.064+.082*Math.sin(.72*t))*sway)
        }
        this.pos=add(b.pos,scale(this.normal,radiusAt(b,this.normal)-this.depth))
      }else if(this.phase==='fall'){
        this.power=0
        this.plungeSun(b,p)
        this.rotate(dt*.03*p,-dt*.14*p,dt*.22*p)
      }else this.speed*=Math.exp(-dt*.36)
      if(this.phase==='fall'&&!this.recording)this.recording=recordLoss(this)
      if(p>=1)this.setPhase('dead')
      return
    }
    const lift=input.brake&&this.stabilized&&this.phase!=='free'?0:input.lift||0
    if(input.brake||lift||input.thrust||input.strafe)this.cancel()
    this.verticalSpeed=0
    this.advanceView(dt,input.yaw,input.pitch,input.roll)
    if(this.phase==='landed'){
      if(lift>0)this.takeOff()
      else{
        if(this.settling?.advance(this,dt))this.settling=null
        return
      }
    }
    let velocity
    const wasGuided=this.guided
    // Advance the original guided trajectory, then restore the pilot's view.
    const freeView=this.guideView&&this.view
    if(freeView)Object.assign(this,this.guideView)
    if(this.phase==='route'){
      const v=sub(this.points[0],this.pos), dist=len(v)
      const remain=dist-(this.points.length===1?this.arrival:0)
      const dir=norm(v)
      this.aim(dir,dt)
      const cap=Math.min(7e6,Math.max(3000,(this.alt+b.r)*1.8),Math.max(1500,remain*1.45))
      const move=Math.min(remain,cap*dt*smooth((t-.45)/1.5))
      this.pos=add(this.pos,scale(dir,move))
      if(move>=remain-.00001){
        this.points.shift()
        if(!this.points.length)this.insertOrbit()
      }
    }else if(this.phase==='orbit'){
      this.approachOrbit(t)
    }else if(this.phase==='descent'||this.phase==='launch'){
      const land=this.phase==='descent'
      const duration=land?(this.solarSkim?skimDuration:this.sunset?(b.fatal?14:17):this.duration):10
      const p=clamp((t-(land&&!this.sunset?0:.6))/duration)
      // Reach the crests earlier without changing arrival time or terminal
      // speed. Both ends of this time adjustment have zero slope.
      const deck=land&&b.id===5&&!this.verticalLanding&&!this.sunset?
        p+.15*Math.sin(Math.PI*p)**2*smooth(this.initialAltitude/1200):
        this.ringSkim?p+.058*Math.sin(Math.PI*p)**2:p
      const fraction=this.deepAtmosphere?cloudFraction(deck,duration,this.initialAltitude):heightFraction(b,p)
      // Carry the incoming vertical velocity through the first frame,
      // fading its contribution to zero before the final flare.
      const h=land?(this.initialAltitude-this.entrySink*t*(1-p)**2)*fraction:(orbitRadius(b)-b.r)*smooth(p*p)
      if(land){
        const approachHeight=this.holdReason?Math.max(h,hoverHeight):h
        if(this.solarSkim)velocity=this.skimSun(b,p,dt)
        else if(this.sunset)this.descendAtSunset(b,approachHeight,p,dt,duration)
        else this.descendToSite(b,approachHeight,p,dt)
        if(this.holdReason&&h<=hoverHeight){
          this.notifyGround(this.holdReason)
          this.setPhase('hover')
        }
      }else{
        this.pos=add(b.pos,scale(this.normal,b.r+this.radialHeight(this.normal,h)))
        this.aim(this.normal,dt)
      }
      if(!land&&p===1){
        this.setPhase('free')
        if(this.depart)this.guide()
      }
    }else{
      velocity=this.fly(dt,input,lift)
    }
    if(freeView){
      if(this.guided)this.guideView=this.view
      Object.assign(this,freeView)
    }
    if(this.guided){
      this.guideVelocity=velocity??scale(sub(this.pos,prev),1/dt)
      this.speed=len(this.guideVelocity)
      this.power=clamp(Math.log10(1+this.speed)/5)
    }else if(wasGuided)this.speed=this.power=0
    this.refresh()
    if(this.phase==='free'||this.phase==='hover'){
      // Low flight regulates speed relative to the ground. In space the
      // gauge reports actual motion, including overspeed and gravity.
      const limit=this.speedLimit(input.boost)
      if(this.phase==='hover'){
        this.forwardSpeed=clamp(this.forwardSpeed,-limit,limit)
        this.sideSpeed=clamp(this.sideSpeed,-limit,limit)
        this.horizontalSpeed=Math.min(this.horizontalSpeed,limit)
      }
      this.power=clamp(this.speed/limit)
    }
    const body=this.body
    const heatDepth=body.id===0?6000:body.fatal?165:80
    this.heat=body.id===1||body.id===9||body.primary&&body.id!==12?0:clamp((1-this.alt/heatDepth)*Math.sqrt(this.speed/30))
    // The first powered takeoff steps can cover less than a centimetre.
    const touch=this.groundHit||(this.alt<.00001&&!(this.phase==='hover'&&this.verticalSpeed>0))
    if(this.phase!=='launch'&&touch){
      this.target=body
      if(body.id===0)velocity??=this.guideVelocity
      // Save the ship orientation before resetDrive releases the guided view.
      if(body.id===6)this.breakFrame=this.guideView||this.view
      this.resetDrive()
      if(body.id===6){
        if(freeView)this.capsule=this.breakFrame
        if(this.ringSkim){
          this.fallPoint=this.normal
          this.fallAlong=heading(this.normal,this.tangent,this.right)
          // Contact may use only a fraction of the last simulation step.
          this.verticalSpeed=-skimSink
          this.speed=Math.hypot(skimSpeed,skimSink)
        }
      }
      if(body.id===8){
        this.fallPoint=this.normal
        this.fallAlong=levelHeading(this.normal,neptunePole)
      }
      if(body.fatal){
        this.power=0
        this.setPhase('fall',velocity)
      }else this.touchDown(velocity,!!freeView,input.reducedMotion)
    }
  }
  touchDown(velocity,freeLook,reduced){
    if(this.terrain)this.pos=this.terrain.point(this.normal,0)
    this.alt=0
    // A controlled final flare is safe. For manual contact use the
    // pre-collision velocity, not the shortened last step to the surface.
    const hit=velocity?landingLoad(velocity,this.normal,this.terrain):{strength:0,loss:0}
    const remaining=Math.round((1-this.damage)*100)
    const loss=Math.min(remaining,hit.loss)
    if(loss)this.damage=(100-remaining+loss)/100
    this.touchdown={at:this.time,strength:hit.strength,loss}
    if(this.damage>=1){
      this.setPhase('impact')
      return
    }
    const reason=this.terrain?.survey(this.normal).reason
    if(reason){
      this.notifyGround(reason)
      this.setPhase('hover')
      this.pos=this.terrain.point(this.normal,.001)
      this.alt=.001
      this.speed=this.verticalSpeed=.006
      this.drift=scale(this.normal,this.verticalSpeed)
      this.rising=this.assisted
      return
    }
    this.setPhase('landed')
    this.speed=this.verticalSpeed=this.power=this.heat=0
    const bearing=heading(this.normal,this.forward,this.right)
    this.settling=new LandingSpring(this,bearing,freeLook,reduced)
  }
}
