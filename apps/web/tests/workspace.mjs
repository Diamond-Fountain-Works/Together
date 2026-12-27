import {test} from 'node:test'
import assert from 'node:assert/strict'
import {chromium} from 'playwright-core'

for(const mode of ['apple','android']){
  test(mode+' workspace actions',async t=>{
    const browser = await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
    t.after(()=>browser.close())
    const page = await browser.newPage({viewport: {width:320,height:568},colorScheme:mode==='apple'?'light':'dark'})
    page.setDefaultTimeout(15000)
    const errors=[]
    page.on('pageerror',e=>errors.push(e.message))
    const rows=[{id:'a',title:'周六散步',notes:'傍晚',details:['18:00'], flexible:true},
      {id:'b',title:'<img src=x onerror=alert(1)>'.repeat(4),notes:'abc',details:[],scheduled:true}]
    const tasks={kind:'tasks',...(mode==='apple'?{heading:'计划'}:{create:true}),filter:'pending',search:'',rows}
    await page.addInitScript(({tasks,mode})=>{
      const settings={screen:JSON.stringify(tasks),lang:'zh-Hans'}
      window.commands=[]
      const host={postMessage:m=>window.commands.push(JSON.parse(m))}
      if(mode==='apple'){
        window.togetherSetup=settings
        window.webkit={messageHandlers:{togetherSetup:host}}
      }else{
        window.TogetherAndroid={...host,initial:()=>JSON.stringify(settings)}
        const get=HTMLCanvasElement.prototype.getContext
        HTMLCanvasElement.prototype.getContext=function(kind,...args){return kind==='webgl2'?null:get.call(this,kind,...args)}
      }
    },{tasks,mode})
    await page.goto(new URL('../dist/TogetherWelcome.html',import.meta.url).href)
    const send=state=>page.evaluate(v=>window.togetherUpdate(JSON.stringify(v),'zh-Hans'),state)
    const last=()=>page.evaluate(()=>window.commands.at(-1))
    await page.locator('.subject').first().waitFor()
    assert.equal(await page.locator('img').count(),0)
    assert.equal(await page.evaluate(()=>document.body.scrollWidth<=innerWidth),true)
    assert.ok(await page.locator('.toggle').last().isDisabled())
    await page.locator('[id="task.new"]').click()
    assert.equal((await last()).action,'create')
    await page.locator('.toggle').first().click()
    assert.deepEqual(await last(),{action:'toggle',filter:'pending',value:'a'})
    await page.locator('.subject').first().click()
    assert.equal((await last()).action,'open')
    const search=page.locator('[id="plans.taskSearch"]')
    const toggle=page.locator('[id="plans.searchToggle"]')
    await toggle.click()
    await search.fill('吃饭')
    await search.press('Escape')
    assert.ok(await search.isHidden())
    assert.equal((await last()).value,'')
    await toggle.press('Enter')
    await search.fill('傍晚')
    await page.waitForFunction(()=>document.querySelectorAll('.subject').length===1)
    await page.locator('.options').click()
    await page.getByRole('menuitem').nth(1).click()
    assert.equal((await last()).action,'next')
    const alert=page.getByRole('alertdialog')
    for (const choice of [0,1]) {
      await page.locator('.options').click()
      await page.getByRole('menuitem').last().click()
      assert.match(await alert.innerText(),/周六散步/)
      await alert.getByRole('button').nth(choice).click()
      assert.equal((await last()).action,choice ? 'delete' : 'next')
      await alert.waitFor({state:'hidden'})
    }
    await page.getByRole('radio').last().click()
    assert.equal((await last()).value,'completed')
    await send({...tasks,filter:'completed',rows:[]})
    assert.equal(await page.getByRole('button',{name:'清除搜索'}).count(),1)
    await toggle.click()
    assert.ok(await search.isHidden())
    await send({kind:'wishes',heading:'心愿',paired:false,rows:[],conflicts:[]})
    assert.equal(await page.locator('[id="wish.grant.new"]').count(),0)
    await page.locator('.empty button').click()
    assert.equal((await last()).action,'connect')
    await send({kind:'wishes',heading:'心愿',paired:true,directions:[{title:'甲 → 乙',total:'7',fulfilled:'4',remaining:'3'}],
      rows:[{title:'愿望',id:'g',date:'2026-01-10',balance:'3'}],conflicts:['Conflict']})
    await page.locator('[id="wish.grant.new"]').click()
    assert.equal((await last()).action,'create')
    await page.locator('.grant').click()
    assert.deepEqual(await last(),{action:'grant',value:'g'})
    assert.ok(await page.getByRole('alert').isVisible())
    assert.deepEqual(errors,[])
  })
}

