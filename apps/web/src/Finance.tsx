import React, {useState} from 'react'
import {useVisibleRows} from './useVisibleRows'
import {RowMenuButton} from './Action'
import {ListFilter, Search} from 'lucide-react'
import {GlassTabs} from './components/liquid-glass/glass-tabs'
import {GlassInput} from './components/liquid-glass/glass-input'
import {GlassSelect} from './components/liquid-glass/glass-select'
import {GlassDropdownMenu, GlassDropdownMenuTrigger, GlassDropdownMenuContent, GlassDropdownMenuItem} from './components/liquid-glass/glass-dropdown-menu'

import type {ScreenProps,ChoiceOption} from './bridge'
type Ledger = {categories:string[],cycles:{title:string,period:string,summary:string}[],dismissLabel?:string,
  empty:string,end:string,events:{id:string,title:string}[],filters:{action:string,label:string,options:ChoiceOption[],value:string}[],
  period:string,readOnly:boolean,reminderTitle?:string,reminders:{id:string,kind:string,title:string,detail:string}[],
  reviewLabel:string,rows:LedgerRow[],search:string,searchLabel?:string,spending:LedgerRow[],start:string,
  statistics:{label:string,amount:string}[],tab:string}
type LedgerRow={id:string,action:string,title:string,detail:string,amount:string,status:string,menu:("revoke"|"pause"|"resume"|"terminate")[]}

function Entries({rows,scope,text,send,confirm}:Omit<ScreenProps<Ledger>,'page'> & {rows:LedgerRow[],scope:string}) {
  const menu = {revoke:text['copy.action.926a50b98ece'],pause:text['finance.bill.pause'],
    resume:text['finance.bill.resume'],terminate:text['finance.bill.terminate']}
  const visible=useVisibleRows<LedgerRow>(rows,scope)
  return <>{visible.rows.map(row=><div key={row.id} className="entry ledger">
    <button className="ledger-item" id={'finance.record.'+row.id} disabled={!row.action} onClick={()=>send(row.action,row.id)}>
      <span className="subject"><strong>{row.title}</strong><small>{row.detail}</small></span>
      <span className="amount"><b>{row.amount}</b><small>{row.status}</small></span>
    </button>
    {row.menu.length>0 && <GlassDropdownMenu>
      <RowMenuButton label={text['navigation.more']+' · '+row.title}/>
      <GlassDropdownMenuContent align="end">{row.menu.map(action=>
        <GlassDropdownMenuItem key={action} destructive={action==='terminate'||action==='revoke'} onSelect={()=>{
          if(action==='terminate'||action==='revoke') confirm({action,id:row.id,label:menu[action],subject:row.title+' · '+row.amount})
          else send(action,row.id)
        }}>{menu[action]}</GlassDropdownMenuItem>
      )}</GlassDropdownMenuContent>
    </GlassDropdownMenu>}
  </div>)}{visible.more}</>
}

function Filters({page,text,send}:Omit<ScreenProps<Ledger>,'confirm'>) {
  const [search,setSearch] = useState(page.search)
  const label=page.searchLabel??text['finance.expenses.search']
  const filters=page.filters??[]
  const active=filters.filter(f=>f.value!=='all')
    .map(f=>f.options.find(o=>o.value===f.value)?.label).filter(Boolean)
  if(page.tab==='expenses'&&search)active.push(search)
  return <details className="fold finance-filters">
    <summary id="finance.filters">
      <ListFilter size={18} aria-hidden="true"/>{text['copy.guidance.b5f15473fdc0']}
      {active.length>0 && <small>{active.join(' · ')}</small>}
    </summary>
    <div className="facets">
    {filters.map(f=><GlassSelect key={f.action} options={f.options} label={f.label} value={f.value}
      onValueChange={v=>{if(v!=null)send(f.action,v)}}/>)}
    {page.tab==='expenses' && <>
    {page.start && <>
      <label>{text['finance.period.from']}<input type="date" value={page.start} onChange={e=>send('start',e.target.value)}/></label>
      <label>{text['finance.period.to']}<input type="date" value={page.end} onChange={e=>send('end',e.target.value)}/></label>
    </>}
    <GlassInput start={<Search size={18} aria-hidden="true"/>} value={search} onValueChange={value=>{setSearch(value);send('search',value)}} size="lg"
      placeholder={label} aria-label={label} clearLabel={text['plans.action.clearSearch']}/>
    <GlassDropdownMenu>
      <GlassDropdownMenuTrigger>{text['finance.events.title']}</GlassDropdownMenuTrigger>
      <GlassDropdownMenuContent>
        <GlassDropdownMenuItem disabled={page.readOnly} onSelect={()=>send('event')}>{text['finance.events.new']}</GlassDropdownMenuItem>
        {page.events.map(event=><GlassDropdownMenuItem key={event.id} onSelect={()=>send('event',event.id)}>{event.title}</GlassDropdownMenuItem>)}
      </GlassDropdownMenuContent>
    </GlassDropdownMenu>
    </>}
  </div></details>
}

