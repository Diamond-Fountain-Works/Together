import {test} from 'node:test'
import assert from 'node:assert/strict'
import {chromium} from 'playwright-core'

const sections=['Home','Plans','Wishes','Finances','Connection','Settings'].map((value,i)=>({
  value,label:['首页','共同计划','愿望','共同财务','连接','设置'][i]
}))
const people=[{name:'林夕',role:'girlfriend'},{name:'沈舟',role:'boyfriend'}]
const home={kind:'home',people,state:'已连接',online:true,upcoming:[],counts:{pending:3,upcoming:1,wishes:2}}
const shell=current=>({current,sections,label:'导航',title:current==='Home'?'Together':sections.find(s=>s.value===current).label,
  gift:'发送礼物',gifts:'礼物记录',changes:'变更记录'})
const ledger={kind:'finance',tab:'reserves',create:true,rows:[{id:'entry',action:'open',title:'林夕',detail:'2026-12-21',amount:'¥2,000.00',menu:[]}],
  categories:[],cycles:[],spending:[],statistics:[{label:'账面余额',amount:'¥1,620.50'},{label:'已核对余额',amount:'¥1,720.50'}],
  filters:[{action:'period',label:'周期',value:'all',options:[{value:'all',label:'全部'},{value:'me',label:'个人周期'}]}],
  reminders:[{id:'notice',kind:'review',title:'昨天这笔周期账单，看起来对吗？',detail:'电费'}],reviewLabel:'核对',dismissLabel:'忽略'}
const connection={kind:'connection',state:'本地',canCancelVerification:false,showPath:true,canRetryConnection:true,paired:false,canJoin:true,offline:false,offlineLabel:'离线工作',
  codeLabel:'输入邀请',joinLabel:'加入',createLabel:'创建邀请',pasteLabel:'粘贴邀请',transfers:[]}
const account={kind:'account',people,deviceName:'Pixel',identity:[{label:'设备指纹',value:'ABCDEF'.repeat(10)}],
  profile:'编辑资料',version:'Together',language:'zh-CN',languageLabel:'语言',languages:[{tag:'en',label:'英语'},{tag:'zh-CN',label:'中文'}]}

async function open(t, motion=false){
  const browser=await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
  t.after(()=>browser.close())
  const p=await browser.newPage({viewport:{width:320,height:568},reducedMotion:motion?'no-preference':'reduce',hasTouch:true})
  const errors=[]
  p.on('pageerror',e=>errors.push(e.message))
  t.after(()=>assert.deepEqual(errors,[]))
  p.setDefaultTimeout(10000)
  await p.addInitScript(data=>{
    window.commands=[]
    window.TogetherAndroid={initial:()=>JSON.stringify({lang:'zh-Hans',screen:JSON.stringify(data)}),
      postMessage:raw=>window.commands.push(JSON.parse(raw))}
    const get=HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext=function(k,...args){return k==='webgl2'?null:get.call(this,k,...args)}
  },{...home,shell:shell('Home'),token:'Home'})
  await p.goto(new URL('../dist/TogetherWelcome.html',import.meta.url).href)
  const show=(screen,key)=>p.evaluate(data=>window.togetherUpdate(JSON.stringify(data),'zh-Hans'),key?{...screen,shell:shell(key),token:key}:screen)
  const capture=async name=>{
    await p.evaluate(()=>document.fonts.ready)
    assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
    if(process.env.TOGETHER_PREVIEW)await p.screenshot({path:process.env.TOGETHER_PREVIEW+'/'+name+'.png'})
  }
  const last=()=>p.evaluate(()=>window.commands.at(-1))
  const id=s=>p.locator('[id="'+s+'"]')
  return {p,show,capture,last,id}
}