test('Home, profile, connection and the three ledgers at Home-button widths',async t=>{
  const browser=await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
  t.after(()=>browser.close())
  const page=await browser.newPage({viewport:{width:375,height:667},reducedMotion:'reduce'})
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  page.setDefaultTimeout(15000)
  const people=[{name:'林夕',status:'在线',online:true,role:'girlfriend'},{name:'沈舟',status:'离线',role:'boyfriend'}]
  const home={kind:'home',people,counts:{pending:5,upcoming:2,wishes:8},
    upcoming:[{id:'a',title:'去湖边看日落',date:'12 月 27 日'},{id:'b',title:'一起做晚饭',date:'12 月 30 日'}],
    recent:{title:'林夕 → 沈舟',date:'12 月 25 日',amount:'+2'}}
  await page.addInitScript(home=>{
    window.commands=[]
    window.togetherSetup={lang:'zh-Hans',screen:JSON.stringify(home)}
    window.webkit={messageHandlers:{togetherSetup:{postMessage:m=>window.commands.push(JSON.parse(m))}}}
  },home)
  const last=()=>page.evaluate(()=>window.commands.at(-1))
  const show=(screen,lang='zh-Hans')=>page.evaluate(({screen,lang})=>window.togetherUpdate(JSON.stringify(screen),lang),{screen,lang})
  const capture=async name=>{
    await page.waitForTimeout(200)
    assert.equal(await page.evaluate(()=>document.body.scrollWidth<=innerWidth),true,name)
    if(process.env.TOGETHER_PREVIEW) await page.screenshot({path:process.env.TOGETHER_PREVIEW+'/'+name+'.png',fullPage:true})
  }
  await page.goto(new URL('../dist/TogetherWelcome.html',import.meta.url).href)
  await page.locator('.metrics').waitFor()
  await capture('首页')
  await page.locator('.metrics button').last().click()
  assert.equal((await last()).action,'wishes')
  await show({...home,people:[people[0],{name:'等待伴侣加入',placeholder:true}]})
  await page.locator('.couple .avatar svg').waitFor()
  assert.equal(await page.locator('.couple .avatar').last().textContent(),'')
  assert.equal(await page.locator('.couple .avatar').first().textContent(),'林')
  await show({kind:'settings',people,appearance:'system',version:'0.2.4'})
  await page.locator('[id="profile.open"]').click()
  await page.locator('[id="settings.displayName"]').fill('晨光')
  await page.locator('[id="settings.saveProfile"]').click()
  assert.deepEqual(await last(),{action:'save',role:'girlfriend',value:'晨光'})
  await capture('设置')
  const connection={kind:'connection',state:'等待确认',verification:'123456',fingerprint:'fixture-A',transfers:[]}
  await show(connection)
  const confirm=page.locator('[id="pairing.confirm"]')
  await confirm.waitFor()
  assert.ok(await confirm.isDisabled())
  await page.getByRole('checkbox').click()
  await confirm.click()
  assert.deepEqual(await last(),{action:'verify',verified:'true',value:'123456',fingerprint:'fixture-A'})
  await show({...connection,fingerprint:'fixture-B'})
  await page.waitForFunction(()=>document.getElementById('pairing.confirm')?.disabled)
  await show({kind:'connection',state:'未连接',transfers:[]})
  await page.locator('textarea').fill('   ')
  assert.ok(await page.locator('.connection button').last().isDisabled())
  await capture('连接')
  await page.setViewportSize({width:320,height:568})
  const finance={kind:'finance',heading:'共同财务',tab:'reserves',rows:[],statistics:[{label:'已核对余额',amount:'¥1,024.00'}],cycles:[],categories:[],spending:[],reminders:[],empty:'暂无存款'}
  await show(finance)
  await page.getByRole('radio').nth(1).waitFor()
  await capture('财务')
  await page.locator('[id="finance.new"]').click()
  assert.deepEqual(await last(),{action:'create',value:'reserves'})
  await page.getByRole('radio').nth(1).click()
  assert.equal((await last()).value,'expenses')
  await show({...finance,tab:'expenses',events:[],search:'',filters:[{action:'payment',label:'付款方式',value:'all',
    options:[{value:'all',label:'全部'},{value:'aa',label:'AA'}]}]})
  await page.locator('[id="finance.filters"]').click()
  await page.getByRole('combobox').click()
  await page.getByRole('option',{name:'AA'}).click()
  assert.deepEqual(await last(),{action:'payment',value:'aa'})
  await show({...finance,heading:'Finances',statistics:[],tab:'bills',rows:[{id:'01',title:'Internet',detail:'1',amount:'€15.00',status:'Active',action:'bill',menu:['pause','terminate']}]},'en')
  await page.getByText('Internet').click()
  assert.equal((await last()).action,'bill')
  await capture('账单')
  await page.locator('.options').click()
  await page.getByRole('menuitem').last().click()
  const dialog=page.getByRole('alertdialog')
  assert.match(await dialog.innerText(),/Internet/)
  await page.keyboard.press('Escape')
  await dialog.waitFor({state:'hidden'})
  assert.equal((await last()).action,'bill')
  assert.deepEqual(errors,[])
})

