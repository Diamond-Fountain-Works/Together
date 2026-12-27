import {GiftEditor,OpenedGift} from './Gift'
import {Devices} from './Devices'
import {FinanceEditor} from './FinanceEditor'
import {PlanEditor, GrantDetail} from './PlanEditor'
import {Finance} from './Finance'
import {Connection} from './Connection'
import {SetupStep} from './SetupStep'
import {History, SealedGift} from './History'
import {Search,X} from 'lucide-react'
import {Navigation} from './Navigation'
import {useNarrow} from './display'
import {Home, Settings, Account} from './Profiles'
import React, {useEffect, useMemo, useRef, useState, useSyncExternalStore} from 'react'
import {GlassTabs} from './components/liquid-glass/glass-tabs'
import {Action, ConfirmAction, RowMenuButton} from './Action'
import {GlassButton} from './components/liquid-glass/glass-button'
import {GlassInput} from './components/liquid-glass/glass-input'
import {GlassDropdownMenu as Menu, GlassDropdownMenuContent as Actions, GlassDropdownMenuItem as Item} from './components/liquid-glass/glass-dropdown-menu'

import type {WorkspaceController,Confirmation,ScreenProps,Send,Page,Labels} from './bridge'
import {useVisibleRows} from './useVisibleRows'

type TaskRow={id:string,title:string,notes:string,details:string[],scheduled?:boolean,flexible?:boolean}
type WishRow={id:string,date:string,title:string,names:string,notes:string,balance:string}

function Empty({children, action, label, id}:{children:React.ReactNode,action:(()=>void)|null,label:string,id?:string}) {
  return <div id={id} className="empty" role="status">
    <p>{children}</p>
    {action && <Action primary onClick={action}>{label}</Action>}
  </div>
}

function Tasks({page, text, send, confirm}:ScreenProps<{anchor?:string,rows:TaskRow[],readOnly?:boolean,empty:string,filter:string}>) {
  const narrow=useNarrow()
  const [expanded,setExpanded]=useState(false)
  const toggle=useRef<HTMLButtonElement>(null)
  const [search, update] = useState('')
  const searching=expanded||!!search
  const searchLabel=text['copy.guidance.5d02c355dcc5']
  function closeSearch(){
    if(search) update('')
    setExpanded(false)
    toggle.current?.focus()
  }
  const matches = useMemo(()=>{
    const q = search.toLocaleLowerCase()
    return q ? page.rows.filter(r => [r.title, r.notes].some(v => v.toLocaleLowerCase().includes(q))) : page.rows
  },[search, page.rows])
  const {rows,more}=useVisibleRows<TaskRow>(matches,search+'|'+page.filter,page.anchor)
  const done = page.filter === 'completed'
  const clear = text['plans.action.clearSearch']
  return <>
    <div className="filters">
      <div id="plans.taskFilter">
        <GlassTabs highlightClassName="selection" aria-label={text['plans.filter.label']} size="lg"
          options={[{value:'pending',label:text['plans.filter.pending']},{value:'completed',label:text['nav.completed']}]}
          value={page.filter} onValueChange={value=>send('filter',value)}/>
      </div>
      {narrow && <GlassButton size="lg" pull={false} material="tinted" className="search-toggle secondary" ref={toggle} id="plans.searchToggle"
        aria-label={searching?clear:searchLabel} aria-expanded={searching}
        onClick={searching?closeSearch:()=>setExpanded(true)}>
        {searching?<X size={20}/>:<Search size={20}/>}
      </GlassButton>}
      {(!narrow||searching) && <div className="search">
        <GlassInput start={!narrow && <Search size={18} aria-hidden="true"/>} value={search} onValueChange={update} clearable={!narrow} clearLabel={clear} size="lg" autoFocus={narrow&&expanded}
          onKeyDown={e=>{if(narrow&&e.key==='Escape'&&!e.nativeEvent.isComposing)closeSearch()}}
          id="plans.taskSearch" aria-label={searchLabel} placeholder={searchLabel}/>
      </div>}
    </div>
    {!rows.length && <Empty id="plans.tasks.empty" label={search ? clear : text['plans.action.viewPending']}
      action={search ? null : done ? ()=>send('filter','pending') : null}>
      {search ? text['plans.empty.search'] : page.empty}
    </Empty>}
    <ul>{rows.map(row=>{
      const toggle = text[row.scheduled?'copy.guidance.cdbeaea998d1':'copy.guidance.91b5dcb6e512']
      return <li className="entry" key={row.id} id={row.id}>
        <button id={'task.toggle.'+row.id} className="toggle" title={toggle} disabled={row.scheduled || page.readOnly}
          aria-label={toggle+' · '+row.title} aria-pressed={done} onClick={()=>send('toggle',row.id)}>
          <svg width="24" height="24" viewBox="0 0 24 24" aria-hidden="true" fill="none" stroke="currentColor" strokeWidth="1.6">
            <circle cx="12" cy="12" r="10" fill={done?'currentColor':'none'}/>
            {done ? <path stroke="var(--surface)" d="M7 12l3 3 7-7"/> : row.scheduled && <path d="M12 6v6l4 2"/>}
          </svg>
        </button>
        <button className="subject" id={'task.open.'+row.id} onClick={()=>send('open',row.id)}>
          <strong>{done?<s>{row.title}</s>:row.title}</strong>
          {row.notes && <span className="notes">{row.notes}</span>}
          {row.details.length>0 && <small>{row.details.join(' · ')}</small>}
        </button>
        <Menu>
          <RowMenuButton label={text['navigation.more']+' · '+row.title}/>
          <Actions align="end">
            <Item onSelect={()=>send('open',row.id)}>{text['copy.action.051836569928']}</Item>
            {row.flexible && <Item onSelect={()=>send('next',row.id)}>{text['copy.status.626ba31a7939']}</Item>}
            <Item id={'task.delete.'+row.id} destructive disabled={page.readOnly} onSelect={()=>confirm({action:'delete',id:row.id,label:text['copy.action.29dfebea0fda'],subject:row.title})}>{text['copy.action.29dfebea0fda']}</Item>
          </Actions>
        </Menu>
      </li>
    })}</ul>{more}
  </>
}