test('Navigation moves between four compact tabs and six sidebar links without duplicates',async t=>{
  const {p,show,capture,last,id}=await open(t)
  await id('nav.home').waitFor()
  assert.equal(await p.getByRole('tablist').getByRole('tab').count(),4)
  assert.equal(await p.getByRole('link').count(),2)
  assert.equal(await id('settings.language').count(),0)
  for(const link of await p.getByRole('link').or(p.getByRole('tab')).all()){
    const rect=await link.boundingBox()
    assert.ok(rect.width>=44 && rect.height>=44)
  }
  await capture('安卓首页')
  await show({...home,people:[{name:'和'}]},'Home')
  await id('home.connect').tap()
  assert.deepEqual(await last(),{action:'navigate',value:'Connection',token:'Home'})
  assert.equal(await p.locator('.home-view .avatar svg').count(),1)
  assert.equal(await p.getByText('和',{exact:true}).count(),1)
  await id('nav.finances').tap()
  assert.deepEqual(await last(),{action:'navigate',value:'Finances',token:'Home'})
  await show(ledger,'Finances')
  assert.equal(await p.getByRole('tab').count(),4)
  assert.equal(await p.getByRole('link').count(),0)
  await id('app.actions').tap()
  await id('nav.connection').tap()
  assert.equal((await last()).value,'Connection')
  await p.getByRole('menu').waitFor({state:'hidden'})
  await id('finance.new').tap()
  assert.deepEqual(await last(),{action:'create',value:'reserves',token:'Finances'})
  await p.getByText('¥2,000.00').tap()
  assert.equal((await last()).value,'entry')
  await p.locator('.reminders summary').tap()
  await p.getByText('核对',{exact:true}).tap()
  assert.deepEqual(await last(),{action:'review',value:'notice',token:'Finances'})
  assert.equal(await p.getByRole('combobox').count(),0)
  await id('finance.filters').tap()
  await p.getByRole('combobox').click()
  await p.getByRole('option',{name:'个人周期'}).click()
  assert.equal((await last()).action,'period')
  await p.getByRole('option',{name:'个人周期'}).waitFor({state:'hidden'})
  await show({...ledger,filters:[{...ledger.filters[0],value:'me'}]},'Finances')
  await id('finance.filters').tap()
  assert.match(await id('finance.filters').innerText(),/个人周期/)
  await p.evaluate(()=>window.scrollTo(0,0))
  await capture('安卓共同财务')
  await id('app.actions').click()
  await id('finance.settings').click()
  assert.equal((await last()).action,'settings')
  await show(account,'Settings')
  await id('settings.language').click()
  await id('language.en').click()
  assert.deepEqual(await last(),{action:'language',value:'en',token:'Settings'})
  await p.setViewportSize({width:900,height:650})
  await p.waitForFunction(()=>document.querySelectorAll('nav a').length===6)
  assert.equal(await p.locator('[aria-current=page]').count(),1)
  await capture('安卓平板设置')
})

test('Connection binds verification to the peer and requires confirmation to revoke',async t=>{
  const {p,show,capture,last,id}=await open(t)
  await show(connection,'Connection')
  await id('partner.codeInput').fill('TEST-ONLY')
  await id('partner.join').click()
  assert.equal((await last()).value,'TEST-ONLY')
  await p.getByRole('switch').click()
  assert.equal((await last()).action,'offline')
  const verify={...connection,verification:'123456',fingerprint:'SYNTHETIC-A',name:'小林',canVerify:true}
  await show(verify,'Connection')
  await p.getByRole('checkbox').click()
  await id('pairing.confirm').click()
  assert.equal((await last()).fingerprint,'SYNTHETIC-A')
  await show({...verify,fingerprint:'SYNTHETIC-B'},'Connection')
  await p.getByText('SYNTHETIC-B').waitFor()
  assert.ok(await id('pairing.confirm').isDisabled())
  await capture('安卓连接核对')
  await show({...connection,paired:true,devices:[{name:'备用机',fingerprint:'TEST-123',revoke:true,id:'x'}],
    devicesTitle:'设备',revoke:'撤销授权',confirmRevoke:'撤销此设备的访问权限？'},'Connection')
  assert.equal(await p.locator('.devices button').isVisible(),false)
  await p.locator('.devices summary').click()
  for(const accept of [false,true]){
    await p.locator('.devices button').click()
    const dialog=p.getByRole('alertdialog')
    assert.match(await dialog.innerText(),/TEST-123/)
    await dialog.getByRole('button').nth(+accept).click()
    await dialog.waitFor({state:'hidden'})
    assert.equal((await last()).action,accept?'revoke':'verify')
  }
  assert.equal((await last()).fingerprint,'TEST-123')
})