test('Editor stays in view and retains mixed script text, quantities, accessible controls and local dates',async t=>{
  const browser=await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
  t.after(()=>browser.close())
  const page=await browser.newPage({viewport:{width:320,height:568},reducedMotion:'reduce'})
  page.setDefaultTimeout(15000)
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  const task={kind:'editor',type:'task',members:[{label:'Alex',value:'a'},{label:'小青',value:'b'}],editing:true,scheduled:true,
    values:{title:'',notes:'',assigned:'a',mode:'none',interval:'1',unit:'day',hasDue:'false',date:'2026-12-29T15:40',done:'false'}}
  await page.addInitScript(task=>{
    window.togetherSetup={screen:JSON.stringify(task),lang:'zh-Hans'}
    window.messages=[]
    window.webkit={messageHandlers:{togetherSetup:{postMessage:s=>window.messages.push(JSON.parse(s))}}}
  },task)
  const url=new URL('../dist/TogetherWelcome.html',import.meta.url)
  await page.goto(url.href)
  const save=page.locator('footer button').last()
  await save.waitFor()
  assert.ok(await save.isDisabled())
  const title='一起去看 Interstellar（IMAX） 19:30'
  await page.locator('[id="task.title"]').fill(title)
  await page.locator('[id="task.notes"]').fill('A1 区   7 号，记得带 2 张票。')
  assert.equal(await page.evaluate(()=>document.fonts.check('16px "Together Inter"')&&[...document.fonts].some(f=>f.family.includes('Together Inter')&&f.status==='loaded')),true)
  assert.equal(await page.evaluate(()=>document.body.scrollWidth<=innerWidth),true)
  if(process.env.TOGETHER_PREVIEW) await page.screenshot({path:process.env.TOGETHER_PREVIEW+'/编辑计划.png'})
  await page.getByRole('checkbox').click()
  await page.locator('.reel').waitFor()
  await save.click()
  const last=()=>page.evaluate(()=>window.messages.at(-1))
  assert.equal((await last()).title,title)
  assert.equal((await last()).notes,'A1 区   7 号，记得带 2 张票。')
  assert.equal((await last()).hasDue,'true')
  assert.equal((await last()).date,task.values.date)
  await page.keyboard.press('Escape')
  assert.equal((await last()).action,'cancel')
  for(const type of ['adjust','wish','next','grant']){
    await page.evaluate(data=>window.togetherUpdate(JSON.stringify(data),"zh-Hans"),
      {...task,type,values:{...task.values,quantity:'1'}})
    await page.locator('[id="'+type+'.save"]').waitFor()
    if(type==='adjust'||type==='wish') assert.ok(await save.isDisabled())
    if(type==='grant'){
      assert.ok(await page.locator('.quantity button').first().isDisabled())
      await page.locator('.quantity button').last().click()
      await save.click()
      assert.equal((await last()).quantity,'2')
    }
  }
  assert.deepEqual(errors,[])
})

