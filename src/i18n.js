import {messages} from './messages.js'

// Respect the order in the browser's language list. An explicit script takes
// precedence over the region (for example, zh-Hans-TW and zh-Hant-CN).
export function browserLanguage({languages,language}={}){
  for(const tag of languages?.length?languages:[language]){
    if(typeof tag!=='string')continue
    try{
      const locale=new Intl.Locale(tag.replaceAll('_','-'))
      if(locale.language==='en')return 'en'
      if(locale.language==='zh'&&locale.maximize().script==='Hans')return 'zh-CN'
    }catch{} // Ignore malformed tags and keep looking.
  }
  return 'en'
}

export let language='en'
export function setLanguage(value){
  language=value==='zh-CN'?'zh-CN':'en'
}

export function t(key,values){
  const pair=messages[key]
  const text=pair[language==='en'?0:1]
  return values?text.replace(/\{(\w+)\}/g,(_,name)=>values[name]):text
}

export function localizePage(value){
  setLanguage(value)
  document.documentElement.lang=language
  for(const el of document.querySelectorAll('[data-i18n]')){
    el.textContent=t(el.dataset.i18n)
  }
  for(const el of document.querySelectorAll('[data-label]')){
    const label=t(el.dataset.label)
    el.setAttribute('aria-label',label)
    if(el.hasAttribute('title'))el.title=label
  }
  for(const el of document.querySelectorAll('[data-language]')){
    el.setAttribute('aria-pressed',String(el.dataset.language===language))
  }
}
