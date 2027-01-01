import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {messages} from '../src/messages.js'
import {browserLanguage,setLanguage,t} from '../src/i18n.js'
import {bodies,Flight,moonSite} from '../src/flight.js'
import {failure,recordLoss} from '../src/failure.js'

test('Use the first supported language in browser preference order',()=>{
  for(const tag of ['zh','zh-CN','zh-SG','zh-Hans','zh-Hans-HK','zh_Hans_CN','ZH-cn']){
    assert.equal(browserLanguage({languages:['fr',tag,'en']}),'zh-CN',tag)
  }
  for(const tag of ['en','en-US','EN-gb','en-AU']){
    assert.equal(browserLanguage({languages:[tag,'zh-CN']}),'en',tag)
  }
  assert.equal(browserLanguage({languages:['ja-JP','zh-CN'],language:'en-US'}),'zh-CN')
  assert.equal(browserLanguage({languages:[],language:'zh-CN'}),'zh-CN')
  assert.equal(browserLanguage({language:'zh-Hans'}),'zh-CN')
  assert.equal(browserLanguage({languages:[null,'invalid#','zh-CN']}),'zh-CN')
})

test('Traditional Chinese and unsupported languages fall through to the next match or English',()=>{
  for(const tag of ['de','ja-JP','zh-Hant','zh-Hant-CN','zh-TW','zh-MO','zh-HK','',null]){
    assert.equal(browserLanguage({language:tag}),'en',tag)
    assert.equal(browserLanguage({languages:[tag,'zh-CN']}),'zh-CN',tag)
  }
  assert.equal(browserLanguage(),'en')
})

test('The bilingual catalog covers HTML and literal keys with matching placeholders',()=>{
  const slots=s=>s.match(/\{\w+\}/g)?.sort()||[]
  for(const [key,[en,zh]] of Object.entries(messages)){
    assert.ok(en?.trim()&&zh?.trim(),key)
    assert.doesNotMatch(en,/\p{Script=Han}/u,key)
    assert.deepEqual(slots(en),slots(zh),key)
  }
  for(const file of ['index.html',...['app','launch','gpu/device','gpu/render','flight','failure','voyage','expedition'].map(n=>'src/'+n+'.js')]){
    const source=readFileSync(new URL('../'+file,import.meta.url),'utf8')
    for(const [,key] of source.matchAll(/(?:data-(?:i18n|label)="|(?:\bt|new GraphicsError)\(')(\w+)["'](?!\s*\+)/g)){
      assert.ok(Object.hasOwn(messages,key),file+' missing '+key)
    }
  }
})

test('Changing language updates the same flight and every world without changing navigation identifiers',()=>{
  const f=Flight.lunarOrbit(true,moonSite(0,0))
  const ids=bodies.map(b=>b.en)
  try{
    for(const lang of ['zh-CN','en']){
      setLanguage(lang)
      const zh=lang==='zh-CN'
      assert.equal(f.action,zh?'定点着陆':'Land on target')
      assert.equal(f.body.name,zh?'月球':'Moon')
      assert.equal(t('heading',{body:f.body.destination}),zh?'前往月球':'En route to the Moon')
      assert.equal(t('dive',{body:bodies[0].destination}),zh?'坠入太阳':'Dive into the Sun')
      for(const b of bodies){
        assert.equal(b.en,ids[b.id])
        for(const line of [b.name,b.desc,b.type,f.siteLight])assert.equal(/\p{Script=Han}/u.test(line),zh,line)
      }
    }
  }finally{setLanguage('en')}
})

test('All four stages of every fatal descent and the flight recorder are localized',()=>{
  try{
    for(const body of bodies.filter(b=>b.fatal)){
      for(const lang of ['zh-CN','en']){
        setLanguage(lang)
        const probe={body,depth:500,speed:26,temperature:620}
        const stages=new Set()
        for(let i=0;i<=100;i++){
          probe.fallProgress=i/100
          stages.add(failure(probe).state)
        }
        assert.equal(stages.size,4)
        const snapshot=recordLoss(probe)
        for(const line of [...stages,snapshot.cause]){
          assert.equal(/\p{Script=Han}/u.test(line),lang==='zh-CN',line)
        }
        setLanguage(lang==='en'?'zh-CN':'en')
        assert.equal(snapshot.cause,failure(probe).cause)
      }
    }
  }finally{setLanguage('en')}
})
