import {useEditorDraft} from './useEditorDraft'
import {useTheme} from './display'
import React, {useEffect, useState} from 'react'
import {Action} from './Action'
import {GlassInput} from './components/liquid-glass/glass-input'
import {Choice} from './Choice'
import {DateField} from './DateField'
import {Checkbox} from './components/liquid-glass/controls/Checkbox'

import type {ScreenProps,FormProjection,ChoiceOption} from './bridge'
function Quantity({value, change, min, max, label}:{value:string,change:(value:string)=>void,min:number,max:number,label:string}) {
  return <div className="quantity">
    <label htmlFor="quantity">{label}</label>
    <button type="button" aria-controls="quantity" disabled={Number(value)<=min} onClick={()=>change(String(Number(value)-1))}>−</button>
    <input id="quantity" type="number" min={min} max={max} step="1" required value={value} onChange={e=>change(e.target.value)}/>
    <button type="button" aria-controls="quantity" disabled={Number(value)>=max} onClick={()=>change(String(Number(value)+1))}>+</button>
  </div>
}

export function PlanEditor({page,text,send}:ScreenProps<FormProjection & {type:'task'|'next'|'grant'|'adjust'|'wish',
  members:ChoiceOption[],scheduled:boolean,laterLabel?:string,quantityLimit?:number,intervalLimit?:number,
  editorTitle?:string,saveLabel?:string,zoneLabel?:string}>) {
  const {type,members,editing,scheduled}=page
  const {draft,setDraft}=useEditorDraft(page,send)
  const update=(key:string)=>(value:unknown)=>setDraft(previous=>({...previous,[key]:String(value??'')}))
  const theme=useTheme()
  const title=type==='task'?text['copy.guidance.c3405f8c7d9d']:text['copy.guidance.c28964cec0df']
  const notes=type==='adjust'?text['copy.guidance.cb63ca2a4003']:type==='wish'?text['copy.guidance.d4dfacae27fe']:text['copy.guidance.daede9881787']
  const [heading,save] = {
    task:[editing?text['copy.navigation.dda79d5a0e25']:text['copy.action.718e58cc20d6'],text['copy.action.a3030bf8f16d']],
    next:[text['copy.status.626ba31a7939'],text['copy.action.36f33adaf094']],
    grant:[text['copy.action.2c183d9579b2'],text['copy.action.68db52a61059']],
    wish:[text['copy.action.2b5c98884cf4'],text['copy.action.2b072511a379']],
    adjust:[text['copy.action.b1318a136ca8'],text['copy.action.2388bd52fae3']]
  }[type]
  const dateTitle=type==='grant'?text['copy.guidance.e275ab5889fc']:type==='next'?text['copy.guidance.01b9bfedf5b1']:text['copy.guidance.1f29b74ad60c']
  const beneficiary=members.find(m=>m.value!==draft.assigned)
  const dated=type==='grant'||(type==='next'&&!page.laterLabel)||draft.hasDue==='true'
  const limit=page.quantityLimit??1000
  const quantity=Number(draft.quantity)
  const invalid=page.readOnly || (type==='task'||type==='wish')&&!draft.title.trim() ||
    type==='grant'&&(!beneficiary||quantity<1) || type==='adjust'&&(!quantity||!draft.notes.trim()) ||
    ['grant','adjust'].includes(type)&&(!Number.isInteger(quantity)||Math.abs(quantity)>limit) ||
    dated&&!draft.date
  useEffect(()=>{
    function cancel(event:KeyboardEvent){
      if(event.key==='Escape'&&!event.defaultPrevented&&!document.querySelector('[aria-expanded=true]')) send('cancel')
    }
    window.addEventListener('keydown',cancel)
    return ()=>window.removeEventListener('keydown',cancel)
  },[send])
  return <form className="editor" onSubmit={event=>{
    event.preventDefault()
    if(!invalid) send('save','',draft)
  }}>
    <h2>{page.editorTitle??heading}</h2>
    <div className="fields">
      {(type==='task'||type==='wish') && <GlassInput size="lg" className="w-full" id={type+'.title'} value={draft.title}
        onValueChange={update('title')} placeholder={title} aria-label={title} clearable={false} required/>}
      {type!=='next' && <textarea id={type+'.notes'} value={draft.notes} onChange={event=>update('notes')(event.target.value)}
        placeholder={notes} aria-label={notes} rows={type==='wish'?5:2}/>}
      {type==='task' && <>
        <Choice value={draft.assigned} onValueChange={update('assigned')} label={text['copy.guidance.a525346277ed']}
          options={[{value:'',label:text['copy.status.f358a5db68a2']},...members]}/>
        <Checkbox theme={theme} color="#ae335a" label={text['copy.guidance.15f26621cdce']} checked={draft.hasDue==='true'} onChange={update('hasDue')}/>
        {editing && draft.done!=null && <Checkbox theme={theme} color="#ae335a" label={text['nav.completed']} checked={draft.done==='true'}
          onChange={update('done')} disabled={scheduled}/>}
      </>}
      {type==='grant' && <>
        <Choice value={draft.assigned} onValueChange={update('assigned')} label={text['copy.guidance.08dcdf90fcc3']} options={members}/>
        {beneficiary && <small>{text['copy.guidance.0c6275143832']} · {beneficiary.label}</small>}
      </>}
      {(type==='grant'||type==='adjust') && <Quantity min={type==='grant'?1:-limit} max={limit}
        value={draft.quantity} change={update('quantity')}
        label={type==='grant'?text['copy.guidance.07f35068c6b0'].replace('%@',draft.quantity):
          text['copy.guidance.18308177f358'].replace('%@',Number(draft.quantity)>0?'+':'').replace('%@',draft.quantity)}/>}
      {page.laterLabel && <Checkbox theme={theme} color="#ae335a" label={dateTitle} checked={dated} onChange={update('hasDue')}/>}
      {dated && <DateField label={dateTitle} mode={type==='grant'?'date':'datetime'} value={draft.date}
        change={update('date')} expanded={type!=='grant'}/>}
      {type==='task' && <>
        <Choice className="recurrence" label={text['copy.guidance.609cf2fdf6ff']} value={draft.mode} onValueChange={update('mode')}
          options={[{value:'none',label:text['copy.guidance.ebdc3594be5c']},{value:'regular',label:text['copy.guidance.7c1555a09cc0']},{value:'flexible',label:text['copy.guidance.dabbb0b4041f']}]}/>
        {draft.mode==='regular' && <>
          <Quantity value={draft.interval} min={1} max={page.intervalLimit??99} change={update('interval')} label={text['copy.guidance.1652b36ef8c9'].replace('%@',draft.interval)}/>
          <Choice label={text['copy.guidance.80b19d68b149']} value={draft.unit} onValueChange={update('unit')}
            options={[{value:'day',label:text['copy.guidance.5a730047d83f']},{value:'week',label:text['copy.guidance.977e8de6b21d']},{value:'month',label:text['copy.guidance.37ebdc8c2ff9']}]}/>
          <small>{text['copy.status.ef29accda79a']}</small>
        </>}
        {draft.mode!=='none' && page.zoneLabel && <div className="zone"><label htmlFor="task.zone">{page.zoneLabel}</label><GlassInput size="lg" className="w-full" id="task.zone" value={draft.zone}
          onValueChange={update('zone')} aria-label={page.zoneLabel} placeholder={page.zoneLabel} required/></div>}
        {draft.mode==='flexible' && <small>{text['copy.empty_state.73069fd00aeb']}</small>}
      </>}
    </div>
    <footer>
      <Action plain type="button" id="sheet.cancel" onClick={()=>send('cancel')}>{type==='next'?text['copy.action.882574c28ed5']:text['copy.action.2cd0f3be8738']}</Action>
      <Action id={type+'.save'} type="submit" primary disabled={invalid}>{page.laterLabel&&!dated?page.laterLabel:page.saveLabel??save}</Action>
    </footer>
  </form>
}