test('Profile keeps name across avatar updates and prevents premature submission',async t=>{
  const {p,show,last,id}=await open(t)
  const editor={kind:'settings',token:'profile',profileOnly:true,initial:true,people:[{name:'',role:'boyfriend'}]}
  await show(editor)
  const save=id('settings.saveProfile')
  await save.waitFor()
  assert.ok(await save.isDisabled())
  assert.equal(await id('sheet.cancel').count(),0)
  await id('settings.displayName').fill('  林夕 🌙')
  await show({...editor,importing:true})
  await p.locator('progress').waitFor()
  assert.ok(await save.isDisabled())
  await show({...editor,canRemove:true})
  await save.click()
  assert.deepEqual(await last(),{action:'save',value:'  林夕 🌙',role:'boyfriend',token:'profile'})
})

test('Apple envelope preserves the route, one search and one finance menu in both orientations',async t=>{
  const {p,show,capture,last,id}=await open(t)
  await show({shell:shell('Home'),content:home})
  await id('nav.plans').tap()
  assert.deepEqual(await last(),{action:'navigate',value:'Plans',token:'Home'})
  await show({shell:{...shell('Finances'),devices:'设备管理'},content:{...ledger,desktop:true,
    tab:'expenses',search:'',filters:[],events:[]}})
  await id('finance.filters').tap()
  await p.locator('.facets input').fill('咖啡')
  assert.equal(await p.locator('.facets').count(),1)
  assert.equal((await last()).value,'咖啡')
  await id('nav.home').tap()
  assert.equal((await last()).value,'Home')
  await p.setViewportSize({width:568,height:320})
  await p.emulateMedia({colorScheme:'dark'})
  await id('app.actions').tap()
  await id('finance.changes').click()
  assert.equal((await last()).action,'changes')
  await p.getByRole('menu').waitFor({state:'hidden'})
  await capture('横屏账本')
})

test('History confines Escape to the dialog, preserves the gift and selects only the requested row',async t=>{
  const {p,show,capture,last,id}=await open(t)
  const row={id:'mine',title:'林夕',date:'12月26日 12:30',status:'已送达',remove:'删除'}
  await show({kind:'giftHistory',token:'history',title:'爱意历史',remove:'删除',open:'查看',
    rows:[{id:'sealed',title:'沈舟',date:'12月26日 12:34',status:'尚未打开'},row]})
  await id('gift.history.open.sealed').click()
  assert.deepEqual(await last(),{action:'open',value:'sealed',token:'history'})
  await capture('爱意历史')
  const remove=p.getByRole('button',{name:'删除'})
  const dialog=p.getByRole('alertdialog')
  await remove.click()
  await dialog.waitFor()
  await p.keyboard.press('Escape')
  await dialog.waitFor({state:'hidden'})
  assert.equal((await last()).action,'open')
  await remove.click()
  await dialog.getByRole('button',{name:'删除'}).click()
  await dialog.waitFor({state:'hidden'})
  assert.deepEqual(await last(),{action:'delete',value:'mine',token:'history'})
  await id('gift.history.close').tap()
  assert.equal((await last()).action,'close')
})

