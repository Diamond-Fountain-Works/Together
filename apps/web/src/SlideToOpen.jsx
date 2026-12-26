import React, {useEffect, useRef} from 'react'
import {revealWithWave} from './LegacyWave'
import {flushSync} from 'react-dom'
import {GlassSlideToConfirm} from './components/liquid-glass/glass-slide-to-confirm'
import {pullPage, sweepFrom, sweepPage} from './components/liquid-glass/glass-sweep'

export function SlideToOpen({label, onOpen, nativeReveal=false}) {
  const track = useRef(null)
  const timer = useRef()
  const wave = useRef()
  const frame = useRef()
  useEffect(() => {
    const pill = track.current.querySelector('[role=slider]')
    const release = nativeReveal ? null : pullPage(pill, 'center')
    return () => {
      cancelAnimationFrame(frame.current)
      clearTimeout(timer.current)
      wave.current?.()
      release?.()
    }
  }, [nativeReveal])

  function open() {
    const pill = track.current.querySelector('[role=slider]')
    const reduced = matchMedia('(prefers-reduced-motion: reduce)').matches
    const wait = ms => new Promise(resolve => setTimeout(resolve, ms))
    // The original slide draws the track into the thumb before showing success.
    const work = wait(reduced ? 0 : 230)
    const change = () => {
      if (!pill.isConnected) return
      if (!nativeReveal || reduced) return flushSync(onOpen)
      // The native host removes this WebView on receipt. Let the front pass
      // the seal before handing it the open command. No gift data is loaded here.
      const {at} = sweepFrom(pill, 'center')
      const host = track.current
      host.style.setProperty('--origin-x', at.x+'px')
      host.style.setProperty('--origin-y', at.y+'px')
      host.classList.add('revealing')
      // A busy WebView can spend the entire timeout compiling the shader.
      // Start the handoff delay only after it has painted the first frame.
      frame.current = requestAnimationFrame(() => {
        frame.current = requestAnimationFrame(() => {
          timer.current = setTimeout(() => { if (pill.isConnected) onOpen() }, 520)
        })
      })
    }
    // Spring progression is frame-based. Under load a timer can expire
    // before the pink heart is visible. Wait for its actual reveal.
    const ready = nativeReveal && !reduced ? work.then(() => new Promise(resolve => {
      const heart = pill.querySelector('[data-glass-slide=check]')
      const painted = () => {
        if (!pill.isConnected) return
        if (!heart || Number(getComputedStyle(heart).opacity) >= .9) resolve()
        else frame.current = requestAnimationFrame(painted)
      }
      painted()
    })) : work
    const playing = sweepPage({
      ...sweepFrom(pill, 'center'), under: null, work: ready, change,
      colors:['#ad2859','#fa5183','#ffabc3','#fff4f3'],
      tune:{gather:300, edge:30, tones:0.15, linger:0.3, sink:1, beat:480}
    })
    if (!playing) ready.then(()=>wait(reduced ? 260 : nativeReveal ? 260 : 900)).then(()=>{
      if (!pill.isConnected) return
      if (reduced) change()
      else {
        const stop = revealWithWave(sweepFrom(pill, 'center').at, change)
        if (nativeReveal && track.current) wave.current = stop
      }
    })
    return work
  }

  return <div className="slide" ref={track} data-sweep-keep="">
    <GlassSlideToConfirm size="lg" shimmer={!nativeReveal} onConfirm={open} fill={false} mirror
      fillClassName="bg-[#f53975] text-white" icon={<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="m9 5 7 7-7 7"/></svg>}>
      {label}
    </GlassSlideToConfirm>
  </div>
}
