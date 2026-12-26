import React, {useEffect, useRef, useState} from 'react'
import {Action, ConfirmAction} from './Action'
import {GlassDialog, GlassDialogContent, GlassDialogTitle, GlassDialogTrigger,
  GlassDialogFooter, GlassDialogClose} from './components/liquid-glass/glass-dialog'
import {GlassInput} from './components/liquid-glass/glass-input'
import {GlassSelect} from './components/liquid-glass/glass-select'
import {GlassTabs} from './components/liquid-glass/glass-tabs'
import {DateField} from './DateField'
import {Switch} from './components/liquid-glass/controls/Switch'

const monthlyDays = Array.from({length:31},(_,i)=>({value:String(i+1),label:String(i+1)}))
const quoteKeys = ['original','actualCNY','rate','source','quoted']
const quote = draft => Object.fromEntries(quoteKeys.map(key=>[key,draft[key]??'']))

function Currency({value,options,change,text}) {
  const [open,setOpen] = useState(false)
  const [query,search] = useState('')
  const selected = options.find(o=>o.value===value)
  const results = options.filter(o=>o.label.toLocaleLowerCase().includes(query.trim().toLocaleLowerCase()))
  const title = text['finance.amount.currency']
  return <div className="currency">
    <span>{title}</span>
    <GlassDialog open={open} onOpenChange={next=>{setOpen(next);if(next)search('')}}>
      <GlassDialogTrigger size="lg" pull={false} id="finance.currency.open" aria-label={title+' '+value}>
        {selected?.label ?? value} <span aria-hidden="true">⌄</span>
      </GlassDialogTrigger>
      <GlassDialogContent className="currency-dialog">
        <GlassDialogTitle>{title}</GlassDialogTitle>
        <div className="currency-search">
          <input id="finance.currency.search" type="search" autoComplete="off" spellCheck={false}
            aria-label={text['finance.currency.search']} placeholder={text['finance.currency.search']}
            value={query} onChange={event=>search(event.target.value)}
            onKeyDown={event=>{
              if(event.key==='Enter'){
                event.preventDefault()
                if(!event.nativeEvent.isComposing && results.length===1) {change(results[0].value);setOpen(false)}
              }
            }}/>
        </div>
        <div className="currencies" key={query}>
          {results.map(o=><button type="button" key={o.value} id={'finance.currency.'+o.value}
            aria-pressed={value===o.value} onClick={()=>{change(o.value);setOpen(false)}}>
            {o.label}<span aria-hidden="true">{o.value===value?'✓':''}</span>
          </button>)}
          {!results.length && <p role="status">{text['finance.empty.currency']}</p>}
        </div>
        <GlassDialogFooter><GlassDialogClose>{text['copy.action.2cd0f3be8738']}</GlassDialogClose></GlassDialogFooter>
      </GlassDialogContent>
    </GlassDialog>
  </div>
}

