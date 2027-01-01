// Offline only. Raw numeric arrays for the two USGS MESSENGER GeoTIFFs
// listed in README. Their uncompressed little-endian strips are read directly.
//   node tools/mercury-data.mjs DEM_v2.tif ClrMosaic_v3.tif
import {readFileSync, writeFileSync} from 'node:fs'

const width=4096,height=width/2
const size=width*height
const byte=v=>Math.min(255,Math.max(0,Math.round(v)))
function raster(file,w,offset,planes,bytes){
  const data=readFileSync(file)
  if(data.toString('ascii',0,2)!=='II'||data.length!==offset+w*w/2*planes*bytes)
    throw Error('Expected the original uncompressed USGS file: '+file)
  return data.subarray(offset)
}

// Box filter area-weighted samples. Ignore nulls in the WAC mosaic.
function downsample(data,w,startX,planes){
  const step=w/width
  const output=new Uint8Array(size*planes)
  const area=w*w/2
  for(let y=0,i=0;y<height;y++){
    const top=y*step,endY=top+step
    for(let x=0;x<width;x++){
      const left=((x+startX)%width)*step,endX=left+step
      let r=0,g=0,b=0,total=0
      for(let yy=Math.floor(top);yy<endY;yy++){
        const dy=Math.min(yy+1,endY)-Math.max(yy,top)
        for(let xx=Math.floor(left);xx<endX;xx++){
          const j=yy*w+xx
          const weight=dy*(Math.min(xx+1,endX)-Math.max(xx,left))
          if(planes===1){
            // The DEM is signed, 0.5 m per unit. Store 40 m per code.
            r+=data.readInt16LE(j*2)*weight
          }else{
            if(!data[j+area])continue
            r+=data[j]*weight
            g+=data[j+area]*weight
            b+=data[j+2*area]*weight
          }
          total+=weight
        }
      }
      if(planes===1)output[i++]=byte(136+r/total/80)
      else{
        // Suppress false colour and polar striping from high incidence angles.
        const blend=Math.max(0,Math.min(1,(Math.min(y,height-y)/height-.045)*9))*Math.min(1,total/step**2)
        const gray=(.25*r+.55*g+.2*b)/(total||1)
        const l=120+blend*(gray-108)*.83
        for(const channel of [r,g,b])output[i++]=byte(l+blend*(channel/(total||1)-gray)*.32)
      }
    }
  }
  return output
}
// DEM starts at 0 E, colour starts at -180 E. Both are north-up.
const dem=raster(process.argv[2],23040,92981,1,2)
writeFileSync('mercury-dem.gray',downsample(dem,23040,width/2,1))
const wac=raster(process.argv[3],23054,277317,3,1)
writeFileSync('mercury-mdis.rgb',downsample(wac,23054,0,3))
