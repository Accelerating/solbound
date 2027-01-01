import {t} from './i18n.js'
import {bodies} from './flight.js'
import {destinations} from './expedition.js'

const badge=id=>'<i class="orb body'+id+'" style="--color:'+bodies[id].color+'"></i>'
const tag=(id,label)=>'<span>'+badge(id)+label+'</span>'
const count=trip=>trip.landings.size+' / '+destinations.length

export function course(trip,f){
  const returning=trip.landings.size>0
  const goal=trip.finished?'freeAfterHome':returning?'bringHome':'firstLanding'
  const link=trip.finished?'<button data-act="report">'+t('tripReport')+'</button>':
    returning&&f.body.id!==3?'<button data-act="home">'+t('homebound')+' ↗</button>':''
  return '<div class="course"><b>'+t('voyage')+'</b><span>'+t(goal,{n:trip.landings.size})+'</span>'+link+'</div>'
}

export function planetButton(trip,b){
  const landed=trip.landings.has(b.id)||b.id===3&&trip.finished
  const surveyed=trip.surveys.has(b.id)
  const mark=landed?'<span class="landMark" title="'+t('touchdown')+'">✓</span>':''
  const star=surveyed?'<span class="surveyMark" title="'+t('surveyed')+'">✦</span>':''
  return '<button data-body="'+b.id+'">'+badge(b.id)+b.name+mark+star+'</button>'
}

export function objective(trip,b){
  const home=b.id===3,done=home?trip.finished:trip.surveys.has(b.id)
  const key=home?(trip.finished?'homecoming':'goalEarth'):'goal'+b.en
  const title=home?t('voyage'):t(done?'surveyed':'optional')
  return '<div class="objective'+(done?' complete':'')+'"><b>'+(done?'✦ ':'')+title+'</b><span>'+t(key)+'</span></div>'
}

// Fit a projection of the actual sampled course to its main axis. Preset
// jumps use separate subpaths. No invented legs connect distant presets.
export function trace(trip){
  const points=trip.trail
  if(points.length<2)return ''
  const [x0,y0]=points[0]
  let xx=0,yy=0,xy=0
  for(const [x,y] of points){
    xx+=(x-x0)**2
    yy+=(y-y0)**2
    xy+=(x-x0)*(y-y0)
  }
  const angle=Math.atan2(2*xy,xx-yy)/2
  const c=Math.cos(angle),s=Math.sin(angle)
  const project=([x,y])=>[c*(x-x0)+s*(y-y0),s*(x-x0)-c*(y-y0)]
  const path=points.map(project)
  const bounds=path.concat(trip.stops.map(s=>project(s.point)))
  const xs=bounds.map(p=>p[0]),ys=bounds.map(p=>p[1])
  const l=Math.min(...xs),r=Math.max(...xs),u=Math.min(...ys),d=Math.max(...ys)
  const zoom=Math.min(550/Math.max(.001,r-l),132/Math.max(.001,d-u))
  const fit=([x,y])=>[(320+(x-(l+r)/2)*zoom).toFixed(2),(88+(y-(u+d)/2)*zoom).toFixed(2)]
  const line=path.map((p,i)=>(points[i][2]?'M':'L')+fit(p)).join('')
  const dot=(p,color,radius)=>{
    const [x,y]=fit(p)
    return '<circle cx="'+x+'" cy="'+y+'" r="'+radius+'" fill="'+color+'" stroke="#0a1722" stroke-width="2"/>'
  }
  const marks=trip.stops.map(({point,id})=>dot(project(point),bodies[id].color,5)).join('')
  const [x,y]=fit(path.at(-1))
  // Show the endpoint first. Clustered landing sites still have their
  // own names in the manifest below the chart.
  const used=[]
  const label=(p,name)=>{
    const [x,y]=fit(p).map(Number)
    if(used.some(([a,b])=>Math.abs(x-a)<95&&Math.abs(y-b)<33))return ''
    used.push([x,y])
    const anchor=x>540?'end':x<100?'start':'middle'
    return '<text x="'+x+'" y="'+(y<50?y+25:y-17)+'" text-anchor="'+anchor+'">'+name+'</text>'
  }
  const labels=label(path.at(-1),t(trip.finished?'Earth':'shipLabel'))+
    label(path[0],t('originLabel'))+
    trip.stops.map(s=>label(project(s.point),bodies[s.id].name)).join('')
  return '<div class="trace"><svg viewBox="0 0 640 176" role="img" aria-label="'+t('flightPath')+'">'+
    '<path d="'+line+'" stroke="#667a8e" stroke-width="1.2"/>'+
    '<path class="courseLine" pathLength="1" d="'+line+'" stroke="#ffd075" stroke-width="2"/>'+
    dot(path[0],'#96caff',5)+marks+dot(path.at(-1),'#ffda8d',5)+
    '<circle cx="'+x+'" cy="'+y+'" r="10" stroke="#ffda8d" stroke-width="1"/>'+
    labels+'</svg><button data-act="retrace">↻ '+t('retrace')+'</button></div>'
}

export function summary(trip,compact=false){
  const s=Math.floor(trip.elapsed)
  const clock=[Math.floor(s/3600),Math.floor(s/60)%60,s%60].map(n=>String(n).padStart(2,'0')).join(':')
  const metric=(key,value)=>'<div><dt>'+t(key)+'</dt><dd>'+value+'</dd></div>'
  const stats='<dl class="flightStats">'+metric('flightTime',clock)+
    metric('tripDistance',Math.round(trip.distance).toLocaleString('en-US')+' km')+
    metric('sitesVisited',count(trip))+metric('lowHull',trip.minHull+'%')+'</dl>'
  const names=[...trip.landings].map(id=>tag(id,bodies[id].name)).join('')
  const stops=names?'<div class="samples">'+names+'</div>':''
  if(compact)return '<div class="tripLink"><b>'+t('voyage')+'</b><button data-act="report">'+t('tripReport')+' ↗</button></div>'+stats
  return '<div class="transmission">'+t(trip.finished?trip.perfect?'perfectSignal':'welcomeSignal':'tripGoal')+'</div>'+
    trace(trip)+stats+stops
}
