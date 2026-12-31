// Local synthetic requests only. Host parses the labels and dates; both guests
// map raw page boundaries and aggregate exact-value evidence.
import {readFileSync} from 'node:fs'
import assert from 'node:assert/strict'
const {D} = process.env
const {requests, expected, timed} = JSON.parse(readFileSync(0, 'utf8'))
const wasm = new WebAssembly.Module(readFileSync(D+'/lab.wasm'))
assert.deepEqual(WebAssembly.Module.imports(wasm), [])
const moon = new WebAssembly.Instance(wasm).exports
const words = new Uint16Array(moon.memory.buffer,4096,131072)
const marks = new Uint32Array(moon.memory.buffer,266240,131072)
const bend = (await import(D+'/Evidence.mjs')).default
const page = (await import(D+'/Page.mjs')).default.page
const keys = ['title','meetingDate','revision']
const labels = new Map([['Title',0],['件名',0],['日付',1],['Date',1],['Revision',2],['版',2]])
const space = /[\t \u00a0\u1680\u2000-\u200b\u202f\u205f\u3000]/u
const stateMask = 262143

function units(t) {
  const a = new Uint16Array(t.length)
  for (let i=0;i<t.length;++i) a[i]=t.charCodeAt(i)
  return a
}
function list(a) {
  let xs=bend.empty()
  for (let i=a.length-1;i>=0;--i) xs=bend.push(a[i],xs)
  return xs
}
function index(a, backend) {
  if (a.length > words.length) return null
  if (backend === 'wasm') {
    words.set(a)
    const state = moon.page(a.length)
    return state === 131075 ? null : marks.subarray(0,a.length)
  }
  // Read the reversed list produced by this pinned Bend2 JS backend.
  let xs = page(list(a),0,bend.empty())
  const arr = new Uint32Array(a.length)
  for (let i=a.length-1;i>=0;--i) {
    if (xs.$ !== 'Con') throw Error('Bend2 list ABI')
    arr[i] = xs.head
    xs = xs.tail
  }
  if (xs.$ !== 'Nil') throw Error('Bend2 tail')
  return (arr.at(-1) & 1) ? null : arr
}
function validDate(v) {
  if (v.length !== 10 || !/^[0-9]{4}-[0-9]{2}-[0-9]{2}$/u.test(v)) return false
  if (v > '1582-10-04' && v < '1582-10-15') return false
  const [y,m,d] = v.split('-').map(Number)
  const leap = y%4 === 0 && (y<1582 || y%100 !== 0 || y%400 === 0)
  return d>=1 && d<=[0,31,leap?29:28,31,30,31,30,31,31,30,31,30,31][m]
}
function position(map, offset) {
  const state = offset === 0 ? 0 : map[offset-1] & stateMask
  if (state & 1) throw Error('split surrogate')
  return state/2
}

function extract(input, backend) {
  const {pages,sourceRef,pageBudget} = input
  if (!(pageBudget>=1 && pageBudget<=64)) return 'invalid'
  if (pages.length>64) return 'limit'
  if (pages.some(p=>p.page<1 || p.page>10000 || Array.from(p.text).length>65536)) return 'invalid'
  if (pages.length>pageBudget) return 'limit'
  if (new Set(pages.map(p=>p.page)).size!==pages.length) return 'invalid'
  const rows = keys.map(()=>[]), seen = keys.map(()=>new Map())
  for (const {page,text} of pages.sort((a,b)=>a.page-b.page)) {
    const a = index(units(text), backend)
    if (!a) return 'invalid'
    let start=0, colon=-1
    for (let i=0;i<=a.length;++i) {
      if (i<a.length && !(a[i]&262144)) {
        if (colon<0 && (a[i]&524288)) colon=i
        continue
      }
      if (colon>=0) {
        let l=start, r=colon
        while (l<r && space.test(text[l])) ++l
        while (r>l && space.test(text[r-1])) --r
        const k=labels.get(text.slice(l,r))
        if (k!==undefined) {
          l=colon+1; r=i
          while (l<r && space.test(text[l])) ++l
          while (r>l && space.test(text[r-1])) --r
          const value=text.slice(l,r), s=position(a,l), e=position(a,r)
          if (e===s || e-s>256 || (k===1 && !validDate(value))) rows[k].push(1)
          else {
            if (!seen[k].has(value)) seen[k].set(value,{
              id:seen[k].size+2, item:{field:keys[k],value,page,start:s,end:e}
            })
            rows[k].push(seen[k].get(value).id)
          }
        }
      }
      start=i+1
      colon=-1
    }
  }
  const fields=[], gaps=[]
  for (const [k,events] of rows.entries()) {
    if (events.length>words.length) throw Error('lab event limit')
    if (backend==='wasm') words.set(events)
    const state = backend==='wasm' ? moon.decisions(events.length) : bend.decisions(list(events),0)
    if (state===4) fields.push(seen[k].values().next().value.item)
    else gaps.push({field:keys[k],reason:state===2?'conflict':state===0?'missing':'unreadable'})
  }
  const status = fields.length===0?'abstain':gaps.length?'partial':'complete'
  return {status,sourceRef,fields,gaps}
}

const report = {}
for (const backend of ['wasm','bend']) {
  let fields=0, conflicts=0, errors=0
  for (const [name,raw] of Object.entries(requests)) {
    const doc = JSON.parse(raw).input
    const res = extract(doc,backend)
    assert.deepEqual(res,expected[name],backend+' '+name)
    if (typeof res==='string') { ++errors; continue }
    for (const f of res.fields) {
      const t=doc.pages.find(p=>p.page===f.page).text
      assert.equal(Array.from(t).slice(f.start,f.end).join(''),f.value)
      ++fields
    }
    conflicts += res.gaps.filter(g=>g.reason==='conflict').length
  }
  for (const raw of [[0xd800],[0xdc00],[0xd800,10],[0xdc00,0xd800],new Uint16Array(65537)])
    assert.equal(index(raw,backend),null)
  assert.throws(()=>position(index(units('📅'),backend),1),/split surrogate/)
  const samples = {}
  for (const name of timed) {
    const raw=requests[name], text=JSON.parse(raw).input.pages[0].text
    const a=units(text), original=Array.from(text).length
    const lib=backend==='wasm'?moon:bend
    const ops = {
      units: ()=>units(text),
      per_unit: ()=>{
        let s=0
        for (const u of a) s=lib.advance(s,u)
        return s
      },
      map: ()=>index(a,backend),
      response: ()=>JSON.stringify(extract(JSON.parse(raw).input,backend)),
    }
    const keys=Object.keys(ops)
    const times=Object.fromEntries(keys.map(k=>[k,[]]))
    for (let i=0;i<33;++i) for (let j=0;j<keys.length;++j) {
      const k=keys[(i+j)%keys.length]
      const t=process.hrtime.bigint()
      const v=ops[k]()
      const elapsed=Number(process.hrtime.bigint()-t)
      if (k==='units') assert.deepEqual(v,a)
      if (k==='per_unit') assert.equal(v,original*2)
      if (k==='map') assert.equal(position(v,text.length),original)
      if (k==='response') assert.deepEqual(JSON.parse(v),expected[name])
      if (i>=3) times[k].push(elapsed)
    }
    samples[name]=times
  }
  report[backend]={fields,conflicts,errors,samples}
}
console.log(JSON.stringify(report))