test('Change review disables unavailable commands, switches domains and pages',async t=>{
  const {p,show,capture,last,id}=await open(t)
  const data={kind:'changes',token:'log',title:'变更记录',filterLabel:'范围',domain:'all',offset:0,more:true,
    options:[{label:'全部',value:'all'},{label:'共同计划',value:'task'}],review:'标记已查看',open:'查看',
    newer:'上一页',older:'下一页',rows:[{id:'one',title:'沈舟',date:'12月26日 12:30',detail:'共同计划 · 已修改',
    fields:[{label:'标题',before:'看展',after:'周日去看展'}]}]}
  await show({...data,loading:true})
  await p.locator('progress').waitFor()
  assert.ok(await id('changes.review').isDisabled())
  await show(data)
  await id('changes.open.one').tap()
  assert.equal((await last()).value,'one')
  await capture('变更记录')
  await p.getByRole('combobox').click()
  await p.getByRole('option',{name:'共同计划'}).click()
  assert.equal((await last()).value,'task')
  await p.getByRole('option').first().waitFor({state:'hidden'})
  await p.getByText('下一页').click()
  assert.equal((await last()).action,'older')
  await show({...data,offset:1,more:false})
  await p.getByText('上一页').click()
  assert.equal((await last()).action,'newer')
  await id('changes.review').tap()
  assert.equal((await last()).action,'review')
  await show({...data,reviewed:true})
  await p.waitForFunction(()=>document.getElementById('changes.review').disabled)
  await id('changes.close').tap()
  assert.equal((await last()).action,'close')
})

test('Setup keeps composed characters and avatar state, and separates skip from pairing',async t=>{
  const {p,show,capture,last,id}=await open(t)
  const profile={kind:'setupProfile',name:'',title:'个人资料',guidance:'选择头像'}
  await show(profile)
  const input=id('setup.name'), next=id('setup.next')
  await input.waitFor()
  assert.ok(await next.isDisabled())
  await input.fill('雨'.repeat(81))
  assert.ok(await next.isDisabled())
  await input.fill('雨'.repeat(79)+'👨‍👩‍👧')
  assert.ok(await next.isEnabled())
  await input.fill('沈舟')
  await id('setup.avatar').click()
  assert.equal((await last()).action,'avatar')
  await show({...profile,importing:true})
  await p.locator('progress').waitFor()
  assert.ok(await next.isDisabled())
  await show({...profile,canCrop:true})
  await id('setup.crop').tap()
  assert.equal((await last()).action,'crop')
  assert.equal(await input.inputValue(),'沈舟')
  await capture('首次资料')
  await next.tap()
  assert.deepEqual(await last(),{action:'continue',value:'沈舟'})
  await show({kind:'setupConnection',paired:false,connection:{...connection,android:false}})
  await p.locator('details summary').tap()
  await id('partner.codeInput').fill('TEST')
  await id('partner.join').tap()
  assert.equal((await last()).action,'join')
  await id('setup.back').tap()
  assert.equal((await last()).action,'back')
  await next.tap()
  assert.equal((await last()).action,'continue')
})

test('A sealed gift never renders content and binds each action to the current envelope',async t=>{
  const {p,show,capture,last,id}=await open(t)
  const sealed={kind:'sealedGift',title:'一份心意',intro:'沈舟',id:'first',open:'拆开',textContent:'private-sentinel'}
  await show(sealed)
  await id('gift.open').waitFor()
  assert.equal(await p.getByText('private-sentinel').count(),0)
  await capture('礼物封面')
  await p.keyboard.press('Escape')
  assert.deepEqual(await last(),{action:'close',value:'first'})
  await show({...sealed,id:'next',intro:'林夕'})
  await p.getByText('林夕').waitFor()
  const slider=p.getByRole('slider',{name:'滑动打开'})
  await p.locator('.slide [data-glass-value]').tap()
  assert.deepEqual(await last(),{action:'close',value:'first'})
  await slider.press('End')
  await p.waitForFunction(()=>window.commands.length===2)
  assert.deepEqual(await last(),{action:'open',value:'next'})
  await p.setViewportSize({width:568,height:320})
  await show({...sealed,id:'last'})
  await slider.waitFor()
  const box=await p.locator('.slide [data-glass-value]').boundingBox()
  assert.ok(box.y>=0 && box.y+box.height<=320)
  await capture('礼物横屏')
  await id('gift.close').tap()
  assert.deepEqual(await last(),{action:'close',value:'last'})
})