test('Android editors preserve time zone, optional next time, quota bounds and wish actions',async t=>{
  const browser=await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM})
  t.after(()=>browser.close())
  const page=await browser.newPage({viewport:{width:320,height:568},reducedMotion:'reduce'})
  page.setDefaultTimeout(8000)
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  const task={kind:'editor',type:'task',token:'taskSession',restoreDraft:true,editing:true,intervalLimit:1000,
    zoneLabel:'时区',members:[{label:'林夕',value:'a'},{label:'沈舟',value:'b'}],
    values:{title:'看电影',notes:'',zone:'Asia/Shanghai',mode:'regular',unit:'day',interval:'1000',
      date:'2026-12-27T15:35',assigned:'a',hasDue:'false'}}
  await page.addInitScript(task=>{
    window.messages=[]
    window.TogetherAndroid={initial:()=>JSON.stringify({lang:'zh-Hans',screen:JSON.stringify(task)}),
      postMessage:s=>window.messages.push(JSON.parse(s))}
    const get=HTMLCanvasElement.prototype.getContext
    HTMLCanvasElement.prototype.getContext=function(k,...args){return k==='webgl2'?null:get.call(this,k,...args)}
  },task)
  await page.goto(new URL('../dist/TogetherWelcome.html',import.meta.url).href)
  const show=state=>page.evaluate(s=>window.togetherUpdate(JSON.stringify(s),'zh-Hans'),state)
  const last=()=>page.evaluate(()=>window.messages.at(-1))
  const save=page.locator('footer button').last()
  await page.locator('[id="task.zone"]').fill('Europe/Paris')
  await page.waitForFunction(()=>window.messages.some(x=>x.action==='draft'&&JSON.parse(x.value).values.zone==='Europe/Paris'))
  assert.equal(await page.getByRole('checkbox').count(),1)
  await save.click()
  assert.equal((await last()).zone,'Europe/Paris')
  assert.equal((await last()).interval,'1000')
  assert.equal((await last()).token,task.token)
  await show({...task,type:'next',token:'next',laterLabel:'完成，稍后安排',saveLabel:'保存'})
  await page.getByRole('button',{name:'完成，稍后安排'}).click()
  assert.equal((await last()).hasDue,'false')
  await page.getByRole('checkbox').click()
  await page.locator('.reel').waitFor()
  await save.click()
  assert.equal((await last()).hasDue,'true')
  assert.equal((await last()).date,task.values.date)
  await show({...task,type:'grant',token:'grant',quantityLimit:10000,values:{...task.values,date:'2026-12-27',quantity:''}})
  await page.locator('#quantity').fill('10001')
  assert.equal(await save.isDisabled(),true)
  await page.locator('#quantity').fill('10000')
  await save.click()
  assert.equal((await last()).quantity,'10000')
  await show({kind:'grantDetail',token:'detail',title:'增加 3 个心愿',adjustments:[],balance:'剩余 2 个',
    wishes:[{title:'看日出',id:'w',edit:true,action:'review',notes:'周六',status:'待确认'}]})
  const buttons=page.locator('.summary button')
  await buttons.first().waitFor()
  const edit=await buttons.first().boundingBox(),confirm=await buttons.nth(1).boundingBox()
  assert.ok(edit.height>=44 && confirm.y>=edit.y+edit.height+8)
  for(const [i,action] of ['edit','confirm','reject'].entries()){
    await buttons.nth(i).click()
    assert.deepEqual(await last(),{action,value:'w',token:'detail'})
  }
  assert.equal(await page.evaluate(()=>document.body.scrollWidth<=innerWidth),true)
  if(process.env.TOGETHER_PREVIEW) await page.screenshot({path:process.env.TOGETHER_PREVIEW+'/心愿确认.png'})
  assert.deepEqual(errors,[])
})
