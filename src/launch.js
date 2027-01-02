import {browserLanguage,localizePage,t} from './i18n.js'
import {launchOptions,preferredMode,rememberMode} from './editions.js'

localizePage(browserLanguage(navigator))
const cover=document.querySelector('#cover')
const loader=document.querySelector('#loader')
const standalone=document.documentElement.hasAttribute('data-lite')
const launch=launchOptions(new URLSearchParams(location.search),standalone,preferredMode())

// Render a still frame on the game canvas. The title has no texture or game
// dependencies and doesn't consume GPU time while waiting for the player.
async function backdrop(signal){
  const {backdrop:draw}=await import('./gpu/device.js')
  if(!signal.aborted)await draw(document.querySelector('#space'),signal)
}

function startScreen(){
  cover.hidden=false
  const events=new AbortController()
  const {signal}=events
  backdrop(signal).catch(error=>console.warn('Could not render cover',error))
  const launchButton=document.querySelector('#startFlight')
  const gear=document.querySelector('#coverSettings')
  const options=document.querySelector('#coverOptions')
  const select=document.querySelector('#coverMode')
  const hint=()=>document.querySelector('#coverHint').textContent=t(select.value+'Info')
  select.value=launch.mode
  hint()
  select.onchange=()=>{rememberMode(select.value);hint()}
  gear.onclick=()=>{
    options.hidden=!options.hidden
    gear.setAttribute('aria-expanded',String(!options.hidden))
  }
  for(const button of cover.querySelectorAll('[data-language]')){
    button.onclick=()=>{
      localizePage(button.dataset.language)
      hint()
      if(button.matches(':focus-visible'))launchButton.focus()
      else button.blur()
    }
  }
  return new Promise(resolve=>{
    launchButton.onclick=()=>{
      events.abort()
      cover.hidden=true
      resolve(select.value)
    }
    window.addEventListener('keydown',event=>{
      if(event.metaKey||event.ctrlKey||event.altKey||event.repeat)return
      if(event.key==='Escape'&&!options.hidden){gear.click();gear.focus()}
      if(event.key==='Enter'&&!event.target.closest('button,select')){
        event.preventDefault()
        launchButton.click()
      }
    },{signal})
  })
}

// A narrow window or touch screen can still be a desktop. Check before the
// title requests a device, including direct links and the standalone lite build.
const phone=navigator.userAgentData?.mobile||/iPhone|iPod|Windows Phone|(?:Android|HarmonyOS).*Mobile/i.test(navigator.userAgent)
if(phone||!navigator.gpu){
  const notice=document.querySelector('#compatibility')
  if(!phone){
    notice.querySelector('h1').textContent=t('gpuRequired')
    notice.querySelector('p').textContent=t('needWebGPU')
  }
  document.body.replaceChildren(notice)
  notice.hidden=false
}else{
  const mode=launch.direct?launch.mode:await startScreen()
  cover.remove()
  loader.hidden=false
  document.documentElement.dataset.mode=mode
  const retry=document.querySelector('#retryLite')
  retry.onclick=()=>{
    const url=new URL(location.href)
    url.searchParams.set('mode','lite')
    location.replace(url)
  }
  // A slow preview must not strand the player before settings are reachable.
  const timer=mode==='balanced'?setTimeout(()=>{retry.hidden=false},6000):null
  if(mode!=='lite'){
    const atlas=document.createElement('link')
    atlas.rel='preload'
    atlas.as='image'
    atlas.href=new URL('../textures/preview.webp',import.meta.url).href
    document.head.append(atlas)
  }
  try{
    await import('./app.js')
  }catch(error){
    console.error(error)
    document.querySelector('#progress').textContent=t('loadError')
  }finally{
    clearTimeout(timer)
    retry.hidden=mode==='lite'||document.body.classList.contains('ready')
  }
}