test('Home keeps a single pending destination and direct task links at large text sizes',async t=>{
  const {p,show,last,id}=await open(t)
  const data={...home,people:[{name:'林夕 · Summer'},{name:'沈舟'}],
    upcoming:[{id:'walk',title:'一起去河边散步',date:'12 月 27 日'}]}
  await show(data,'Home')
  await p.addStyleTag({content:'html{font-size:20px}'})
  assert.equal(await id('home.upcoming').count(),0)
  assert.equal(await p.locator('.metrics section').count(),2)
  await id('home.pending').press('Enter')
  assert.equal((await last()).action,'pending')
  await id('home.task.open.walk').tap()
  assert.deepEqual(await last(),{action:'task',value:'walk',token:'Home'})
  await id('home.wishes').tap()
  assert.equal((await last()).action,'wishes')
  const english={...ledger,shell:{...shell('Finances'),title:'Our Finances'},token:'Finances'}
  await p.evaluate(value=>window.togetherUpdate(JSON.stringify(value),'en'),english)
  await id('finance.new').waitFor()
  assert.ok(await p.locator('.app-toolbar h2').evaluate(el=>
    el.offsetHeight<=2*parseFloat(getComputedStyle(el).lineHeight)+1))
  assert.equal(await id('finance.new').getAttribute('aria-label'),'Add Deposit')
  assert.ok(await p.evaluate(()=>document.documentElement.scrollWidth<=innerWidth))
  await id('app.actions').press('Enter')
  await id('nav.settings').waitFor()
  await p.keyboard.press('Escape')
  await p.getByRole('menu').waitFor({state:'hidden'})
  assert.equal((await last()).action,'wishes')
  await p.waitForFunction(()=>document.activeElement.id==='app.actions')
})


test('Gift slide cancels cleanly, shows a heart and ripple, then opens the current gift once', async t=>{
  const {p,show,capture}=await open(t,true)
  const gift={kind:'sealedGift',title:'一份心意',intro:'林夕',id:'old',open:'拆开'}
  await show(gift)
  const slider=p.getByRole('slider')
  await slider.waitFor()
  const {x,y,width,height}=await p.locator('.slide [data-glass-value]').boundingBox()
  const drag=async fraction=>{
    await p.mouse.move(x+height/2,y+height/2)
    await p.mouse.down()
    await p.mouse.move(x+height/2+(width-height)*fraction,y+height/2,{steps:14})
    await p.mouse.up()
  }
  await drag(.3)
  await p.waitForFunction(()=>document.querySelector('.slide [data-glass-value]').dataset.glassValue==='0')
  assert.deepEqual(await p.evaluate(()=>window.commands),[])
  await drag(1)
  await p.waitForFunction(()=>document.querySelector('.slide [data-glass-value]').dataset.state==='success')
  await show({...gift,id:'current',intro:'沈舟'})
  await p.getByText('沈舟').waitFor()
  await drag(1)
  await p.waitForFunction(()=>Number(getComputedStyle(document.querySelector('[data-glass-slide=check]')).opacity)>.75)
  await capture('礼物桃心')
  await p.locator('.slide.revealing').waitFor()
  assert.deepEqual(await p.evaluate(()=>window.commands),[])
  await capture('礼物涟漪')
  await p.waitForFunction(()=>window.commands.length)
  await slider.press('End')
  assert.deepEqual(await p.evaluate(()=>window.commands),[{action:'open',value:'current'}])
})

