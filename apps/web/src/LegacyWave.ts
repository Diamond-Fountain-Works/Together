// The same bundled renderer can draw both screens without CSS View Transitions.
import {WaveRenderer} from './components/liquid-glass/glass-wave-renderer'
import {defaultStyle,duration,hexToRgb,lightStyle,rimLumps,singlePalette,waveFront} from './components/liquid-glass/glass-wave-model'
import {drawDom} from './components/liquid-glass/dom-snapshot'

export function revealWithWave(at:{x:number,y:number}, change:()=>void) {
  const canvas = document.createElement('canvas')
  let renderer:WaveRenderer, changed = false
  const close = () => {
    canvas.remove()
    if (renderer?.ok) renderer.dispose()
    if (!changed) change()
  }
  try {
    const w = canvas.width = innerWidth, h = canvas.height = innerHeight
    renderer = new WaveRenderer(canvas)
    if (!renderer.ok) return close()
    const light = !matchMedia('(prefers-color-scheme: dark)').matches
    const options = {...defaultStyle('center'), anticipation:0, cornerRadius:0, palette:singlePalette(hexToRgb('#fa5183'))}
    const style = light ? lightStyle(options) : options
    const seconds = duration(style)
    const source = {x:at.x-28, y:at.y-28, w:56, h:56}
    renderer.setSize(w,h)
    const capture = (slot:'content'|'revealed') => {
      const picture = document.createElement('canvas')
      picture.width=w
      picture.height=h
      const ctx = picture.getContext('2d')
      if(!ctx) throw Error('Canvas unavailable')
      ctx.fillStyle=getComputedStyle(document.documentElement).backgroundColor
      ctx.fillRect(0,0,w,h)
      drawDom(ctx,document.body,{origin:{left:0,top:0},region:{left:0,top:0,right:w,bottom:h}})
      renderer.setScreen(picture,w,h,style.blur,slot)
    }
    capture('content')
    changed = true
    change()
    capture('revealed')
    canvas.setAttribute('aria-hidden','true')
    canvas.className='wave'
    document.body.append(canvas)
    const start = performance.now()
    function frame(now:number) {
      const elapsed = (now-start)/1000
      if (!canvas.isConnected || elapsed>=seconds || renderer.lost || innerWidth!==w || innerHeight!==h) return close()
      try {
        renderer.render(waveFront(elapsed/seconds,source,w,h,style),style,
          rimLumps(elapsed,w,h,0,style.rimPulse),null,{light,round:true})
        requestAnimationFrame(frame)
      } catch { close() }
    }
    frame(start)
    return () => canvas.remove()
  } catch { close() }
}
