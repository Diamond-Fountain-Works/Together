import React,{useEffect,useState} from 'react'
import {Action} from './Action'
import {Checkbox} from './components/liquid-glass/controls/Checkbox'
import {GlassInput} from './components/liquid-glass/glass-input'
import {useTheme} from './display'
import type {Send} from './bridge'

type Device={id:string,name:string,owner?:string,status:string,fingerprint:string,revoke?:string}
type Item={id:string,label:string,type?:'code'|'note'|'check'|'name'|'fingerprint',checked?:boolean,disabled?:boolean}
type DevicePage={title:string,devices?:Device[],items:Item[],busy?:boolean,name?:string,
  status?:string,error?:string,close?:string,token:string}

function Name({initial,label,send}:{initial:string,label:string,send:Send}) {
  const [value,set]=useState(initial)
  return <GlassInput size="lg" id="devices.name" aria-label={label} placeholder={label}
    value={value} onValueChange={v=>{set(v);send('devices.name',v)}}/>
}

export function Devices({page,send}:{page:DevicePage,send:Send}) {
  const theme=useTheme()
  useEffect(()=>{
    const cancel=(e:KeyboardEvent)=>{
      if(page.close&&!page.busy&&!e.defaultPrevented&&!e.isComposing&&e.key==='Escape')send('close')
    }
    window.addEventListener('keydown',cancel)
    return ()=>window.removeEventListener('keydown',cancel)
  },[page.busy,page.close,send])
  return <div className="editor">
    <h2 id="devices.title">{page.title}</h2>
    <div className="fields">
      {page.devices?.map(d=><section className="record" id={'devices.row.'+d.id} key={d.id}>
        <strong>{d.name}</strong>
        {d.owner && <small>{d.owner}</small>}
        <span id={'devices.state.'+d.id}>{d.status}</span>
        <small className="fingerprint">{d.fingerprint}</small>
        {d.revoke && <Action className="remove" id={'devices.revoke.'+d.id} disabled={page.busy}
          onClick={()=>send('revoke',d.id)}>{d.revoke}</Action>}
      </section>)}
      {page.items.map(item=>{
        const {id,label,type}=item
        const disabled=page.busy||item.disabled
        if(type==='code')return <code key={id} id={id}>{label}</code>
        if(type==='fingerprint')return <small key={id} className="fingerprint">{label}</small>
        if(type==='note')return <p key={id} id={id}>{label}</p>
        if(type==='name')return <Name key={id} initial={page.name??''} label={label} send={send}/>
        if(type==='check')return <div id={id} key={id}><Checkbox size="lg" theme={theme} color="#ae335a"
          disabled={disabled} label={label} checked={!!item.checked} onChange={v=>send(id,String(v))}/></div>
        return <Action key={id} id={id} disabled={disabled} onClick={()=>send(id)}>{label}</Action>
      })}
      {page.busy && <progress/>}
      {page.status && <p role="status" id="devices.feedback">{page.status}</p>}
      {page.error && <p role="alert" id="devices.error">{page.error}</p>}
    </div>
    {page.close && <footer><Action id="devices.close" disabled={page.busy} onClick={()=>send('close')}>{page.close}</Action></footer>}
  </div>
}
