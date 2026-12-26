import React, {useState} from 'react'
import {GlassDateReel} from './components/liquid-glass/glass-date-reel'

export function DateField({label,value,mode='date',change,expanded=false}) {
  const [open,setOpen]=useState(expanded)
  return <details className="fold date-field" open={open} onToggle={e=>setOpen(e.currentTarget.open)}>
    <summary>{label}<time>{value?.replace('T',' ')}</time></summary>
    {open && <div className="reel">
      <GlassDateReel aria-label={label} mode={mode} value={value} onValueChange={change}
        locale={document.documentElement.lang} hourCycle={24} intro={false}/>
    </div>}
  </details>
}
