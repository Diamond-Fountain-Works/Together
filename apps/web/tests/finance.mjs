import {test} from 'node:test'
import assert from 'node:assert/strict'
import {chromium} from 'playwright-core'

const currency=[{label:'¥ CNY · 人民币',value:'CNY'},{label:'¥ JPY · 日元',value:'JPY'},{label:'$ USD · 美元',value:'USD'}]
const payment=[{label:'共同账户',value:'reserves'},{label:'AA',value:'aa'}]
const values={original:'',currency:'CNY',actualCNY:'',rate:'',source:'',quoted:'2026-12-26',payment:'reserves',cardId:'',
  date:'2026-12-26',title:'晚餐',category:'',notes:'',event:''}
const form={kind:'financeEditor',type:'expense',title:'新增支出',token:'expense',values,options:{currency,payment},
  rows:[],details:[],preview:[],revision:''}

async function openEditor(t,screen,small=false) {
  const browser=await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
  t.after(()=>browser.close())
  const page=await browser.newPage({viewport:small?{width:320,height:568}:{width:375,height:667},
    reducedMotion:small?'reduce':'no-preference',colorScheme:small?'light':'dark'})
  page.setDefaultTimeout(15000)
  const errors=[]
  page.on('pageerror',e=>errors.push(e.message))
  await page.addInitScript(screen=>{
    window.commands=[]
    window.togetherSetup={lang:'zh-Hans',screen:JSON.stringify(screen)}
    window.webkit={messageHandlers:{togetherSetup:{postMessage:raw=>window.commands.push(JSON.parse(raw))}}}
    if(innerWidth===320){
      const get=HTMLCanvasElement.prototype.getContext
      HTMLCanvasElement.prototype.getContext=function(kind,...args){return kind==='webgl2'?null:get.call(this,kind,...args)}
    }
  },screen)
  await page.goto(new URL('../dist/TogetherWelcome.html',import.meta.url).href)
  await page.locator('.finance-editor').waitFor()
  const id=key=>page.locator('[id="'+key+'"]')
  async function capture(name) {
    await page.waitForTimeout(270)
    const bounds=await id('sheet.cancel').boundingBox()
    assert.ok(bounds.y+bounds.height<=page.viewportSize().height)
    if(process.env.TOGETHER_PREVIEW) await page.screenshot({path:process.env.TOGETHER_PREVIEW+'/'+name+'.png'})
    // Glass halos extend beyond their buttons. Test the actual control bounds.
    const overflow=await page.evaluate(()=>{
      const fields=document.querySelector('.fields')
      const edge=fields.getBoundingClientRect()
      const clipped=[...fields.querySelectorAll('input:not([type=hidden]),textarea,button,summary')].filter(el=>{
        if(el.closest('[role=dialog],[role=alertdialog]')) return false
        const rect=el.getBoundingClientRect()
        return rect.width>2 && (rect.left<edge.left-1 || rect.right>edge.right+1)
      })
      return {body:document.body.scrollWidth-innerWidth,scroll:fields.scrollLeft+fields.parentElement.scrollLeft,clipped:clipped.map(el=>el.id||el.outerHTML.slice(0,80))}
    })
    assert.deepEqual(overflow,{body:0,scroll:0,clipped:[]})
  }
  const show=async data=>{
    await page.evaluate(data=>window.togetherUpdate(JSON.stringify(data),'zh-Hans'),data)
    await page.getByRole('heading',{name:data.title,exact:true}).waitFor()
  }
  const commands=()=>page.evaluate(()=>window.commands.filter(c=>c.action!=='preview'))
  return {page,id,capture,show,commands,errors}
}

for(const small of [true,false]) test('Currency drafts, cancel, focus and exact strings '+(small?'without WebGL':'in dark mode'),async t=>{
  const {page,id,capture,show,commands,errors}=await openEditor(t,form,small)
  assert.ok(await id('finance.save').isDisabled())
  await id('finance.amount.original').fill('80.01')
  const date=page.locator('.date-field summary').last()
  assert.equal(await page.locator('.reel').count(),0)
  await date.click()
  await page.locator('.reel').waitFor()
  await date.click()
  await page.locator('.reel').waitFor({state:'detached'})
  assert.equal(await id('finance.amount.original').inputValue(),'80.01')
  const open=id('finance.currency.open')
  await open.click()
  const search=id('finance.currency.search')
  await search.fill('zzzzz')
  await page.getByText('没有匹配的币种').waitFor()
  await search.fill('日元')
  assert.equal(await page.locator('.currencies button').count(),1)
  await capture(small?'搜索币种':'搜索币种深色')
  await page.keyboard.press('Escape')
  await page.getByRole('dialog').waitFor({state:'hidden'})
  assert.equal(await id('finance.amount.original').inputValue(),'80.01')
  assert.deepEqual(await commands(),[])
  await open.click()
  await search.fill('jpy')
  await id('finance.currency.JPY').click()
  await page.getByRole('dialog').waitFor({state:'hidden'})
  assert.equal(await id('finance.amount.original').inputValue(),'')
  await id('finance.amount.original').fill('600')
  await id('finance.amount.cny').fill('29.30')
  await page.waitForFunction(()=>window.commands.some(c=>c.action==='preview'&&c.actualCNY==='29.30'))
  const {revision}=await page.evaluate(()=>window.commands.at(-1))
  await show({...form,revision,preview:['¥29.30']})
  await page.getByText('¥29.30').waitFor()
  await capture(small?'新增支出':'新增支出深色')
  await open.click()
  await id('finance.currency.CNY').click()
  await page.locator('.currency-dialog').waitFor({state:'detached'})
  assert.equal(await id('finance.amount.original').inputValue(),'80.01')
  await open.click()
  await id('finance.currency.JPY').click()
  await page.locator('.currency-dialog').waitFor({state:'detached'})
  assert.equal(await id('finance.amount.original').inputValue(),'600')
  assert.equal(await id('finance.amount.cny').inputValue(),'29.30')
  await id('finance.notes').fill('店名  Café · 夕食')
  await id('finance.save').click()
  await page.waitForFunction(()=>window.commands.some(c=>c.action==='save'))
  const saved=await commands()
  assert.equal(saved.length,1)
  const [save]=saved
  assert.deepEqual([save.action,save.original,save.actualCNY,save.currency,save.notes,save.date],['save','600','29.30','JPY','店名  Café · 夕食','2026-12-26'])
  assert.deepEqual(errors,[])
})

