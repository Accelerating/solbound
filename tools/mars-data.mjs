// MGS MOLA MEGDR, 16 px/degree. Emit unsigned 16-bit samples for the
// resampling step. Reserve extra precision for the plains below +5 km.
import {readFileSync} from 'node:fs'
const data=readFileSync(process.argv[2])
if(data.length!==5760*2880*2)throw Error('Expected MEGT90N000EB.IMG, 5760 × 2880, big-endian')
for(let i=0;i<data.length;i+=2){
  const metres=data.readInt16BE(i)
  const h=metres<5000?(metres+8500)/18000:.75+(metres-5000)/66000
  data.writeUInt16BE(Math.round(Math.max(0,Math.min(1,h))*65535),i)
}
process.stdout.write(data)
