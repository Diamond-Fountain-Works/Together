import React, {useEffect,useRef} from 'react'
import {Mail, Heart} from 'lucide-react'
import {SlideToOpen} from './SlideToOpen'
import {Action} from './Action'
import {GlassSelect} from './components/liquid-glass/glass-select'

export function History({page,send,confirm,text}) {
  const list=useRef(null)
  const gifts=page.kind==='giftHistory'
  const scope=gifts?'gift.history':'changes'
  useEffect(()=>{
    const cancel=e=>{
      if(e.key==='Escape'&&!e.defaultPrevented&&!document.querySelector('[role=alertdialog],[aria-expanded=true]'))send('close')
    }
    window.addEventListener('keydown',cancel)
    return ()=>window.removeEventListener('keydown',cancel)
  },[send])
  useEffect(()=>{list.current.scrollTop=0},[page.domain,page.offset])
  return <div className="editor history">
    <h2>{page.title}</h2>
    {page.options && <GlassSelect className="w-full" label={page.filterLabel} value={page.domain} options={page.options}
      onValueChange={value=>{if(value)send('domain',value)}}/>}
    <div ref={list} role="region" aria-label={page.title} id={scope+'.list'} className="fields">
      {page.loading ? <progress/> : !page.rows.length ? <p className="empty" role="status">{page.empty}</p> :
        page.rows.map(row=><section className="record" key={row.id}>
          <strong>{row.title}</strong>
          <small>{row.date}</small>
          {row.detail && <p>{row.detail}</p>}
          {row.status && <small>{row.status}</small>}
          {row.fields?.map((field,i)=><div className="difference" key={i}>
            <small>{field.label}</small>
            <p>{field.before}{field.before && field.after && ' → '}{field.after}</p>
          </div>)}
          <div className="person">
            <Action id={scope+'.open.'+row.id} disabled={row.disabled} onClick={()=>send('open',row.id)}>{row.open??page.open}</Action>
            {row.remove && <Action onClick={()=>confirm({id:row.id,action:'delete',label:page.remove,
              subject:[row.title,row.date,page.warning].filter(Boolean).join(' · ')})}>{row.remove}</Action>}
          </div>
        </section>)}
      {page.newer && (page.offset || page.more) ? <div className="person">
        <Action disabled={!page.offset||page.loading} onClick={()=>send('newer')}>{page.newer}</Action>
        <Action disabled={!page.more||page.loading} onClick={()=>send('older')}>{page.older}</Action>
      </div>:null}
    </div>
    <footer>
      {page.review && <Action id="changes.review" disabled={page.loading||page.reviewed} onClick={()=>send('review')}>{page.review}</Action>}
      <Action id={scope+'.close'} onClick={()=>send('close')}>{text['copy.action.3fd47edce45b']}</Action>
    </footer>
  </div>
}

export function SealedGift(props) {
  return <Envelope key={props.page.id} {...props}/>
}

function Envelope({page,send,text}) {
  const sent = useRef(false)
  const finish = React.useCallback(action=>{
    if (sent.current) return
    sent.current = true
    send(action,page.id)
  },[page.id,send])
  useEffect(()=>{
    const escape=e=>{if(e.key==='Escape' && !e.defaultPrevented)finish('close')}
    window.addEventListener('keydown',escape)
    return ()=>window.removeEventListener('keydown',escape)
  },[finish])
  return <div className="editor envelope">
    <header><small>{page.title}</small>
      <Action id="gift.close" onClick={()=>finish('close')}>{text['copy.action.3fd47edce45b']}</Action>
    </header>
    <section className="fields">
      <span className="seal" aria-hidden="true">
        <Mail size="100%" strokeWidth={1.1}/><Heart fill="currentColor" size="32%"/>
      </span>
      <h2>{page.intro}</h2>
      <div id="gift.open" role="group" aria-label={page.open}>
        <SlideToOpen label={text['setup.slide.open']} nativeReveal onOpen={()=>finish('open')}/>
      </div>
    </section>
  </div>
}
