import {language,localizePage,t} from './i18n.js'
import {rememberMode} from './editions.js'
import {failure,powerLoss} from './failure.js'
import {Radio} from './radio.js'
import {logLimit} from './journal.js'
import {Expedition} from './expedition.js'
import {course,planetButton,objective,summary} from './voyage.js'
import {sunlightAt} from './light.js'
import {galacticAxes} from './starfield.js'
import {Flight,bodies,outerMoons,satelliteSite,sub,dot,len,height,norm,withinApproach,earthSite,moonSite,marsSite,jupiterAxes,uranusSite,uranusAxes,neptuneSite,saturnSite,ringPosition} from './flight.js'
import {timeRates,solarReading,day,localVector,worldVector} from './ephemeris.js'
import {watches,observe} from './observations.js'
import {GraphicsError} from './gpu/device.js'
import {createRenderer} from './gpu/render.js'
import {flightDelta} from './quality.js'
import {initAudio,beep,sound,landingSound} from './audio.js'

const $=id=>document.getElementById(id)
const canvas=$('space')
let mode=document.documentElement.dataset.mode
const standalone=document.documentElement.hasAttribute('data-lite')
let switching=false
const touch=matchMedia('(pointer:coarse)')
const reduced=matchMedia('(prefers-reduced-motion: reduce)')
const text=(id,v)=>{if($(id).textContent!==String(v))$(id).textContent=v}
const number=n=>Math.round(n).toLocaleString('en-US')
const range=km=>km<1?number(Math.max(0,km*1000))+' m':number(km)+' km'
const button=id=>document.querySelector('[data-act="'+id+'"]')
const options={fov:.625,quality:'auto',antialias:'auto',volume:55,radioVolume:70,muted:false,sensitivity:1,assisted:true,searchlight:true,mapShortcuts:false}
try{Object.assign(options,JSON.parse(localStorage.sole||localStorage.cosmos||'{}'))}catch{}
function save(){
  try{localStorage.sole=JSON.stringify(options)}catch{}
  updatePanelButtons()
}
function updatePanelButtons(){
  button('sound').firstChild.firstChild.setAttribute('href',options.muted||!options.volume?'#mute':'#audio')
  button('sound').title=t(options.muted||!options.volume?'unmute':'mute')
  button('sound').ariaLabel=button('sound').title
  const lamp=button('lamp')
  lamp.setAttribute('aria-pressed',String(options.searchlight))
  lamp.title=t(options.searchlight?'lampOn':'lampOff')+' (V)'
}
save()
let f=new Flight(options.assisted),panel='',selected=f.target,render,drag,last=0,hud=true
// Optional deep link to play the actual last leg without the transfer.
const params=new URLSearchParams(location.search)
const eclipseWorlds=[bodies[3],bodies[5]]
const eclipse=eclipseWorlds.find(b=>b.en.toLowerCase()===params.get('eclipse'))
const skyView=params.get('view')
const orbit=bodies.find(b=>b.en.toLowerCase()===params.get('orbit'))
const preview=orbit||bodies.find(b=>b.en.toLowerCase()===params.get('approach'))
const surface=bodies.find(b=>!b.fatal&&b.en.toLowerCase()===params.get('surface'))
let trial=bodies.find(b=>b.en.toLowerCase()===params.get('trial'))
const coordinate=key=>params.get(key)?.trim()?Number(params.get(key)):NaN
const siteBody=trial||preview||surface
const project=({3:earthSite,4:marsSite,6:saturnSite,7:uranusSite,8:neptuneSite,9:moonSite})[siteBody?.id]
const site=siteBody?.primary?satelliteSite(siteBody,coordinate('lat'),coordinate('lon')):project?.(coordinate('lat'),coordinate('lon'))
const diveTrial=!!trial&&params.get('start')==='dive'
const directSun=trial?.id===0&&params.get('start')==='direct'
const tiltTrial=!!trial&&!trial.fatal&&params.get('start')==='tilt'
const sunwardTrial=trial?.id===3&&params.get('start')==='sunward'
const waitForThrottle=!!trial&&!trial.fatal&&!diveTrial&&!tiltTrial
const startTrial=()=>directSun?Flight.solarDive(options.assisted):
  diveTrial?Flight.diveTrial(siteBody,options.assisted):
  sunwardTrial?Flight.sunwardTrial(options.assisted):
  tiltTrial?Flight.tiltTrial(siteBody,options.assisted,site):
  Flight.trial(siteBody,options.assisted,site,siteBody)
