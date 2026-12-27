import {test} from 'node:test'
import assert from 'node:assert/strict'
import {chromium} from 'playwright-core'
import {readFileSync} from 'node:fs'

const pageURL = new URL('../dist/TogetherWelcome.html',import.meta.url)
test('Apple ships the exact React build',()=>{
  const resource = new URL('../../apple/macOS/Sources/TogetherApp/Web/TogetherWelcome.html',import.meta.url)
  assert.ok(readFileSync(pageURL).equals(readFileSync(resource)))
})

for(const mode of ['drag','touch','cancel','landscape','legacy','reduced','no-webgl']) {
  test(mode, async t=>{
    const browser = await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
    t.after(()=>browser.close())
    const page = await browser.newPage({
      hasTouch:['touch','cancel'].includes(mode),viewport: mode==='landscape'?{width:568,height:320}: mode==='cancel'?{width:375,height:667}: mode==='drag'?{width:620,height:468}:{width:320,height:568},
      reducedMotion:mode==='reduced'?'reduce':'no-preference',
      colorScheme:mode==='no-webgl'?'dark':'light',locale:mode==='drag'?'zh-CN':'en'
    })
    page.setDefaultTimeout(15000)
    const errors=[]
    page.on('pageerror', e=>errors.push(e.message))
    await page.addInitScript(mode=>{
      window.roles=[]
      window.webkit={messageHandlers:{togetherSetup:{postMessage:role=>window.roles.push(role)}}}
      if(mode==='legacy'){
        document.startViewTransition=undefined
        Array.prototype.at=undefined
        Object.hasOwn=undefined
      }
      if(mode==='no-webgl'){
        const getContext=HTMLCanvasElement.prototype.getContext
        HTMLCanvasElement.prototype.getContext=function(kind,...args){
          return kind==='webgl2'?null:getContext.call(this,kind,...args)
        }
      }
    },mode)
    await page.goto(pageURL.href)
    const slider=page.getByRole('slider',{name:mode==='drag'?'滑动打开':'Slide to open'})
    await slider.waitFor()
    const box=await page.locator('.slide [data-glass-value]').boundingBox()
    assert.ok(box.x>=0 && box.x+box.width<=page.viewportSize().width)
    if(mode==='drag'){
      const x=box.x+28, y=box.y+28
      await page.mouse.move(x,y)
      await page.mouse.down()
      await page.mouse.move(x+66,y,{steps:6})
      await page.mouse.up()
      await page.waitForFunction(()=>document.querySelector('.slide [data-glass-value]')?.dataset.glassValue==='0')
      assert.equal(await page.locator('.slide [data-glass-value]').getAttribute('data-state'),'idle')
      await page.mouse.move(x,y)
      await page.mouse.down()
      await page.mouse.move(box.x+box.width-20,y,{steps:20})
      await page.mouse.up()
    }else if(mode==='touch'||mode==='cancel'){
      const devtools=await page.context().newCDPSession(page)
      const touch=(type,x)=>devtools.send('Input.dispatchTouchEvent',{
        type,touchPoints:x?[{x,y:box.y+28}]:[]
      })
      await touch('touchStart',box.x+28)
      if(mode==='cancel'){
        await touch('touchMove',box.x+box.width/2)
        await page.waitForFunction(()=>Number(document.querySelector('.slide [data-glass-value]')?.dataset.glassValue)>15)
        await touch('touchCancel')
        await page.waitForFunction(()=>document.querySelector('.slide [data-glass-value]')?.dataset.glassValue==='0')
        assert.deepEqual(await page.evaluate(()=>window.roles),[])
        await touch('touchStart',box.x+28)
      }
      for(let n=1;n<=12;n++) await touch('touchMove',box.x+28+(box.width-48)*n/12)
      await touch('touchEnd')
    }else{
      await slider.focus()
      await page.keyboard.press('End')
    }
    if(mode!=='reduced')await page.waitForFunction(()=>Number(getComputedStyle(document.querySelector('[data-glass-slide=check]')).opacity)>0.75)
    if(mode!=='reduced')assert.equal(await page.locator('[data-glass-slide=check] svg').getAttribute('viewBox'),'0 0 24 22')
    if(mode==='legacy') {
      await page.locator('canvas.wave').waitFor()
      await page.locator('canvas.wave').waitFor({state:'detached'})
    }
    await page.locator('h2').waitFor()
    assert.equal(await page.evaluate(()=>document.body.scrollWidth<=innerWidth),true)
    await page.locator('.choices').getByRole('radio').first().click()
    await page.locator('footer button').last().click()
    assert.deepEqual(await page.evaluate(()=>window.roles),['boyfriend'])
    await page.locator('footer button').first().click()
    await slider.waitFor()
    assert.deepEqual(errors,[])
  })
}

for (const legacy of [false,true]) {
  test('Gift ripple before native handoff '+(legacy?'without view transitions':'with view transitions'),async t=>{
    const browser=await chromium.launch({executablePath:process.env.TOGETHER_CHROMIUM,args:['--enable-unsafe-swiftshader']})
    t.after(()=>browser.close())
    const p=await browser.newPage({viewport:{width:375,height:667},hasTouch:true,locale:'en'})
    const errors=[]
    p.on('pageerror',e=>errors.push(e.message))
    p.setDefaultTimeout(15000)
    await p.addInitScript(legacy=>{
      if(legacy) document.startViewTransition=undefined
      window.commands=[]
      window.togetherSetup={lang:'en',screen:JSON.stringify({kind:'sealedGift',id:'one',title:'Gift',intro:'Sam',open:'Open'})}
      const observe=()=>{
        if(document.querySelector('.slide.revealing')) {
          window.firstFrame ??= performance.now()
          if(document.querySelector('canvas.wave'))window.renderedWave=true
        }
        if(!window.commands.length)requestAnimationFrame(observe)
      }
      requestAnimationFrame(observe)
      window.webkit={messageHandlers:{togetherSetup:{postMessage:raw=>{
        window.handoff=performance.now()
        window.commands.push(raw)
      }}}}
    },legacy)
    await p.goto(pageURL.href)
    const slider=p.getByRole('slider',{name:'Slide to open'})
    await slider.press('End')
    await p.waitForFunction(()=>window.commands.length>0)
    assert.ok(await p.evaluate(()=>window.handoff-window.firstFrame>=500))
    if(legacy) assert.ok(await p.evaluate(()=>window.renderedWave))
    const result=await p.evaluate(()=>window.commands)
    assert.deepEqual(result.map(x=>typeof x==='string'?JSON.parse(x):x),[{action:'open',value:'one'}])
    assert.deepEqual(errors,[])
  })
}
