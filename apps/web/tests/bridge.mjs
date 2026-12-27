import test from 'node:test'
import assert from 'node:assert/strict'
import {readFileSync} from 'node:fs'
import {decodePage,encodeCommand,WorkspaceController} from '../src/bridge.ts'

globalThis.document={documentElement:{lang:'en'}}
globalThis.TOGETHER_LABELS={en:{'workspace.invalidPage':'Reopen'}}
const tasks={kind:'tasks',filter:'pending',rows:[{title:'A',notes:'',details:[],id:'a'}]}
const editor={kind:'financeEditor',type:'deposit',token:'sheet',values:{original:'1.00',notes:''}}
const host={postMessage(){throw Error('Unexpected submission')}}

test('all clients receive the checked-in build, including dependency notices',()=>{
  const read=file=>readFileSync(new URL(file,import.meta.url),'utf8')
  const document=read('../dist/TogetherWelcome.html')
  assert.ok(read('../../apple/macOS/Sources/TogetherApp/Web/TogetherWelcome.html')===document,'Rebuild with make web-bundle')
  for(const notice of ['Fabian Hiller','MIT License','Glass HQ']) assert.ok(document.includes(notice),notice)
})
test('shell and flat projection carry the same task commands',()=>{
  const shell={current:'Plans',sections:[{value:'Plans',label:'Plans'}]}
  for(const data of [{content:tasks,shell},{...tasks,shell,token:'Plans'}]){
    const page=decodePage(JSON.stringify(data))
    for(const action of ['create','open','toggle','delete']){
      assert.deepEqual(JSON.parse(encodeCommand(page,action,'a',{action:'other',token:'stale',filter:'completed'})),
        {action,value:'a',token:'Plans',filter:'pending'})
    }
  }
})
test('unknown pages, bad projections and non-string command fields fail closed',()=>{
  for(const broken of ['{','{}','{"kind":"unknown"}',JSON.stringify({...tasks,rows:[{}]})]){
    assert.throws(()=>decodePage(broken))
    const controller=new WorkspaceController(host,{screen:broken})
    assert.equal(controller.snapshot().page.error,'Reopen')
    controller.update(JSON.stringify(tasks),'en')
    assert.equal(controller.snapshot().page.kind,'tasks')
  }
  assert.throws(()=>encodeCommand(editor,'save','',{original:0.1}))
})
test('same sheet restores draft and per-currency values without a write',()=>{
  const saved={...editor,values:{original:'1.20',notes:'  周末  '},quotes:{JPY:{original:'234'}}}
  for(const [delta,restore] of [[{},true],[{token:'other'},false],[{kind:'editor'},false],[{type:'bill'},false]]){
    const controller=new WorkspaceController(host,{screen:JSON.stringify(editor),checkpoint:JSON.stringify({...saved,...delta})})
    assert.deepEqual(controller.snapshot().page.restored,restore?saved.values:undefined)
    assert.deepEqual(controller.snapshot().page.quotes,restore?saved.quotes:undefined)
  }
})
test('obsolete forms and obsolete filter callbacks cannot write',()=>{
  for (const [first,next] of [[editor,{...editor,token:'next'}],[tasks,{...tasks,filter:'completed'}]]){
    const controller=new WorkspaceController(host,{screen:JSON.stringify(first)})
    const send=controller.forPage(controller.snapshot().page)
    controller.update(JSON.stringify(next),'en')
    send('delete','id')
  }
})

test('a sealed projection exposes only the envelope and expires when another letter arrives',()=>{
  const cover={kind:'sealedGift',id:'a',title:'Gift',intro:'A',open:'Open'}
  const controller=new WorkspaceController(host,{screen:JSON.stringify({...cover,text:'private',photo:'private'})})
  assert.deepEqual(controller.snapshot().page,cover)
  const open=controller.forPage(controller.snapshot().page)
  controller.update(JSON.stringify({...cover,id:'b'}),'en')
  open('open','a')
  assert.throws(()=>decodePage(JSON.stringify({...cover,id:''})))
})
test('a malformed quote or missing session cannot partially restore a draft',()=>{
  for (const saved of [{...editor,quotes:{JPY:{amount:4}}},{...editor,token:undefined}]){
    const controller=new WorkspaceController(host,{screen:JSON.stringify({...editor,token:saved.token}),checkpoint:JSON.stringify(saved)})
    assert.equal(controller.snapshot().page.restored,undefined)
  }
})