export function GrantDetail({page,text,send}:ScreenProps<{title:string,date:string,notes:string,balance:string,
  adjustments:string[],adjust:boolean,add:boolean,wishes:{id:string,title:string,notes:string,status:string,
  date:string,edit:boolean,action:string}[]}>){
  useEffect(()=>{
    const close=(e:KeyboardEvent)=>{if(e.key==='Escape') send('close')}
    window.addEventListener('keydown',close)
    return ()=>window.removeEventListener('keydown',close)
  },[send])
  return <div className="editor">
    <h2>{text['plans.grant.details']}</h2>
    <div className="fields">
      {page.title && <>
        <div><small>{page.date}</small><strong>{page.title}</strong><p>{page.notes}</p></div>
        <div>{page.balance}{page.adjustments.map((a,i)=><small key={i}>{a}</small>)}</div>
        <div className="person">
          {page.adjust && <Action onClick={()=>send('adjust')}>{text['copy.action.b1318a136ca8']}</Action>}
          {page.add && <Action primary id="wish.new" onClick={()=>send('wish')}>{text['copy.action.2b5c98884cf4']}</Action>}
        </div>
        {page.wishes.map(w=><section className="summary wish-item" key={w.id}>
          <strong>{w.title}</strong><p>{w.notes}</p>
          <small>{w.status} {w.date}</small>
          {w.edit && <Action plain onClick={()=>send('edit',w.id)}>{text['copy.action.051836569928']}</Action>}
          {w.action==='request' && <Action onClick={()=>send('request',w.id)}>{text['copy.action.484f849e7525']}</Action>}
          {w.action==='review' && <div className="person">
            <Action primary id={'wish.confirm.'+w.id} onClick={()=>send('confirm',w.id)}>{text['copy.action.dad277e51ae2']}</Action>
            <Action plain onClick={()=>send('reject',w.id)}>{text['copy.action.042811378798']}</Action>
          </div>}
        </section>)}
      </>}
    </div>
    <footer><Action id="wish.grant.detail.close" onClick={()=>send('close')}>{text['copy.action.3fd47edce45b']}</Action></footer>
  </div>
}