function Wishes({page, text, send}:ScreenProps<{anchor?:string,paired:boolean,rows:WishRow[],
  directions:Record<string,string>[],conflicts:string[]}>) {
  const firstOnDate=page.anchor ? page.rows.find(row=>row.date===page.anchor)?.id : undefined
  const {rows,more}=useVisibleRows<WishRow>(page.rows,page.anchor,firstOnDate)
  return <>
    {!page.paired ? <Empty action={()=>send('connect')} label={text['nav.connection']}>{text['plans.empty.unpairedWishes']}</Empty> :
      <>
        <div className="directions">{page.directions.map((d,i)=>
          <details className="fold" key={i}>
            <summary>
              <span><strong>{d.title}</strong>{d.names && <small>{d.names}</small>}</span>
              <span className="balance">{text['status.grant.remaining']} <b>{d.remaining}</b></span>
            </summary>
            <dl>{['total','fulfilled'].map(key=>
              <div key={key}><dt>{text['status.grant.'+key]}</dt><dd>{d[key]}</dd></div>)}</dl>
          </details>)}</div>
        {page.rows.length>0 && <h3>{text['copy.status.47ada653c100']}</h3>}
        {!page.rows.length && <p>{text['copy.empty_state.2dfc21ff5af0']}</p>}
      </>}
    {rows.map((row,i)=><React.Fragment key={row.id}>
      {page.rows[i-1]?.date!==row.date && <h4 id={row.date}>{row.date}</h4>}
      <button id={'wish.grant.open.'+row.id} className="entry grant" onClick={()=>send('grant', row.id)}>
        <span className="subject"><strong>{row.title}</strong><small>{row.names}</small>{row.notes && <small>{row.notes}</small>}</span>
        <small>{row.balance}</small><span aria-hidden="true">›</span>
      </button>
    </React.Fragment>)}
    {more}
    {page.conflicts.length>0 && <aside role="alert">
      <strong>{text['copy.status.b29a53070d95']}</strong>
      {page.conflicts.map((reason,i)=><p key={i}>{reason}</p>)}
    </aside>}
  </>
}

function Loading({page}:{page:{error?:string,state:string}}){
  return <div className="empty" role="status"><p>{page.state}</p>{page.error?<p>{page.error}</p>:<progress/>}</div>
}

class PageBoundary extends React.Component<{page:Page,text:Labels,children:React.ReactNode}> {
  state = {failed:false,page:this.props.page}
  static getDerivedStateFromError(){return {failed:true}}
  static getDerivedStateFromProps({page}:{page:Page},state:{page:Page}){
    return page===state.page ? null : {failed:false,page}
  }
  render(){
    const {children,text}=this.props
    return this.state.failed ? <div role="alert" className="empty">{text['workspace.invalidPage']}</div> : children
  }
}

export function Workspace({controller}:{controller:WorkspaceController}) {
  const {page,text}=useSyncExternalStore(controller.subscribe,controller.snapshot)
  const send=useMemo(()=>controller.forPage(page),[controller,page.kind,page.token,page.filter,page.kind==='sealedGift'?page.id:null])
  return <PageBoundary page={page} text={text}><Navigation page={page} text={text} send={send}>
    <WorkspaceContent key={page.token??page.kind} send={send} page={page} text={text}/>
  </Navigation></PageBoundary>
}

function WorkspaceContent({send,page,text}:{send:Send,page:Page,text:Labels}) {
  const [request,confirm] = useState<Confirmation|null>(null)
  useEffect(()=>{
    const anchor = page.anchor && document.getElementById(page.anchor)
    if (anchor) anchor.scrollIntoView()
    else window.scrollTo(0,0)
  },[page.kind,page.filter,page.tab])
  const Screen = {giftEditor:GiftEditor,openedGift:OpenedGift,devices:Devices,setupProfile:SetupStep,setupConnection:SetupStep,sealedGift:SealedGift,giftHistory:History,changes:History,loading:Loading,account:Account,financeEditor:FinanceEditor,tasks:Tasks, wishes:Wishes, home:Home, settings:Settings, connection:Connection, finance:Finance, editor:PlanEditor, grantDetail:GrantDetail} satisfies Record<Page["kind"],React.ElementType>
  const ActiveScreen=Screen[page.kind] as React.ComponentType<ScreenProps<Page>>
  return <article className="workspace" data-page={page.kind}>
    <ActiveScreen key={page.token??page.type??page.kind} page={page} text={text} send={send} confirm={confirm}/>
    {request && <ConfirmAction request={request} cancel={()=>confirm(null)} text={text} send={send}/>}
  </article>
}
