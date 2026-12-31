// Independent finite checks of compiled functions. No timing or Lean proof depends on these.
import {readFileSync, writeFileSync} from 'node:fs'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
import {fileURLToPath} from 'node:url'
const read = p => readFileSync(p)
const hash = p => createHash('sha256').update(read(p)).digest('hex')
const {D, R, VERIFY_LOGS} = process.env
const report = JSON.parse(read(R+'/evidence.json'))
for (const file of ['bend.mjs','lab.wasm']) assert.equal(hash(D+'/'+file),report.artifacts[file][1])
const bend = (await import(D+'/bend.mjs')).default
const moon = new WebAssembly.Instance(new WebAssembly.Module(read(D+'/lab.wasm'))).exports
const buf = new Uint16Array(moon.memory.buffer,4096,131072)
const counts = { sequences:0, transitions:0, endpoints:0 }
function compare(op, words, expected) {
  buf.set(words)
  assert.equal(moon[op](words.length), expected)
  let xs = bend.empty()
  for (let i=words.length-1;i>=0;--i) xs = bend.push(words[i], xs)
  assert.equal(bend[op](xs, 0), expected)
}
function visit(es) {
  const distinct = new Set(es.filter(x => x >= 2))
  const identity = distinct.size ? distinct.values().next().value : 0
  compare('decisions', es, distinct.size >= 2 ? 2 : identity*2 + Number(es.includes(1)))
  ++counts.sequences
  if (es.length < 6) for (const x of [0,1,2,3,65535]) visit([...es, x])
}
visit([])
for (const s of [0,1,131070,131071,131072,131075]) {
  for (let u=0;u<65536;++u) {
    const kind = u >>> 10
    const expected = s >= 131072 ? 131075 :
      s % 2 ? (kind === 55 ? s+1 : 131075) :
      kind === 54 ? s+1 : kind === 55 ? 131075 : s+2
    assert.equal(moon.advance(s,u),expected)
    assert.equal(bend.advance(s,u),expected)
    ++counts.transitions
  }
}
const full = Uint16Array.from({length:131072}, (_,i) => i%2 ? 0xdfff : 0xdbff)
for (const [words,expected] of [[full,131072],[full.subarray(0,131071),131075],
                               [new Uint16Array(65536),131072],[new Uint16Array(65537),131075]]) {
  compare('positions',words,expected)
  ++counts.endpoints
}
const axioms = read(VERIFY_LOGS+'/packed.log').toString()
assert.equal(axioms.split('depends on axioms').length,4)
assert.doesNotMatch(axioms,/sorryAx|error/)
const proof = fileURLToPath(new URL('Packed.lean',import.meta.url))
const result = {counts, axioms, evidence:hash(R+'/evidence.json'),
  proof:hash(proof), driver:hash(fileURLToPath(import.meta.url))}
writeFileSync(R+'/checked.json',JSON.stringify(result)+'\n',{flag:'wx'})
console.log(result,hash(R+'/checked.json'))