// The star map, replay button and direct links all use the same route.
const passes=[
  ...outerMoons.map(b=>({id:b.id,key:'survey'+b.en,fly:assisted=>Flight.satelliteApproach(b,assisted),entry:11})),
  {id:0,key:'solar',fly:Flight.solarApproach,entry:18,skip:'skim',at:21},
  {id:5,key:'storm',fly:Flight.stormApproach,entry:20,skip:'abyss',at:23},
  {id:6,key:'rings',fly:Flight.ringApproach,entry:36,skip:'rings',at:9},
  {id:7,key:'polar',fly:Flight.uranusApproach,entry:31,skip:'rings',at:6},
  {id:8,key:'vortex',fly:Flight.neptuneApproach,entry:22,skip:'storm',at:8}
]
const pass=passes.find(p=>p.id===preview?.id)
let autoDive=false,trialReady=waitForThrottle
if(trial){
  f=startTrial()
}else if(eclipse){
  f=Flight.eclipseApproach(eclipse,options.assisted).startClock()
  const start=params.get('start')
  const offset=start==='entry'?10:start==='totality'?19:start==='exit'?24:0
  for(let i=0;i<offset*60;i++)f.step(1/60)
}else if(pass&&!orbit&&params.get('path')!=='sunset'){
  f=pass.fly(options.assisted).startClock()
  // Replay the last leg with its original pose, wind and cloud positions.
  const start=params.get('start')
  const offset=start==='entry'?pass.entry:start===pass.skip?pass.at:0
  for(let i=0;i<offset*60;i++)f.step(1/60)
  if(start==='loss'&&preview.fatal){
    for(let i=0;i<60*70&&f.guided&&f.overload<.025;i++)f.step(1/60)
  }
}else if(orbit&&orbit.id!==3&&site){
  f=Flight.mapOrbit(orbit,options.assisted,site)
}else if(preview&&orbit!==f.body){
  f.guide(preview,{sunset:!orbit})
  for(let i=0;i<1800&&f.phase==='route';i++)f.step(1/60)
  autoDive=!orbit&&f.phase==='orbit'
}else if(surface){
  // Use the ordinary approach and touchdown so the starting site matches G.
  if(site||surface.primary)f=startTrial()
  for(let leg=0;leg<2&&(f.phase==='free'||f.phase==='hover');leg++){
    if(site||surface.primary)f.landBelow()
    else f.guide(surface)
    for(let i=0;i<2400&&f.guided;i++)f.step(1/60)
  }
  // Direct surface links begin with the landing gear already settled.
  if(f.phase==='landed')f.step(8)
}else if(skyView==='cruise'){
  const yaw=Number(params.get('yaw'))
  f=Flight.cruiseTrial(Number.isFinite(yaw)?yaw%360*Math.PI/180:0,options.assisted)
}else if(/^saturn-(north|winter|pan|sun)$/.test(skyView)){
  f=Flight.saturnView(skyView.slice(7),options.assisted)
}else if(skyView==='galaxy'||skyView==='pole'){
  const [,pole,core]=galacticAxes
  f=Flight.earthShadow(options.assisted)
  if(skyView==='galaxy')f.orient(core,[0,1,0])
  else f.orient(pole,core)
}
const watch=params.get('watch')
if(watches.some(([id])=>id===watch)){
  f=observe(watch,options.assisted)
  // Seek before applying a possible hold from the link.
  if(watch==='sunrise'&&params.get('start')==='dawn')f.step(10)
  if(watch==='sunrise'&&params.get('start')==='morning')f.step(16)
  if(watch==='season'&&params.get('start')==='sunlit')f.step(33)
  trial=null
  trialReady=autoDive=false
}
f.startClock()
if(params.get('rate')?.trim()&&timeRates(f).includes(Number(params.get('rate')))){
  f.setRate(Number(params.get('rate')))
  if(f.observing)trialReady=autoDive=false
}
let trip=new Expedition(f,!(trial||preview||surface||eclipse||watch||skyView||f.observing))
let radio=new Radio(f)
const keys=new Set(),taps=new Map()
const opposite={KeyW:'KeyS',KeyS:'KeyW',KeyA:'KeyD',KeyD:'KeyA'}
let aimHintUntil=0,brakeUntil=0,liftUntil=0,liftTap=0,tapView=null
function holdKey(code){
  // A short keyboard or touch tap may start and finish between two frames.
  if(code==='Space'){brakeUntil=f.time+.05;taps.clear()}
  if(opposite[code]){
    tapView=null
    taps.delete(opposite[code])
    if(!keys.has(opposite[code]))taps.set(code,f.time+.05)
  }
  if(f.phase!=='landed'&&(code==='ShiftLeft'||code==='KeyF')){
    liftTap=code==='ShiftLeft'?1:-1
    liftUntil=f.time+.05
  }
  if(code==='ShiftLeft')f.takeOff()
  keys.add(code)
}
function releaseKey(code){
  if(!keys.delete(code)||!opposite[code])return
  // A buffered tap may outlive the physical press. A subsequent mouse move
  // must not change the direction of that last bit of thrust.
  if(!Object.keys(opposite).some(key=>keys.has(key)))tapView=f.view
}
function clearKeys(){
  keys.clear()
  taps.clear()
  tapView=null
  brakeUntil=liftUntil=0
}
let lockPending=false,mouseCaptured=false,mouseNoticeTimer
function mouseNotice(message,duration=4200){
  clearTimeout(mouseNoticeTimer)
  text('mouseNotice',message)
  $('mouseNotice').hidden=!message
  if(message)mouseNoticeTimer=setTimeout(()=>mouseNotice(''),duration)
}
function lockFailed(){
  if(!lockPending)return
  lockPending=false
  mouseNotice(t('lockFailed'))
}
async function captureMouse(){
  if(lockPending||document.pointerLockElement===canvas||panel||!render||lossAt!==null)return
  lockPending=true
  if(!canvas.requestPointerLock)return lockFailed()
  try{await canvas.requestPointerLock()}catch{lockFailed()}
}
function releaseMouse(){
  lockPending=false
  mouseCaptured=false
  if(document.pointerLockElement===canvas)document.exitPointerLock()
}
document.addEventListener('pointerlockerror',lockFailed)
document.addEventListener('pointerlockchange',()=>{
  if(document.pointerLockElement===canvas){
    // An async request may complete after Escape, a menu or a tab switch.
    if(!lockPending||panel||document.hidden||lossAt!==null){releaseMouse();return}
    lockPending=false
    mouseCaptured=true
    mouseNotice('')
  }else if(mouseCaptured){
    mouseCaptured=false
    clearKeys()
    mouseNotice(t('released'))
  }
})
const held=code=>keys.has(code)||taps.get(code)>f.time
const axis=(a,b)=>Number(held(a))-Number(held(b))
let lastStep
function compass(){
  const v=f.alt<180&&!f.body.fatal?localVector(f.body,f.forward):f.forward
  const angle=(360+Math.atan2(v[0],-v[2])*180/Math.PI)%360
  const step=Math.round(angle/3)
  if(step!==lastStep){
    lastStep=step
    let html=''
    for(let i=-16;i<=16;i++){
      const a=(step+i+120)%120*3
      const n=['N','E','S','W'][a/90]||String(a).padStart(3,'0')
      html+='<i class="'+(a%15===0?'major ':'')+(i===0?'current':'')+'" style="left:'+i*17+'px">'+(a%15===0?'<b>'+n+'</b>':'')+'</i>'
    }
    $('tape').innerHTML=html
  }
  $('tape').style.transform='translateX('+((step-angle/3)*17)+'px)'
}
function target(fov){
  const el=$('target'),b=f.target
  el.hidden=f.observing||f.locked||f.phase==='landed'||f.phase==='orbit'||f.phase==='descent'||(f.alt<100&&b===f.body)
  if(el.hidden){$('reticle').style.opacity='';return}
  const v=norm(sub(b.pos,f.pos))
  const w=innerWidth,h=innerHeight,z=dot(v,f.forward)
  let x=dot(v,f.right),y=-dot(v,f.up)
  if(z<0&&Math.abs(x)+Math.abs(y)<.001)x=1
  const k=h/(2*fov*Math.max(.001,z))
  // Leave room for both banks of touch thrusters at the screen edges.
  const side=touch.matches&&Math.abs(k*y)<95?Math.min(w*.46-20,w*.5-77):w*.46-20
  const limit=Math.min(side/Math.abs(x),(h*.32)/Math.abs(y))
  const away=k>limit||z<=0
  el.classList.toggle('away',away)
  el.style.setProperty('--dir',(Math.atan2(y,x)+Math.PI/4)+'rad')
  x*=Math.min(k,limit);y*=Math.min(k,limit)
  el.classList.toggle('flip',away||w<600?x>0:x>side-175)
  el.style.left=w/2+x+'px';el.style.top=h/2+y+'px'
  text('name',b.name);text('english',b.en.toUpperCase());text('distance',range(f.body===b?f.alt:height(f.pos,b)))
  $('reticle').style.opacity=Math.hypot(x,y)<32?.35:1
}
function gravityPanel(){
  const el=$('gravityPanel')
  el.hidden=f.observing||f.guided||f.locked
  if(el.hidden)return
  el.classList.toggle('manual',!f.assisted)
  text('assistMode',t(f.assisted?'assisted':'manual'))
  button('assist').title=t(f.assisted?'switchManual':'switchAssisted')
  button('retry').hidden=!trial
  const g=len(f.gravity)/.00980665
  text('gravity',g<.005?'<0.01 g':g.toFixed(2)+' g')
  const v=f.verticalSpeed,abs=Math.abs(v)
  const rate=abs<1?(abs*1000).toFixed(1)+' m/s':number(abs)+' km/s'
  const stopped=abs<.00005
  text('climb',stopped?'0.0 m/s':(v<0?'↓ ':'↑ ')+rate)
  $('climb').classList.toggle('warning',!stopped&&v<0&&f.alt<-v*3)
  $('climb').hidden=!f.local
  const surveying=f.hasTerrain&&f.alt<2&&f.phase!=='landed'
  $('landingSurvey').hidden=!surveying
  if(surveying){
    const {slope,reason}=f.terrain.survey(f.normal)
    text('slope',t('groundSlope',{degrees:slope.toFixed(1)}))
    text('footing',t(reason||'clearSite'))
    $('footing').classList.toggle('warning',!!reason)
  }
}
const pad=n=>String(n).padStart(2,'0')
const hourMinute=minutes=>pad(Math.floor(minutes/60))+':'+pad(minutes%60)
function timeStamp(){
  const s=Math.floor(f.clock.seconds)
  return t('elapsedDays',{day:1+Math.floor(s/day)})+' · '+hourMinute(Math.floor(s/60)%1440)
}
function localTime(){
  const sun=solarReading(f)
  if(!sun)return ''
  const angle=(sun.altitude>0?'+':'')+sun.altitude.toFixed(1)
  return (sun.minutes===null?'':t('solarTime',{time:hourMinute(sun.minutes)})+' · ')+t('sunAltitude',{angle})
}
function timeReadout(){
  $('timeReadout').hidden=!f.observing
  button('clock').disabled=f.locked
  $('hud').classList.toggle('observing',f.observing)
  if(!f.observing)return
  text('rate',f.clock.rate?number(f.clock.rate)+'×':t('frozen'))
  text('epoch',timeStamp())
  text('localTime',localTime())
}
function setTimeRate(rate){
  clearKeys()
  f.setRate(rate)
  if(f.observing)trialReady=autoDive=false
}
function rateName(rate){
  if(rate<=1)return t(rate?'realtime':'frozen')
  if(rate<3600)return t('rateMinutes',{n:rate/60})
  if(rate<day)return t('rateHours',{n:rate/3600})
  return t('rateDays',{n:rate/day})
}
function showClock(){
  const presets=watches.map(([key,id])=>{
    const title=t('watch'+key[0].toUpperCase()+key.slice(1))
    return '<button data-watch="'+key+'"><i class="orb body'+id+'" style="--color:'+bodies[id].color+'"></i><span>'+title+'<small>'+bodies[id].name+'</small></span></button>'
  })
  const choices=timeRates(f).map(rate=>'<button data-rate="'+rate+'" aria-pressed="'+(rate===f.clock.rate)+'">'+rateName(rate)+'</button>')
  $('content').innerHTML='<div class="chronometer"><div><b>'+f.body.name+'</b>'+timeStamp()+'</div><small>'+localTime()+'</small></div>'+
    '<h2>'+t('rateLabel')+'</h2><div class="rates">'+choices.join('')+'</div><p>'+t('watchHelp')+'</p>'+
    '<h2>'+t('watchTitle')+'</h2><div class="watches">'+presets.join('')+'</div>'
}
const seconds=s=>s.toFixed(s<1?2:1)+' s'
const delayText=s=>s===0?'0 ms':s<.001?'<1 ms':s<1?Math.round(s*1000)+' ms':seconds(s)
const signalPercent=()=>Math.round(100*radio.link.strength)+'%'
function radioStatus(compact){
  const {blocker,offline,strength}=radio.link
  if(offline)return t('receiverFail')
  if(blocker)return t('blocked',{body:blocker.name})
  if(radio.remaining)return t('waitingReply',{time:seconds(radio.remaining)})
  if(radio.message==='reply')return t('echo')
  if(radio.message==='beacon')return t('receiving')
  if(radio.message==='acquired')return t('signalBack')
  return compact?t('Earth')+' · '+signalPercent():t(strength<.25?'weakSignal':'carrierLock')
}
const bars=document.querySelectorAll('.signalBars i')
function radioReadout(){
  const el=$('earthLink'),{distance,delay,strength}=radio.link
  el.disabled=f.locked
  el.classList.toggle('blocked',!radio.connected)
  el.classList.toggle('receiving',radio.connected&&!!radio.message)
  bars.forEach((bar,i)=>bar.classList.toggle('lit',strength>i/bars.length))
  text('contact',radioStatus(true))
  text('linkData',range(distance)+' · '+delayText(delay))
}
function showJournal(){
  const {distance,delay}=radio.link
  const metric=(label,value)=>'<div><dt>'+t(label)+'</dt><dd>'+value+'</dd></div>'
  const rows=trip.log.read().map(e=>{
    const b=bodies[e.id],date=new Date(e.at)
    const stamp=date.getFullYear()+'-'+pad(date.getMonth()+1)+'-'+pad(date.getDate())+' '+pad(date.getHours())+':'+pad(date.getMinutes())
    const coord=Math.abs(e.lat).toFixed(3)+'°'+(e.lat<0?'S':'N')+' · '+Math.abs(e.lon).toFixed(3)+'°'+(e.lon<0?'W':'E')
    const label=t(e.kind==='loss'?'logLoss':e.kind==='impact'?'logCrash':'touchdown')
    const depth=e.depth>0?' · '+t('depth',{range:range(e.depth)}):''
    return '<li><i class="orb body'+b.id+'" style="--color:'+b.color+'"></i><div><b>'+b.name+'</b><span class="'+e.kind+'">'+label+'</span><small>'+coord+depth+'</small></div><time>'+stamp+'</time></li>'
  }).join('')
  const pending=!!radio.remaining,disable=pending||!radio.connected
  const note=!radio.connected?t('linkInfo'):pending?t('pingProgress'):t('pingInfo',{time:seconds(radio.roundTrip)})
  const last=radio.lastHeard===null?'':t('heardAgo',{time:seconds(radio.time-radio.lastHeard)})
  $('content').innerHTML='<div class="station"><i class="orb body3" style="--color:'+bodies[3].color+'"></i><div><b>'+t('earthLink')+'</b><small>'+radioStatus(false)+'</small></div>'+
    '<button data-act="ping" '+(disable?'disabled':'')+'>'+t('ping')+' <kbd>K</kbd></button></div>'+
    '<dl class="linkStats">'+metric('distanceEarth',range(distance))+metric('lightTime',delayText(delay))+metric('strength',signalPercent())+'</dl>'+
    '<p>'+note+'</p>'+summary(trip,true)+'<div class="logHead"><b>'+t('recentEvents')+'</b><small>'+t('temporaryEntries',{n:logLimit})+'</small></div>'+
    (rows?'<ol class="logList" tabindex="0">'+rows+'</ol>':'<p class="logEmpty">'+t('emptyLog')+'</p>')
  if(last)document.querySelector('.station small').textContent+=' · '+last
}
function dispatch(){
  const el=$('dispatch'),message=trip.message
  el.hidden=!message||f.observing||f.locked||!$('mouseNotice').hidden||
    (f.guided&&['launchSignal','firstCourse','landingSignal','siteSignal','arrivalSignal','homeOrbit'].includes(message.key))
  if(el.hidden)return
  const {key,id}=message
  const ground=['launchSignal','reconnectSignal','homeOrbit'].includes(key)
  if(ground&&!radio.connected){el.hidden=true;return}
  text('sender',t(ground?'earthLink':'voyage'))
  text('signalText',t(key,{body:bodies[id]?.name}))
  el.style.opacity=Math.min(1,(message.until-trip.elapsed)*1.6)
}
function instruments(fov){
  compass();target(fov);gravityPanel();dispatch()
  timeReadout()
  radioReadout()
  $('hud').classList.toggle('transit',f.phase==='orbit'||f.phase==='descent')
  const falling=f.phase==='free'&&f.strongGravity&&f.verticalSpeed<0
  const loss=f.phase==='fall'?failure(f):null
  const hazard=f.overload
  text('state',f.observing?t('observing'):loss?loss.state:t(hazard>.38?'thrustLoss':falling?'falling':f.phase))
  const display=$('hud')
  const outage=powerLoss(f)
  display.classList.toggle('blackout',outage>=1)
  display.classList.toggle('dropout',outage>=.52)
  display.classList.toggle('disabled',f.locked)
  display.classList.toggle('static',!!loss&&(loss.id===6||loss.progress>.19)&&
    (loss.shock>.21||loss.id===0&&Math.sin(f.time*22)>.5))
  const hover=f.phase==='hover',low=hover||f.phase==='landed'
  const piloted=hover||f.phase==='free'
  const meters=low||piloted&&f.speed<1
  const speed=(hover?f.horizontalSpeed:f.speed)*(meters?1000:1)
  const cap=f.speedLimit(keys.has('KeyB'))
  const capText=hover?(cap*1000).toFixed(1):cap<1000?cap.toFixed(2):number(cap)
  const cruising=f.phase==='free'&&f.forwardSpeed>0&&!f.sideSpeed&&Math.abs(f.forwardSpeed-f.speed)<.005&&
    !keys.has('KeyW')&&!keys.has('Space')&&!keys.has('KeyS')&&f.forwardSpeed<cap
  const accelerating=(f.thrustTime>0||f.strafeTime>0)&&Math.hypot(f.forwardSpeed,f.sideSpeed)<cap
  text('driveMode',t(hover?'groundSpeed':accelerating?'accelerating':cruising?'cruising':'speed'))
  text('driveLabel',piloted?t(hover?'limit':'driveLimit',{speed:capText+(hover?' m/s':' km/s')}):t('thrust'))
  text('speedUnit',meters?'m/s':'km/s')
  text('speed',meters?speed.toFixed(1):speed<1000?speed.toFixed(2):number(speed))
  $('speed').style.fontSize=speed>=1e6?'67%':speed>=1e5?'77%':speed>=1e4?'82%':''
  $('vertical').hidden=f.locked
  button('land').disabled=!f.local||f.phase==='landed'
  const pct=100*(hover?f.horizontalSpeed/cap:f.power*f.engineAuthority)
  const hp=Math.round((1-f.damage)*100)+'%'
  $('integrity').style.width=hp
  $('power').style.width=pct.toFixed(2)+'%'
  text('throttle',pct>0&&pct<1?'<1%':Math.round(pct)+'%')
  text('hp',hp)
  $('hp').classList.toggle('worn',!!f.recentDamage||f.damage>=.7)
  text('temp',number(f.temperature)+'°C')
  text('guide',f.action)
  button('guide').classList.toggle('active',f.guided)
  button('guide').disabled=button('map').disabled=f.locked
  $('hud').classList.toggle('danger',f.locked||hazard>.38)
  const warning=f.brakeWarning
  $('notice').classList.toggle('terrainAlert',!f.locked&&(f.obstacle!=null||!!f.groundNotice||!!warning?.urgent||!!f.recentDamage))
  text('notice',flightNotice(loss,hazard,falling,warning))
}
function ringHeight(name,h){
  return t(name)+' · '+t(h<0?'belowPlane':'abovePlane',{range:range(Math.abs(h))})
}
function flightNotice(loss,hazard,falling,warning){
  const body=f.body.name
  const altitude=()=>t('altitude',{range:range(f.alt)})
  const clouds=(place=body)=>t('clouds',{place,range:range(f.alt)})
  if(f.observing)return f.time-f.observationStart<4?t('watchHint',{body}):''
  if(trialReady)return body+' · 180 m · '+t(touch.matches?'trialTouch':sunwardTrial?'trialRise':'trialKey')
  if(loss){
    if(loss.id===0)return t('photosphere')+' · '+loss.state
    if(loss.id===6&&loss.index===3)return t('hullLost')
    if(loss.id===7&&loss.progress>=.48)return t('powerLost')
    return t('depthPressure',{depth:range(f.depth),pressure:loss.pressure.toFixed(1)})
  }
  const drivingIn=f.phase==='free'&&f.verticalSpeed<dot(f.drift,f.normal)-1
  const pullUp=()=>t(touch.matches?'escapeBothTouch':'escapeBothKey')
  if(hazard>.04){
    const status=hazard>.38?t('thrustLeft',{value:Math.round(100*f.engineAuthority)}):t('warning')
    if(falling&&drivingIn)return status+' · '+altitude()+' · '+pullUp()
    return t('escapeLimit',{warning:status,range:range(f.alt),escape:pullUp()})
  }
  if(!f.locked&&f.obstacle!=null)
    return t('clearance',{height:number(f.alt*1000)})+' · '+t('pullUp',{range:range(f.obstacle)})
  if(!f.locked&&f.groundNotice){
    const site=t('landingDenied',{reason:t(f.groundNotice)})
    return f.recentDamage?site+' · '+t('hullDamage',{loss:f.recentDamage}):site
  }
  if(f.phase==='landed'&&f.recentDamage)return body+' · '+t('hardLanding')+' · '+t('hullDamage',{loss:f.recentDamage})
  if(f.phase==='descent'&&f.terrain){
    if(f.holdReason)return t('landingDenied',{reason:t(f.holdReason)})+' · '+altitude()
    if(f.diversion)return t('divertLanding',{range:range(f.diversion)})+' · '+altitude()
  }
  if(f.phase==='orbit'){
    if(f.satellitePass)return t('survey'+f.target.en)+' · '+altitude()
    if(f.eclipsePass){
      const sun=sunlightAt(f)
      if(sun.light===0)return t('totality')
      if(sun.light<1)return t('eclipseCoverage',{percent:Math.min(99,Math.round((1-sun.light)*100))})
      return t('eclipseCourse',{body})
    }
    if(f.body.id===7&&f.polarPass){
      const elevation=dot(f.normal,uranusAxes[1])*(f.alt+f.body.r)
      return f.elapsed<5?t('polarPass'):f.elapsed<14?ringHeight('darkRings',elevation):clouds(t('northCap'))
    }
    if(f.body.id===6&&f.ringPass){
      return f.elapsed<6?t('ringPass'):f.elapsed>24?clouds():ringHeight('ringB',ringPosition(f.pos,f.world)[1])
    }
    if((f.body.id===5||f.body.id===8)&&f.stormPass){
      const name=t(f.body.id===5?'redSpot':'darkSpot')
      return f.elapsed<6?body+' / '+name+' · '+range(f.alt):t('stormWidth',{name,width:f.body.id===5?'16,300':'13,000'})
    }
    return f.target.name+' · '+range(f.alt)
  }
  if(f.phase==='descent'){
    if(f.body.id===7)return clouds(dot(f.normal,uranusAxes[1])>.83?t('polarHaze'):body)
    if(f.body.id===8)return clouds(f.alt<710?t('methaneClouds'):body)
    if(f.body.id===6)return clouds()
    if(f.body.id===5){
      const storm=!f.sunset&&dot(f.site,worldVector(f.body,jupiterAxes[2]))>.998
      return (storm?t('redSpot'):body)+' / '+altitude()
    }
  }
  if(f.phase==='impact')return t('collision')
  if(f.phase==='landed')return body+' · '+t(touch.matches?'takeoffTouch':'takeoffKey')
  if(f.phase==='hover'){
    const status=f.rising?'lifting':keys.has('Space')&&f.assisted&&!f.speed?'hovering':''
    return body+' · '+t('clearance',{height:number(f.alt*1000)})+(status?' · '+t(status):'')
  }
  if(f.phase==='launch'||f.phase==='descent')return (f.body.fatal?t('fatalWarning')+' / ':'')+altitude()
  if(warning&&f.stabilized){
    const brake=t(touch.matches?'brake':'brakeKey')
    const lift=t(touch.matches?'up':'shiftKey')
    if(warning.urgent)return altitude()+' · '+t('shortBrake',{brake,lift})
    return altitude()+' · '+t('brakeEstimate',{range:range(warning.distance),brake})
  }
  if(warning&&!f.strongGravity)return altitude()+' · '+pullUp()
  if(f.phase==='free'&&f.strongGravity){
    const position=body+' · '+altitude()
    if(keys.has('Space')&&keys.has('ShiftLeft'))return position+' · '+t(falling?'slowingFall':'climbing')
    if(keys.has('Space')&&falling)return altitude()+' · '+t('noHover')+' · '+pullUp()
    return falling?position+' · '+pullUp():position
  }
  if(f.phase==='free'&&keys.has('Space')&&keys.has('ShiftLeft'))
    return altitude()+' · '+t(f.verticalSpeed<0?'slowingFall':'climbing')
  if(keys.has('Space'))return t(f.assisted?f.speed?'braking':'hovering':'gravityBrake')
  if(keys.has('KeyB')&&f.power>0)return t('boosting')
  if(f.phase==='route')return t('heading',{body:f.target.destination})+' · '+range(height(f.pos,f.target))
  if(f.close&&!f.body.fatal&&f.time<aimHintUntil&&f.alt>=100)return t(f.aimed?'aimed':'below')+' · '+f.siteLight
  if(f.local&&(f.alt<100||trial&&diveTrial||keys.has('ShiftLeft')||keys.has('KeyF')))return body+' · '+altitude()
  return ''
}
const shortcut=(action,label=action)=>'<button data-act="'+action+'">'+t(label)+'</button>'
const bindings=[
  ['W / S','moveHelp'],['A / D','strafeHelp'],['shiftKey','liftHelp'],['F','descentHelp'],
  ['Space','brakeHelp'],['mouse','lookHelp'],['← ↑ ↓ →','turnHelp'],['Q / E','rollHelp'],['Z','levelHelp'],
  ['B','boostHelp'],['L','landHelp'],['M','mapHelp'],['G','guideHelp'],
  ['J','journal'],['K','ping'],
  ['C','clockHelp'],['[ / ]','rateHelp'],['1','resetClock'],['0','holdClock'],['V','lampHelp'],['R','assistHelp'],['X','hudHelp'],['Esc','pauseHelp']
]
function flybyButton(id,replay=false){
  const route=passes.find(p=>p.id===id)
  return route?shortcut(route.key,route.key+(replay&&!bodies[id].primary?'Retry':'')):''
}
function mapInfo(){
  const b=selected
  document.querySelectorAll('[data-body]').forEach(el=>el.classList.toggle('selected',Number(el.dataset.body)===b.id))
  const travel=f.phase==='landed'&&b!==f.body?'launchCruise':!withinApproach(f.pos,b,f.world)?'route':
    f.phase==='landed'?'takeoff':b.fatal?'confirmDive':f.aimed?'landAt':'landBelow'
  const stats=t('stats',{type:b.primary?bodies[b.primary].name+' · '+b.type:b.type,radius:number(b.r),gravity:(b.mu/b.r**2/.00980665).toFixed(2)})
  $('details').innerHTML=`<div class="worldTitle"><b>${b.name}</b><small>${b.en.toUpperCase()}</small><span class="${b.fatal?'warn':''}">${t(b.fatal?'fatal':'safe')}</span></div>
    <p>${stats}</p><p>${b.desc}</p>
    ${objective(trip,b)}
    <div class="readout">${t(b.id>=5&&b.id<=8?'cloudDistance':'surfaceDistance')} <b>${range(f.body===b?f.alt:height(f.pos,b))}</b></div>
    <div class="actions">${shortcut('lock')}${shortcut('travel',travel)}${eclipseWorlds.includes(bodies[b.id])?shortcut('eclipse'):''}${options.mapShortcuts?flybyButton(b.id):''}</div>`
}
let lossAt=null
function lastSignal(){
  const report=f.recording
  if(!report)return '<p>'+f.body.name+' · '+t('surfaceImpact')+'</p>'
  const row=(label,value)=>'<div><dt>'+t(label)+'</dt><dd>'+value+'</dd></div>'
  const location=f.body.name+' · '+(report.id===0?t('photosphere'):t('depth',{range:range(report.depth)}))
  return '<div class="carrier">'+t('recorder')+'</div><dl class="recorder">'+
    row('lastPosition',location)+
    row('lastSpeed',number(report.speed)+' km/s')+
    (report.id===0?row('temperature',number(report.temperature)+' °C'):row('pressure',report.pressure.toFixed(1)+' bar'))+
    row('cause',report.cause)+row('life',t('none'))+'</dl>'
}
function credits(){
  if(mode==='lite')return '<p>'+t('procedural')+'</p>'
  const link=(href,label)=>`<a href="${href}" target="_blank" rel="noopener">${label}</a>`
  const sources=[
    t('mercuryCredit',{
      terrain:link('https://astrogeology.usgs.gov/search/map/mercury_messenger_global_dem_665m',t('terrainLink')),
      mosaic:link('https://astrogeology.usgs.gov/search/map/mercury_messenger_mdis_global_color_mosaic_665m',t('mosaicLink'))
    }),
    t('moonCredit',{kit:link('https://science.nasa.gov/svs/cgi-moon-kit/','NASA CGI Moon Kit')}),
    t('marsCredit',{
      viking:link('https://www.mars.asu.edu/data/mdim_color/',t('vikingLink')),
      mola:link('https://pds-geosciences.wustl.edu/mgs/mgs-m-mola-5-megdr-l3-v1/mgsl_300x/meg016/',t('molaLink'))
    }),
    t('otherCredit',{
      scope:link('https://www.solarsystemscope.com/textures/','Solar System Scope'),
      license:link('https://creativecommons.org/licenses/by/4.0/','CC BY 4.0')
    })
  ].map(copy=>'<p>'+copy+'</p>').join('')
  return '<details><summary>'+t('credits')+'</summary>'+sources+'</details>'
}
function show(name=''){
  panel=name;clearKeys();drag=null
  if(name){releaseMouse();mouseNotice('')}
  $('overlay').hidden=!name
  document.body.classList.toggle('dialog',!!name)
  if(!name)return
  $('overlay').scrollTop=0
  const report=trip.finished?trip.perfect?'fullReturn':'homecoming':'tripReport'
  text('title',t(name==='pause'?'paused':name==='dead'?'signalLost':name==='report'?report:name))
  button('back').hidden=name==='dead'
  $('overlay').className=name
  if(name==='pause'){
    $('content').innerHTML='<div class="stack">'+shortcut('back','resume')+(f.locked?'':shortcut('journal'))+shortcut('help')+shortcut('settings')+shortcut('restart')+'</div>'
  }else if(name==='map'){
    selected=trip.recommendMoon&&f.target.id===3&&f.body.id===3&&f.phase==='free'?f.world[9]:f.target
    $('content').innerHTML=course(trip,f)+'<div class="planets">'+bodies.map(b=>planetButton(trip,b)).join('')+'</div><div id="details"></div>'
    mapInfo()
  }else if(name==='help'){
    const rows=bindings.map(([k,v])=>'<div><kbd>'+(k==='mouse'||k==='shiftKey'?t(k):k)+'</kbd>'+t(v)+'</div>')
    const tips=['voyageHelp','piloting','gravityHelp','steering','surfaceHelp','autopilotHelp','linkHelp']
    $('content').innerHTML='<div class="bindings">'+rows.join('')+'</div>'+tips.map(key=>'<p>'+t(key)+'</p>').join('')
  }else if(name==='clock'){
    showClock()
  }else if(name==='journal'){
    showJournal()
  }else if(name==='report'){
    trip.reportPending=false
    const actions=trip.finished?shortcut('restart')+shortcut('back','keepFlying'):shortcut('map')+shortcut('back','resume')
    $('content').innerHTML=summary(trip)+'<div class="actions">'+actions+'</div>'
  }else if(name==='settings'){
    const slider=(id,min,max,step)=>`<label>${t(id)}<input type="range" data-setting="${id}" min="${min}" max="${max}" step="${step}" value="${options[id]}"><output>${options[id]}</output></label>`
    const textures=standalone?'':`<label>${t('textureQuality')}<select data-setting="textures" aria-describedby="textureHint" ${switching?'disabled':''}><option value="balanced">${t('balanced')}</option><option value="lite">${t('lite')}</option></select></label>
    <p role="status" id="textureHint">${t(switching?'textureLoading':mode+'Info')}</p>`
    $('content').innerHTML=`${textures}
    <label>${t('language')}<select data-setting="language"><option lang="en" value="en">English</option><option lang="zh-CN" value="zh-CN">简体中文</option></select></label>
    <label>${t('quality')}<select data-setting="quality"><option value="auto">${t('auto')}</option><option value="high">${t('high')}</option><option value="low">${t('low')}</option></select></label>
    <label>${t('antialias')}<select data-setting="antialias"><option value="auto">${t('auto')}</option><option value="off">${t('off')}</option></select></label>
    ${slider('sensitivity',.2,2,.1)}${slider('volume',0,100,1)}${slider('radioVolume',0,100,1)}
    <label>${t('mode')}<select data-setting="assist"><option value="on">${t('assisted')}</option><option value="off">${t('manual')}</option></select></label>
    <p>${t('assistInfo')}</p>
    <label>${t('mapShortcuts')}<input type="checkbox" role="switch" data-setting="mapShortcuts" aria-describedby="shortcutHint" ${options.mapShortcuts?'checked':''}></label>
    <p id="shortcutHint">${t('mapShortcutsInfo')}</p>${credits()}`
    document.querySelector('[data-setting="language"]').value=language
    if(!standalone)document.querySelector('[data-setting="textures"]').value=mode
    document.querySelector('[data-setting="quality"]').value=options.quality
    document.querySelector('[data-setting="antialias"]').value=options.antialias
    document.querySelector('[data-setting="assist"]').value=options.assisted?'on':'off'
  }else if(name==='dead'){
    const replay=trial?shortcut('retry','retryTrial'):flybyButton(f.body.id,true)
    const lost=!trip.finished&&trip.landings.size?'<p>'+t('lostRecords',{n:trip.landings.size})+'</p>':''
    $('content').innerHTML=lastSignal()+lost+'<div class="actions">'+replay+shortcut('restart')+'</div>'
  }
}
function setAssist(enabled){
  options.assisted=enabled
  liftUntil=0
  f.setAssist(enabled)
  save()
}
// A flyby or a viewing preset moves the ship without adding a fictitious
// transfer. Retain this expedition's records and wear on a live switch.
function changeFlight(next,restart=false){
  next.startClock()
  if(restart||f.locked)trip=new Expedition(next,restart&&!trial)
  else{
    next.damage=f.damage
    trip.join(next)
  }
  f=next
  radio=new Radio(f)
}
function action(a){
  if(lossAt!==null&&!panel)return
  if(f.locked&&['clock','journal','ping'].includes(a))return
  if(a==='ping'){
    if(radio.ping()&&panel)show()
    return
  }
  if(a==='retrace'){show('report');return}
  if(a==='home'){selected=f.world[3];a='travel'}
  const route=a==='eclipse'&&eclipseWorlds.includes(bodies[selected.id])?
    {fly:assisted=>Flight.eclipseApproach(bodies[selected.id],assisted)}:passes.find(p=>p.key===a)
  if(route||['guide','restart','retry','lock','travel','land'].includes(a))autoDive=false
  if(route||a==='restart'||a==='retry'&&trial){
    lossAt=null
    delete document.body.dataset.loss
    if(a!=='retry')trial=null
    changeFlight(route?route.fly(options.assisted):trial?startTrial():new Flight(options.assisted),!route)
    trialReady=!!trial&&waitForThrottle
    mouseNotice('')
    aimHintUntil=0;hud=true;$('hud').hidden=false;show();return
  }
  if(panel==='dead'||lossAt!==null)return
  if(a==='assist'){
    if(f.locked||f.guided)return
    setAssist(!f.assisted)
    const down=t(touch.matches?'brake':'brakeKey'),up=t(touch.matches?'up':'shiftKey')
    mouseNotice(f.stabilized?t('holdHover',{key:down}):t('holdLift',{mode:t(f.assisted?'assisted':'manual'),key:up}),1800)
  }
  else if(a==='lamp'){
    if(f.locked)return
    options.searchlight=!options.searchlight
    save()
  }
  else if(a==='sound'){options.muted=!!options.volume&&!options.muted;if(!options.volume)options.volume=55;save()}
  else if(a==='back'||panel===a)show()
  else if(a==='lock'||a==='travel'){
    trip.recommendMoon=false
    trip.signal=null
    f.cancel()
    f.target=selected
    if(a==='travel'){trialReady=false;f.guide()}
    show()
  }else if(a==='guide'||a==='land'){
    trialReady=false
    clearKeys()
    if(a==='guide')f.guide()
    else f.landBelow()
  }
  else if(a==='map'&&f.locked)return
  else show(a)
  if(!options.muted)beep()
}
document.addEventListener('click',e=>{
  const el=e.target.closest('button')
  if(el?.dataset.rate){
    setTimeRate(Number(el.dataset.rate))
    show()
  }else if(el?.dataset.watch){
    changeFlight(observe(el.dataset.watch,options.assisted))
    trial=null
    trialReady=autoDive=false
    aimHintUntil=0
    show()
  }else if(el?.dataset.act)action(el.dataset.act)
  else if(el?.dataset.body){selected=f.world[el.dataset.body];mapInfo();beep(520)}
  else if(e.target===$('overlay')&&panel!=='dead')show()
  el?.blur()
})
async function switchTextures(next){
  if(standalone||switching||next===mode)return
  switching=true
  document.querySelector('[data-setting="textures"]').disabled=true
  text('textureHint',t('textureLoading'))
  try{
    await render.setTextureMode(next)
    mode=document.documentElement.dataset.mode=next
    rememberMode(mode)
  }catch(error){
    console.warn('Texture switch failed',error)
  }finally{
    switching=false
    if(panel==='settings'){
      show('settings')
      if(mode!==next)text('textureHint',t('textureFailed'))
      document.querySelector('[data-setting="textures"]').focus({preventScroll:true})
    }
  }
}
document.addEventListener('input',e=>{
  const el=e.target,id=el.dataset.setting
  if(!id)return
  if(id==='textures'){switchTextures(el.value);return}
  if(id==='language'){
    const showCredits=$('content').querySelector('details')?.open
    localizePage(el.value)
    updatePanelButtons()
    show('settings')
    if(showCredits)$('content').querySelector('details').open=true
    document.querySelector('[data-setting="language"]').focus({preventScroll:true})
    return
  }
  if(id==='assist'){setAssist(el.value==='on');return}
  if(id==='volume')options.muted=false
  if(id==='mapShortcuts')options[id]=el.checked
  else if(id==='quality'||id==='antialias')options[id]=el.value
  else{options[id]=Number(el.value);el.nextSibling.value=el.value}
  save()
  if(id==='volume'){sound(f,options.volume/100,radio,options.radioVolume/100);beep(430,.2)}
})
document.addEventListener('keydown',e=>{
  if(e.metaKey||e.ctrlKey||e.altKey||!render)return
  initAudio()
  if(e.code==='Escape'){
    if(lockPending||document.pointerLockElement===canvas){
      releaseMouse()
      clearKeys()
      mouseNotice(t('released'))
    }
    else if(!e.repeat)action(panel?'back':'pause')
    return
  }
  if(panel&&['INPUT','SELECT'].includes(e.target.tagName))return
  if(e.code==='Space'&&!panel)e.preventDefault()
  if(e.repeat)return
  if(!panel&&!f.locked&&['BracketLeft','BracketRight','Digit1','Digit0'].includes(e.code)){
    const rates=timeRates(f)
    const next=rates.indexOf(f.clock.rate)+(e.code==='BracketLeft'?-1:1)
    const rate=e.code==='Digit1'?1:e.code==='Digit0'?0:rates[next]
    if(rate!==undefined)setTimeRate(rate)
    return
  }
  const a={KeyC:'clock',KeyJ:'journal',KeyK:'ping',KeyV:'lamp',KeyM:'map',KeyG:'guide',KeyL:'land',KeyH:'help',KeyP:'pause',KeyR:'assist',KeyT:trial?'retry':null}[e.code]
  if(a&&(!panel||a===panel||panel==='journal'&&a==='ping'||panel==='dead'&&a==='retry'))action(a)
  else if(!panel){
    if(e.code==='KeyZ'){f.levelView();return}
    if(e.code==='KeyX'){$('hud').hidden=hud;hud=!hud}
    holdKey(e.code)
  }
})
document.addEventListener('keyup',e=>releaseKey(e.code))
document.addEventListener('pointerdown',e=>{
  initAudio()
  if(e.pointerType==='mouse'&&e.target===canvas){
    e.preventDefault()
    if(e.button===0)captureMouse()
    return
  }
  const hold=e.target.dataset.hold
  if(hold){
    holdKey(hold);e.target.setPointerCapture(e.pointerId)
    e.target.onlostpointercapture=()=>releaseKey(hold)
  }
  if(e.target===canvas&&!panel&&document.pointerLockElement!==canvas&&e.button===0){
    drag={id:e.pointerId,x:e.clientX,y:e.clientY}
    canvas.setPointerCapture(drag.id)
  }
})
function steer(dx,dy){
  if(panel||(f.locked&&f.phase!=='fall')||(!dx&&!dy))return
  const gain=options.sensitivity*2.1/innerHeight
  f.look(dx*gain,-dy*gain)
  aimHintUntil=f.time+2.5
}
canvas.onlostpointercapture=()=>{drag=null}
canvas.onpointermove=e=>{
  if(!drag||drag.id!==e.pointerId||document.pointerLockElement===canvas)return
  const dx=e.clientX-drag.x,dy=e.clientY-drag.y
  if(!drag.moved&&Math.hypot(dx,dy)<3)return
  drag.moved=true
  steer(dx,dy)
  drag.x=e.clientX;drag.y=e.clientY
}
canvas.oncontextmenu=e=>e.preventDefault()
canvas.onauxclick=e=>e.preventDefault()
document.addEventListener('mousemove',e=>{
  if(document.pointerLockElement===canvas&&mouseCaptured)steer(e.movementX,e.movementY)
})
window.addEventListener('blur',()=>{clearKeys();drag=null;releaseMouse()})
document.addEventListener('visibilitychange',()=>{
  if(document.hidden&&render&&!panel&&lossAt===null){show('pause');sound(f,0)}
})
let queue,graphicsFailed=false
canvas.addEventListener('graphicsfailure',event=>{
  graphicsFailed=true
  clearKeys()
  releaseMouse()
  sound(f,0)
  document.body.classList.remove('ready')
  text('progress',event.detail.message)
})
function frame(now){
  if(graphicsFailed)return
  const elapsed=Math.max(0,(now-last)/1000)
  const advance=flightDelta(elapsed)
  last=now
  if(lossAt!==null){
    if(!panel&&now-lossAt>=2450)show('dead')
    requestAnimationFrame(frame)
    return
  }
  if(!panel){
    // Preserve at least a few frames of a rapid implosion under GPU load.
    const collapse=f.phase==='fall'&&f.fallProgress>.93&&(f.body.id===5||f.body.id===7)
    let remain=collapse?Math.min(advance,.044):advance
    const yaw=axis('ArrowRight','ArrowLeft'),pitch=axis('ArrowUp','ArrowDown')
    if(yaw||pitch)aimHintUntil=f.time+2.5
    const roll=axis('KeyE','KeyQ')
    const liftAxis=axis('ShiftLeft','KeyF')
    while(remain>0&&f.phase!=='dead'){
      const dt=Math.min(1/60,remain)
      const turn=dt*options.sensitivity*1.05
      if(!f.hasTerrain&&f.nearGround)render.prepareGround(f)
      const old=f.phase,previousContact=f.touchdown
      const brake=keys.has('Space')||f.time<brakeUntil
      const thrust=axis('KeyW','KeyS'),strafe=axis('KeyD','KeyA')
      const lift=f.time<liftUntil?liftTap:liftAxis
      if(trialReady){
        if(!brake&&!thrust&&!strafe&&!lift){
          f.advanceView(dt,yaw*turn,pitch*turn,roll*turn)
          remain-=dt
          continue
        }
        trialReady=false
      }
      f.step(dt,{yaw:yaw*turn,pitch:pitch*turn,roll:roll*turn,thrust,strafe,tapView,lift,brake,boost:keys.has('KeyB'),reducedMotion:reduced.matches})
      if(autoDive&&f.phase!=='orbit'){
        autoDive=false
        if(old==='orbit'&&f.phase==='free'&&!brake&&!lift&&!thrust&&!strafe)f.guide(f.target,{sunset:true})
      }
      trip.step(f,old,dt)
      if(previousContact!==f.touchdown&&!f.locked)landingSound(f.touchdown.strength)
      else if(old!==f.phase&&f.phase!=='dead')beep(f.locked?110:470,.55,.25,f.locked?21:640)
      remain-=dt
    }
    if(f.phase==='dead'){
      if(f.body.fatal){
        lossAt=now
        clearKeys()
        releaseMouse()
        mouseNotice('')
        sound(f,0)
        document.body.dataset.loss=f.body.id===0?'white':'black'
        requestAnimationFrame(frame)
        return
      }
      show('dead')
    }
  }
  if(!panel){
    radio.update(f,advance)
    trip.receive(radio.connected)
    if(trip.reportDue(f))show('report')
  }
  sound(f,options.muted||panel&&panel!=='settings'?0:options.volume/100,radio,options.radioVolume/100)
  if(!panel||panel==='settings'){
    const fov=render(f,options,panel?0:elapsed,hud)
    queue.submitted()
    if(hud)instruments(fov)
    queue.next(frame)
  }else{
    requestAnimationFrame(frame)
  }
}
try{
  const surfaceStart=([1,4,9].includes(f.body.id)||f.body.primary)&&f.alt<275
  const message=surfaceStart?t('surfaceLoad',{body:f.body.name}):f.body.id===2?t('venusLoad'):
    t(mode==='lite'?'skyLoad':'preparing')
  text('progress',message)
  await new Promise(done=>requestAnimationFrame(()=>requestAnimationFrame(done)))
  const draw=await createRenderer(canvas,f,{mode,progress:(count,total)=>{
    if(!graphicsFailed)text('progress',t('gpuPreparing',{count,total}))
  }})
  text('progress',t('gpuFirstFrame'))
  draw(f,options,0,hud)
  await draw.ready()
  render=draw
  queue=draw.queue
  last=performance.now()
  document.body.classList.add('ready')
  requestAnimationFrame(frame)
}catch(err){
  console.error(err)
  text('progress',err instanceof GraphicsError?err.message:t('loadError'))
}