test('Settings preserve both scopes, card privacy and delete confirmation',async t=>{
  const settings={...form,token:'opts',type:'settings',title:'财务设置',options:{},
    values:{scope:'shared',salaryDay:'15',planDay:'25',sharedDay:'5',personalDay:'12',sharedZone:'Asia/Shanghai',personalZone:'Etc/UTC'},
    rows:[{id:'a',editable:'true',title:'生活卡 · 0007',detail:'银行'}]}
  const {page,id,capture,commands,show,errors}=await openEditor(t,settings,true)
  await page.getByRole('radio').last().click()
  await id('finance.personalZone').fill('Asia/Tokyo')
  await page.getByRole('radio').first().click()
  assert.equal(await id('finance.sharedZone').inputValue(),'Asia/Shanghai')
  await page.getByRole('radio').last().click()
  assert.equal(await id('finance.personalZone').inputValue(),'Asia/Tokyo')
  const salary=page.getByRole('switch').first()
  const knob=()=>salary.evaluate(el=>getComputedStyle(el,'::before').content)
  assert.notEqual(await knob(),'none')
  await salary.click()
  assert.equal(await salary.getAttribute('aria-checked'),'true')
  await capture('财务设置')
  await salary.press('Space')
  assert.equal(await salary.getAttribute('aria-checked'),'false')
  await page.locator('.remove').click()
  const dialog=page.getByRole('alertdialog')
  assert.match(await dialog.innerText(),/0007/)
  await dialog.getByRole('button').first().click()
  assert.deepEqual(await commands(),[])
  await id('finance.card.new').click()
  assert.equal((await commands())[0].personalZone,'Asia/Tokyo')
  await show({...form,type:'card',token:'card',title:'付款工具',options:{currency,holder:[{label:'林夕',value:'a'}],kind:[{label:'借记卡',value:'debit'}]},
    values:{holder:'a',kind:'debit',name:'生活卡',bank:'银行',lastFour:'',currency:'CNY',shared:'false'}})
  await id('finance.card.lastFour').fill('000')
  assert.ok(await id('finance.save').isDisabled())
  await id('finance.card.lastFour').fill('0007')
  await id('finance.save').click()
  assert.equal((await commands()).at(-1).lastFour,'0007')
  assert.equal((await commands()).at(-1).shared,'false')
  assert.deepEqual(errors,[])
})

test('Bill time, short month, history and read-only recurring date',async t=>{
  const bill={...form,type:'bill',token:'bill',title:'新增账单',values:{...values,date:'',day:'31',zone:'Asia/Shanghai',time:'13:25',start:'2027-01-31'}}
  const {page,id,show,commands,capture,errors}=await openEditor(t,bill,true)
  await id('finance.amount.original').fill('123.45')
  await page.getByText('短月份按月末发生。').waitFor()
  await page.getByRole('switch').last().click()
  await page.locator('.reel').waitFor()
  await page.locator('.field-scroll').evaluate(el=>el.scrollTo(0,el.scrollHeight))
  await capture('账单时间')
  await id('finance.save').click()
  assert.equal((await commands())[0].time,'13:25')
  await show({...form,title:'编辑支出',editing:true,values:{...values,fixedDate:'true',status:'provisional'}})
  assert.equal(await page.locator('.reel').count(),0)
  await page.locator('.remove').click()
  await page.getByRole('alertdialog').getByRole('button').last().click()
  assert.equal((await commands()).at(-1).action,'delete')
  await show({...form,type:'history',token:'history',title:'修改记录',options:{},values:{}})
  assert.equal(await id('finance.save').count(),0)
  await id('sheet.cancel').click()
  assert.equal((await commands()).at(-1).action,'cancel')
  assert.deepEqual(errors,[])
})

test('Android bill and forecast switches send only explicit actions',async t=>{
  const bill={...form,type:'bill',token:'bill',title:'编辑未来规则',editing:true,android:true,active:true,
    values:{...values,date:'',original:'12.30',title:'Subscription'}}
  const {page,id,commands,show,errors}=await openEditor(t,bill,true)
  await page.getByRole('button',{name:'修改本期预计'}).click()
  assert.equal((await commands()).at(-1).action,'forecast')
  await show({...bill,type:'occurrence',title:'修改本期预计',monthLabel:'月份',token:'occ',values:{...bill.values,month:'2027-01'}})
  await id('finance.month').fill('2027-02')
  assert.ok(await id('finance.save').isDisabled())
  await page.getByRole('button',{name:'修改本期预计'}).click()
  assert.equal((await commands()).at(-1).value,'2027-02')
  await show({...bill,token:'back'})
  await page.getByRole('button',{name:'暂停'}).click()
  assert.equal((await commands()).at(-1).action,'pause')
  assert.deepEqual(errors,[])
})