export function Finance({page, text, send, confirm}:ScreenProps<Ledger>) {
  const scope=JSON.stringify([page.tab,page.search,page.start,page.end,page.filters?.map(f=>f.value)])
  const tabs = [{value:'reserves',label:text['finance.tab.reserves']},
    {value:'expenses',label:text['finance.tab.expenses']},{value:'bills',label:text['finance.tab.bills']}]
  const reminderActions: Record<string,Record<string,string>> = {
    review:{review:page.reviewLabel},
    reconcile:{reconcile:text['finance.review.correct'],modify:text['finance.review.modify'],skip:text['finance.review.skipped']},
    plannedDeposit:{planned:text['finance.action.new.reserves']},
    forecast:{occurrence:text['finance.bill.editOccurrence']}
  }
  return <>
    <div className="segments" id="finance.tabs">
      <GlassTabs highlightClassName="selection" size="lg" aria-label={text['finance.title']} options={tabs} value={page.tab} onValueChange={v=>send('tab',v)}/>
    </div>
    {page.reminders.length>0 && <details className="reminders fold">
      <summary>{page.reminderTitle??text['finance.reminder.count'].replace('%@',String(page.reminders.length))}</summary>
      {page.reminders.map(r=><section key={r.id}>
        <strong>{r.title}</strong><p>{r.detail}</p>
        <div className="person">
          {Object.entries(reminderActions[r.kind]).map(([key,label])=>
            <button key={key} onClick={()=>send(key,r.id)}>{label}</button>)}
          <button onClick={()=>send('dismiss',r.id)}>{page.dismissLabel??text['copy.action.3fd47edce45b']}</button>
        </div>
      </section>)}
    </details>}
    {(page.filters?.length>0 || page.tab==='expenses') && <Filters key={page.tab} page={page} text={text} send={send}/>}
    {page.period && <small>{page.period}</small>}
    {page.statistics.length>0 && <dl className="totals">
      {page.statistics.map((stat,i)=><div key={i}><dt>{stat.label}</dt><dd>{stat.amount}</dd></div>)}
    </dl>}
    {page.categories.length>0 && <small>{page.categories.join(' · ')}</small>}
    {page.cycles.map((c,i)=><details className="fold cycle" key={i}>
      <summary><strong>{c.title}</strong> <small>{c.period}</small></summary><p>{c.summary}</p>
    </details>)}
    {page.tab==='reserves' && <div className="person ledger-heading">
      <strong>{text['finance.reserves.history']}</strong>
      <button disabled={page.readOnly} onClick={()=>send('opening')}>{text['finance.reserves.opening']}</button>
    </div>}
    {!page.rows.length && <div className="empty" role="status">{page.empty}</div>}
    <Entries scope={scope} confirm={confirm} rows={page.rows} text={text} send={send}/>
    {page.spending.length>0 && <>
      <div className="person">
        <strong>{text['finance.reserves.spending']}</strong>
        <button onClick={()=>send('spending')}>{text['finance.action.allExpenses']}</button>
      </div>
      <Entries scope={scope} confirm={confirm} rows={page.spending} text={text} send={send}/>
    </>}
  </>
}