export function FinanceEditor({page,text,send}) {
  const {type,editing,options,token}=page
  const [draft,setDraft]=useState(page.values)
  const [request,confirm]=useState(null)
  const quotes=useRef(new Map())
  const monetary=!!options.currency && type!=='card'
  const foreign=draft.currency!=='CNY'
  const history=type==='history'
  const expense=type==='expense'
  const bill=type==='bill'
  const scope=draft.scope
  const dispatch=(action,value='')=>send(action,value,{...draft,token})
  const update=key=>value=>setDraft(prev=>({...prev,[key]:String(value??'')}))
  const changeCurrency=currency=>{
    if(currency===draft.currency) return
    if(!monetary) return update('currency')(currency)
    quotes.current.set(draft.currency,quote(draft))
    const restored=quotes.current.get(currency) ?? quote({quoted:page.values.quoted})
    setDraft({...draft,...restored,currency})
  }
  // Only send fields needed for the native Decimal preview. Suppress stale replies.
  const revision=JSON.stringify({...quote(draft),currency:draft.currency,payment:draft.payment,cardId:draft.cardId})
  useEffect(()=>{
    if(!monetary) return
    const timer=setTimeout(()=>send('preview','',{...JSON.parse(revision),revision,token}),100)
    return ()=>clearTimeout(timer)
  },[revision,token,monetary,send])
  useEffect(()=>{
    function escape(event) {
      if(event.key==='Escape' && !event.defaultPrevented && !event.isComposing &&
         !document.querySelector('[role=dialog],[role=alertdialog],[aria-expanded=true]')) send('cancel','',{token})
    }
    window.addEventListener('keydown',escape)
    return ()=>window.removeEventListener('keydown',escape)
  },[send,token])

  const input=(key,label,props={})=>{
    const id=props.id??'finance.'+key
    return <div className="money-input">
      <label htmlFor={id}>{label}</label>
      <GlassInput size="lg" className="w-full" clearable={false} autoComplete="off" id={id}
        value={draft[key]??''} onValueChange={update(key)} {...props}/>
    </div>
  }
  const choice=(key,label,list=options[key])=><GlassSelect key={key} className={'w-full select-'+key} label={label}
    name={key} options={list} value={draft[key]} onValueChange={update(key)}/>
  const day=(key,label)=>choice(key,label,monthlyDays)
  const toggle=(key,label)=><Switch color="#ae335a" theme={matchMedia('(prefers-color-scheme:dark)').matches?'dark':'light'}
    label={label} checked={draft[key]==='true'} onChange={update(key)}/>
  const reel=(key,label,mode)=><DateField key={key} label={label} mode={mode} value={draft[key]}
    change={update(key)} expanded={key==='time'||key==='start'}/>
  const currency=options.currency && <Currency value={draft.currency} options={options.currency} change={changeCurrency} text={text}/>
  const remove=(subject,id='')=><Action className="remove" onClick={()=>confirm({
    action:id?'removeCard':'delete',id,label:text['copy.action.2f9daa828907'],subject
  })}>{text['copy.action.2f9daa828907']}</Action>
  const hasTitle=expense||bill||type==='event'
  const monthChanged=draft.month!==page.values.month
  const invalid=page.busy || page.readOnly || monthChanged || (hasTitle&&!draft.title?.trim()) || (monetary&&!draft.original.trim()) ||
    (type==='card'&&(!draft.bank?.trim()||!draft.name?.trim()||!/^\d{4}$/.test(draft.lastFour)))

  return <div className="editor finance-editor">
    <h2>{type==='deposit' && editing ? text['finance.deposit.edit'] : page.title}</h2>
    <div className="field-scroll"><fieldset disabled={page.busy||page.readOnly} className="fields">
      {hasTitle && input('title',text['finance.field.title'],{id:'finance.'+type+'.title'})}
      {page.details.map((item,i)=><small key={i}>{item}</small>)}
      {page.monthLabel && <>
        {input('month',page.monthLabel,{type:'month'})}
        {monthChanged && <Action disabled={!draft.month} onClick={()=>dispatch('month',draft.month)}>
          {text['finance.bill.editOccurrence']}
        </Action>}
      </>}
      {monetary && <>
        {currency}
        {input('original',text['finance.amount.original'],{id:'finance.amount.original',inputMode:'decimal',start:draft.currency})}
        <output id="finance.amount.preview">{page.revision===revision && page.preview.map((line,i)=><span key={i}>{line}</span>)}</output>
        {foreign && <>
          {input('actualCNY',text['finance.amount.actualCNY'],{id:'finance.amount.cny',inputMode:'decimal',start:'¥'})}
          <details className="rate" key={draft.currency} open={!!draft.rate || undefined}>
            <summary>{text['finance.amount.referenceRate']}</summary>
            {input('rate',text['finance.amount.rate'],{inputMode:'decimal'})}
            {input('source',text['finance.amount.source'])}
            {reel('quoted',text['finance.amount.rateDate'])}
          </details>
        </>}
      </>}
      {options.member && choice('member',text['finance.deposit.member'])}
      {options.payment && choice('payment',text['finance.payment.title'])}
      {options.cardId && choice('cardId',text['finance.cards.title'])}
      {draft.date && (draft.fixedDate==='true' ? <small>{text['finance.field.date']} · {draft.date}</small> : reel('date',text['finance.field.date']))}
      {(expense||bill) && input('category',text['finance.field.category'])}
      {options.event && choice('event',text['finance.events.title'])}
      {(['expense','deposit','event'].includes(type) || (type==='opening'&&page.android)) && <textarea id="finance.notes" rows={3}
        placeholder={text['copy.guidance.daede9881787']} aria-label={text['copy.guidance.daede9881787']}
        value={draft.notes} onChange={e=>update('notes')(e.target.value)}/>}
      {bill && !editing && <>
        {day('day',text['finance.bill.day'])}
        {draft.day>28 && <small>{text['finance.bill.shortMonth']}</small>}
        {input('zone',text['finance.field.timeZone'])}
        {toggle('customStart',text['finance.bill.customStart'])}
        {draft.customStart==='true' && reel('start',text['finance.bill.startMonth'])}
        {toggle('specificTime',text['finance.bill.specificTime'])}
        {draft.specificTime==='true' && reel('time',text['finance.bill.time'],'time')}
      </>}
      {page.android && bill && editing && <div className="person">
        <Action onClick={()=>dispatch('forecast')}>{text['finance.bill.editOccurrence']}</Action>
        <Action onClick={()=>dispatch(page.active?'pause':'resume')}>
          {page.active?text['finance.bill.pause']:text['finance.bill.resume']}
        </Action>
      </div>}
      {!page.readOnly && editing && (expense||type==='event'||(page.android&&['bill','opening','deposit'].includes(type))) && <div className="person">
        {draft.status==='provisional' && <Action id="expense.confirm" onClick={()=>dispatch('reconcile')}>{text['finance.review.correct']}</Action>}
        {expense && (!page.android||draft.status==='provisional') && <Action onClick={()=>dispatch('skip')}>{text['finance.review.skipped']}</Action>}
        {remove([page.values.title,page.values.date,page.values.original,page.values.currency].filter(Boolean).join(' · '))}
      </div>}
      {type==='settings' && <>
        <div className="segments">
          <GlassTabs highlightClassName="selection" size="lg" aria-label={text['finance.cycle.scope']} options={[{value:'shared',label:text['finance.cycle.shared']},
            {value:'personal',label:text['finance.cycle.personal']}]} value={scope} onValueChange={update('scope')}/>
        </div>
        {day(scope+'Day',text['finance.cycle.startDay'])}
        {draft[scope+'Day']>28 && <small>{text['finance.cycle.guidance']}</small>}
        {input(scope+'Zone',text['finance.field.timeZone'])}
        {scope==='personal' && <>
          {toggle('salaryEnabled',text['finance.cycle.salaryDay'])}
          {draft.salaryEnabled==='true' && day('salaryDay',<span className="sr-only">{text['finance.cycle.salaryDay']}</span>)}
          {toggle('planEnabled',text['finance.cycle.depositDay'])}
          {draft.planEnabled==='true' && day('planDay',<span className="sr-only">{text['finance.cycle.depositDay']}</span>)}
        </>}
        {!page.android && toggle('notifications',text['finance.notifications.enable'])}
        <div className="person"><strong>{text['finance.cards.title']}</strong>
          <Action id="finance.card.new" onClick={()=>dispatch('card')}>{text['finance.cards.new']}</Action>
        </div>
      </>}
      {type==='card' && options.holder && <>
        {input('bank',text['finance.cards.bank'])}
        {input('name',text['finance.cards.name'])}
        {choice('holder',text['finance.cards.holder'])}
        {choice('kind',text['finance.cards.kind'])}
        {input('lastFour',text['finance.cards.lastFour'],{id:'finance.card.lastFour',inputMode:'numeric',maxLength:4})}
        {toggle('hasCurrency',text['finance.cards.optionalCurrency'])}
        {draft.hasCurrency==='true' && currency}
        {toggle('shared',text['finance.cards.shared'])}
        {draft.shared!=='true' && page.values.shared==='true' && <small>{text['finance.cards.privacy']}</small>}
      </>}
      {history && !page.rows.length && <p className="empty">{text['finance.empty.changes']}</p>}
      {page.rows.map(row=><section className="summary" key={row.id}>
        <strong>{row.title}</strong><small>{row.date}</small><p>{row.detail}</p>
        {row.editable==='true' && <div className="person">
          <Action onClick={()=>dispatch('card',row.id)}>{text['copy.action.051836569928']}</Action>
          {remove(row.title,row.id)}
        </div>}
      </section>)}
    </fieldset></div>
    {page.error && <p role="alert" id="finance.editor.error">{page.error}</p>}
    <footer>
      <Action id="sheet.cancel" disabled={page.busy} onClick={()=>send('cancel','',{token})}>
        {history?text['copy.action.3fd47edce45b']:text['copy.action.2cd0f3be8738']}
      </Action>
      {!history && <Action primary id="finance.save" disabled={invalid} onClick={()=>dispatch('save')}>{text['copy.action.a3030bf8f16d']}</Action>}
    </footer>
    {request && <ConfirmAction request={request} text={text} cancel={()=>confirm(null)} send={dispatch}/>}
  </div>
}
