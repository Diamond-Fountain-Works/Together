import React, {useEffect, useRef} from 'react'
import {revealWithWave} from './LegacyWave'
import {flushSync} from 'react-dom'
import {GlassSlideToConfirm} from './components/liquid-glass/glass-slide-to-confirm'
import {pullPage, sweepFrom, sweepPage} from './components/liquid-glass/glass-sweep'

// Fallbacks guard against interrupted frame delivery in a backgrounded WebView.
const confirmDelay = 230
const heartHold = 180
const animationDeadline = 1800

type Props = {label:string,onOpen:()=>void,nativeReveal?:boolean}
export function SlideToOpen({label, onOpen, nativeReveal=false}:Props) {
  const track = useRef<HTMLDivElement>(null)
  const control = useRef<HTMLDivElement>(null)
  const signal = useRef<(()=>void)|null>(null)
  const dispose = useRef<(()=>void)|null>(null)
  useEffect(() => {
    const release = nativeReveal || !control.current ? null : pullPage(control.current, 'center')
    return () => {
      dispose.current?.()
      release?.()
    }
  }, [nativeReveal])

  function open() {
    const pill=control.current, host=track.current
    if (!pill || !host || dispose.current) return
    const reduced=matchMedia('(prefers-reduced-motion: reduce)').matches
    let done=false, started=false
    let stopWave:(()=>void)|void
    let deadline=0
    const cancel=()=>{
      done=true
      signal.current?.()
      signal.current=null
      clearTimeout(deadline)
      host.removeEventListener('animationend',finished)
      host.removeEventListener('animationcancel',finished)
      stopWave?.()
    }
    const finish=()=>{
      if(done || !pill.isConnected)return
      cancel()
      flushSync(onOpen)
    }
    function finished(event:AnimationEvent) {
      if(event.animationName==='open-ring' && event.target===host) finish()
    }
    dispose.current=cancel
    const change=()=>{
      if(done || started || !pill.isConnected)return
      started=true
      if(!nativeReveal || reduced)return finish()
      const {at}=sweepFrom(pill,'center')
      host.style.setProperty('--origin-x',at.x+'px')
      host.style.setProperty('--origin-y',at.y+'px')
      host.addEventListener('animationend',finished)
      host.addEventListener('animationcancel',finished)
      host.classList.add('revealing')
      deadline=window.setTimeout(finish,animationDeadline)
    }
    if(reduced) { queueMicrotask(change); return }
    const ready=new Promise<void>(resolve=>{
      signal.current=()=>{
        clearTimeout(deadline)
        if(done) resolve()
        else deadline=window.setTimeout(resolve,heartHold)
      }
      deadline=window.setTimeout(resolve,animationDeadline)
    })
    const playing=sweepPage({
      ...sweepFrom(pill,'center'),under:null,work:ready,change,
      colors:['#ad2859','#fa5183','#ffabc3','#fff4f3'],
      tune:{gather:300,edge:30,tones:0.15,linger:0.3,sink:1,beat:480}
    })
    if(!playing) ready.then(()=>{
      if(done || !pill.isConnected)return
      stopWave=revealWithWave(sweepFrom(pill,'center').at,change)
    })
    return new Promise<void>(resolve=>window.setTimeout(resolve,confirmDelay))
  }

  return <div className="slide" ref={track} data-sweep-keep="">
    <GlassSlideToConfirm controlRef={control} onSuccessVisible={()=>{signal.current?.();signal.current=null}}
      successIcon={<svg width="25" height="23" viewBox="0 0 24 22" fill="white" aria-hidden="true">
        <path d="M12 21C9 18 0 12 0 6.7A6.55 6.55 0 0 1 12 3 6.55 6.55 0 0 1 24 6.7C24 12 15 18 12 21Z"/>
      </svg>} size="lg" shimmer={!nativeReveal} onConfirm={open} fill={false} mirror
      fillClassName="bg-[#f53975] text-white" icon={<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" strokeWidth="2.5" strokeLinecap="round" strokeLinejoin="round"><path d="m9 5 7 7-7 7"/></svg>}>
      {label}
    </GlassSlideToConfirm>
  </div>
}