test('A coalesced final move uses the release position and never commits a cancelled pointer',async t=>{
  const {p,show}=await open(t)
  await show({kind:'sealedGift',title:'礼物',intro:'林夕',id:'current',open:'拆开'})
  const slider=p.locator('.slide [data-glass-value]')
  const swipe=type=>slider.evaluate((el,type)=>{
    const r=el.getBoundingClientRect()
    const fire=(event,x)=>el.dispatchEvent(new PointerEvent(event,{pointerId:42,clientX:x,clientY:r.y+r.height/2,bubbles:true}))
    fire('pointerdown',r.left+r.height/2)
    fire('pointermove',r.left+r.width*.4)
    fire(type,r.right-r.height/2)
  },type)
  await swipe('pointercancel')
  assert.deepEqual(await p.evaluate(()=>window.commands),[])
  await swipe('pointerup')
  await p.waitForFunction(()=>window.commands.length===1,null,{timeout:2500})
  assert.deepEqual(await p.evaluate(()=>window.commands),[{action:'open',value:'current'}])
})

test('Home and Plans keep their last action above the dock on compact screens',async t=>{
  const {p,show,id,capture,last}=await open(t)
  const plans={kind:'tasks',create:true,filter:'pending',search:'',rows:[
    {id:'walk',title:'沿江散步',notes:'在老码头见',details:['今天 18:30']},
    {id:'market',title:'去逛周末市集',notes:'',details:['周六 10:00']},
    {id:'trip',title:'选好下次出行的日期',notes:'',details:[]}
  ]}
  const shared={...home,upcoming:[{id:'walk',title:plans.rows[0].title,date:'今天 18:30'}],
    recent:{title:'一起看日落',date:'12 月 24 日',amount:1}}
  for(const colorScheme of ['light','dark']){
    await p.emulateMedia({colorScheme})
    await p.setViewportSize({width:375,height:667})
    await show(shared,'Home')
    await id('home.task.open.walk').waitFor()
    await capture('双人首页-'+colorScheme)
    await show(plans,'Plans')
    await id('task.open.trip').waitFor()
    await capture('共同计划-'+colorScheme)
    await p.setViewportSize({width:1100,height:760})
    await p.locator('nav [id="nav.settings"]').waitFor()
    await capture('桌面计划-'+colorScheme)
  }
  await p.setViewportSize({width:320,height:568})
  await p.addStyleTag({content:'html{font-size:20px}'})
  for(const [page,key,target,action] of [[shared,'Home','home.wishes','wishes'],[plans,'Plans','task.open.trip','open']]){
    await show(page,key)
    await id(target).waitFor()
    if(key==='Home') assert.ok(await p.locator('.wordmark').evaluate(el=>
      el.scrollWidth<=el.clientWidth && el.offsetHeight<=parseFloat(getComputedStyle(el).lineHeight)+1))
    await p.evaluate(()=>window.scrollTo(0,document.body.scrollHeight))
    const dock=await p.getByRole('tablist').boundingBox()
    const box=await id(target).boundingBox()
    assert.ok(box.height>=44 && box.y+box.height<=dock.y)
    await id(target).tap()
    assert.equal((await last()).action,action)
  }
})

test('Dark menus and ledger options stay legible without the glass renderer',async t=>{
  const {p,show,id}=await open(t)
  await p.emulateMedia({colorScheme:'dark'})
  const contrast=async item=>{
    const ratio=await item.evaluate(el=>{
      const canvas=document.createElement('canvas').getContext('2d')
      const luminance=color=>{
        canvas.fillStyle=color
        canvas.fillRect(0,0,1,1)
        const [r,g,b]=canvas.getImageData(0,0,1,1).data
        const linear=x=>x<=10?x/3294.6:((x/255+.055)/1.055)**2.4
        return .2126*linear(r)+.7152*linear(g)+.0722*linear(b)
      }
      const bg=luminance(getComputedStyle(el.closest('[data-glass-popup]')).backgroundColor)
      return (luminance(getComputedStyle(el).color)+.05)/(bg+.05)
    })
    assert.ok(ratio>=4.5,'Dark popup contrast '+ratio.toFixed(2))
  }
  await id('app.actions').tap()
  await contrast(p.getByRole('menuitem').first())
  await p.keyboard.press('Escape')
  await p.getByRole('menu').waitFor({state:'hidden'})
  await show(ledger,'Finances')
  await id('finance.filters').tap()
  await p.getByRole('combobox').tap()
  await contrast(p.getByRole('option').last())
})
