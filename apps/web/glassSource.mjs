// Offline check. During an upstream refresh, compare the new registry and review
// the three small host patches before recording a new lock.
import {readFileSync,writeFileSync,readdirSync} from 'node:fs'
import {createHash} from 'node:crypto'
import {strict as assert} from 'node:assert'
import {structuredPatch,applyPatch,reversePatch} from 'diff'

const base='src/components/liquid-glass/'
const lock='liquid-glass.lock.json'
const read=p=>readFileSync(p,'utf8')
const hash=data=>createHash('sha256').update(data).digest('hex')
const sources=readdirSync(base,{recursive:true}).filter(p=>/\.tsx?$/.test(p)).sort()
const allowed=new Set(['glass-select.tsx','glass-slide-to-confirm.tsx','glass-tab-bar.tsx'])
const [registry,expected]=process.argv.slice(2)
if(registry){
  const raw=read(registry)
  assert.equal(hash(raw),expected,'Registry SHA-256 mismatch')
  const upstream=new Map(JSON.parse(raw).files.map(f=>[f.path,f.content]))
  const files={}
  assert.equal(upstream.size,sources.length)
  for(const name of sources){
    const original=upstream.get(base+name)?.trimEnd()+'\n'
    assert.ok(upstream.has(base+name),name)
    const current=read(base+name).trimEnd()+'\n'
    const entry=files[name]={sha256:hash(original)}
    if(original!==current){
      assert.ok(allowed.has(name),'Unexpected vendor change: '+name)
      entry.patch=structuredPatch(name,name,original,current,'','',{context:2})
    }
  }
  writeFileSync(lock,JSON.stringify({registrySHA256:expected,files},null,2)+'\n')
}
const {files}=JSON.parse(read(lock))
assert.deepEqual(Object.keys(files),sources,'Unexpected Liquid Glass source set')
for(const name of sources){
  const {sha256,patch}=files[name]
  const current=read(base+name).trimEnd()+'\n'
  if(patch)assert.ok(allowed.has(name),name)
  const original=patch ? applyPatch(current,reversePatch(patch)) : current
  assert.ok(original && hash(original)===sha256,'Unexpected Liquid Glass change: '+name)
  if(patch)assert.ok(applyPatch(original,patch)===current,'Patch does not reproduce '+name)
}
console.log('Verified '+sources.length+' Liquid Glass sources and local patches')
