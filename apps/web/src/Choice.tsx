import React, {useId,useLayoutEffect,useRef,useState} from 'react'
import {GlassTabs} from './components/liquid-glass/glass-tabs'

// Measure the actual localized labels at the user's text size. A native
// picker stays available on WebViews without ResizeObserver.
export function Choice({label,options,value,onValueChange,name,className=''}:{name?:string,className?:string,label:React.ReactNode,options:import('./bridge').ChoiceOption[],value:string,onValueChange:(value:string)=>void}) {
  const id=useId()
  const measure=useRef<HTMLDivElement>(null)
  const [fits,setFits]=useState(false)
  const compact=typeof label==='string' && options.length>=2 && options.length<=5 &&
    options.every(o=>!o.disabled && typeof o.label==='string')
  useLayoutEffect(()=>{
    const row=measure.current
    if(!row?.parentElement || typeof ResizeObserver==='undefined')return
    const update=()=>setFits(row.offsetWidth>0 && row.offsetWidth<=row.parentElement!.clientWidth)
    const resize=new ResizeObserver(update)
    resize.observe(row)
    resize.observe(row.parentElement)
    update()
    return ()=>resize.disconnect()
  },[compact])
  return <div className={'choice relative '+className}>
    <span id={id}>{label}</span>
    {compact && <div className="choice-measure" aria-hidden="true">
      <div ref={measure}>{options.map(o=><span key={o.value}>{o.label}</span>)}</div>
    </div>}
    {compact && fits ?
      <GlassTabs size="lg" highlightClassName="selection" aria-label={String(label)} options={options}
        value={value} name={name} onValueChange={onValueChange}/> :
      <select aria-labelledby={id} name={name} value={value??''} onChange={e=>onValueChange(e.currentTarget.value)}>
        {options.map(o=><option key={o.value} disabled={o.disabled} value={o.value}>{o.label}</option>)}
      </select>}
  </div>
}
