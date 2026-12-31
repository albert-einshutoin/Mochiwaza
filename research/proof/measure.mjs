// The same uint16 stream goes to both backends. Only the host understands labels and dates.
import { readFileSync } from 'node:fs'
import assert from 'node:assert/strict'
const now = process.hrtime.bigint
const ns = t => Number(now() - t)
const dir = process.env.D
const input = JSON.parse(readFileSync(0, 'utf8'))
let t = now()
const binary = readFileSync(dir + '/lab.wasm')
const read = ns(t)
t = now()
const mod = new WebAssembly.Module(binary)
const compile = ns(t)
assert.deepEqual(WebAssembly.Module.imports(mod), [])
t = now()
const moon = new WebAssembly.Instance(mod).exports
const instantiate = ns(t)
const buf = new Uint16Array(moon.memory.buffer, 4096, 131072)
t = now()
const bend = (await import(dir + '/bend.mjs')).default
const loadBend = ns(t)
const initialization_ns = { read, compile, instantiate, loadBend }
const invalid = 131075

function units(text) {
  const a = new Uint16Array(text.length)
  for (let i=0; i<a.length; ++i) a[i] = text.charCodeAt(i)
  return a
}
function list(a) {
  let xs = bend.empty()
  for (let i=a.length-1; i>=0; --i) xs = bend.push(a[i], xs)
  return xs
}
function both(mode, a) {
  assert.ok(a.length <= buf.length)
  buf.set(a)
  const m = moon[mode](a.length)
  assert.equal(bend[mode](list(a), 0), m)
  return m
}
const counts = { documents: 0, pages: 0, fields: 0, gaps: 0, conflict: 0, decisions: 0, events: 0 }
const keys = ['title', 'meetingDate', 'revision']
for (const {pages, rows, expected, sourceRef} of Object.values(input)) {
  const raw = pages.map(p => units(p.text))
  for (let i=0; i<pages.length; ++i) {
    assert.equal(both('positions', raw[i]), 2*Array.from(pages[i].text).length)
    ++counts.pages
  }
  const fields = [], gaps = []
  for (const [k, items] of rows.entries()) {
    const field = keys[k]
    const state = both('decisions', Uint16Array.from(items, item => item[0]))
    ++counts.decisions
    counts.events += items.length
    if (state === 0 || state === 2 || state % 2) {
      const reason = state === 2 ? 'conflict' : state === 0 ? 'missing' : 'unreadable'
      gaps.push({field, reason})
      if (state === 2) ++counts.conflict
      ++counts.gaps
    } else {
      const [, i, a, b] = items.find(item => item[0] === state/2)
      const start = both('positions', raw[i].subarray(0, a))/2
      const end = both('positions', raw[i].subarray(0, b))/2
      const value = pages[i].text.slice(a,b)
      assert.equal(Array.from(pages[i].text).slice(start,end).join(''), value)
      fields.push({field, page: pages[i].page, start, end, value})
      ++counts.fields
    }
  }
  const status = fields.length === 3 ? 'complete' : fields.length ? 'partial' : 'abstain'
  assert.deepEqual({sourceRef, fields, gaps, status}, expected)
  ++counts.documents
}
const malformed = [[0xd800], [0xdc00], [0xdbff,97], [0xd800,0xd801], [97,0xdfff], [0xdc00,0xd800]]
for (const v of malformed) assert.equal(both('positions', v), invalid)
assert.equal(both('positions', new Uint16Array(65537)), invalid)
assert.equal(both('positions', [0xdbff,0xdfff,13,10]), 6)
assert.equal(both('decisions', [2,3,1]), 2)
assert.equal(both('decisions', [2,1,2]), 5)
counts.invalid = malformed.length + 1
counts.extraValid = 3

// Batched mean per operation. Every return contributes to a checked sum.
function sample(f, batch, expected) {
  let sum = 0
  const t = now()
  for (let i=0; i<batch; ++i) sum += f(i)
  const elapsed = ns(t)
  assert.equal(sum, batch * expected)
  return elapsed / batch
}

function measure(a, mode, batch) {
  const step = mode === 'positions' ? 'advance' : 'combine'
  const target = both(mode, a)
  const xs = list(a)
  const loop = lib => {
    let s = 0
    for (let i=0; i<a.length; ++i) s = lib[step](s, a[i])
    return s
  }
  // The generated Bend JS loop reads the list without changing it. Reuse only for this control.
  const ops = {
    wasm_call_per_unit: () => loop(moon),
    bend_call_per_unit: () => loop(bend),
    wasm_ready: () => moon[mode](a.length),
    bend_ready: () => bend[mode](xs, 0),
    wasm_with_copy: () => { buf.set(a); return moon[mode](a.length) },
    bend_with_list: () => bend[mode](list(a), 0),
  }
  const names = Object.keys(ops)
  const samples = Object.fromEntries(names.map(k => [k, []]))
  for (let r=0; r<33; ++r) {
    for (let i=0; i<names.length; ++i) {
      const name = names[(i+r)%names.length]
      const elapsed = sample(ops[name], batch, target)
      if (r >= 3) samples[name].push(elapsed)
    }
  }
  return {length: a.length, batch, target, samples}
}
const workloads = {}
for (const [name, text, batch] of [
  ['jp', input.jp.pages[0].text, 256],
  ['short_page', input.short.pages[0].text, 16],
  ['mixed', '📅e\u0301資料\r\n'.repeat(1024), 4],
]) {
  const a = units(text)
  const row = measure(a, 'positions', batch)
  const convert = () => {
    const v = units(text)
    return v.length + v[v.length-1]
  }
  row.samples.js_units = Array.from({length:33}, () => sample(convert, batch, a.length+a[a.length-1])).slice(3)
  workloads[name] = row
}
for (const [name,n,batch] of [['pair_bad',3,512], ['tail64',64,128], ['tail1024',1024,16]]) {
  const a = new Uint16Array(n).fill(2)
  a[n-2] = 3
  a[n-1] = 1
  workloads[name] = measure(a, 'decisions', batch)
}
const p50_p95_ns = {}
for (const [key, row] of Object.entries(workloads)) {
  p50_p95_ns[key] = {}
  for (const [name,s] of Object.entries(row.samples)) {
    const sorted = [...s].sort((x,y) => x-y)
    p50_p95_ns[key][name] = [sorted[14],sorted[28]]
  }
}
console.log(JSON.stringify({counts, node:process.version, initialization_ns, workloads, p50_p95_ns}))
