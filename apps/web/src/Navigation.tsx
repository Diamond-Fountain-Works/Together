import React from 'react'
import {useCompact,useNarrow} from './display'
import {House,CalendarCheck,Heart,Wallet,Link2,Settings,Ellipsis,Globe,Plus,SlidersHorizontal,History,Gift,Mail,MonitorSmartphone,Info,MessageCircle} from 'lucide-react'
import {Action} from './Action'
import {GlassMenu as Menu, GlassMenuSeparator as Separator, GlassMenuTrigger as Trigger, GlassMenuContent as Actions,
  GlassMenuItem as Item, GlassMenuRadioGroup, GlassMenuRadioItem} from './components/liquid-glass/glass-menu'
import {GlassTabBar, GlassTabBarPanel} from './components/liquid-glass/glass-tab-bar'

const menuIcons={gift:Gift,gifts:Mail,changes:History,devices:MonitorSmartphone,advisor:MessageCircle,whatsNew:Info}
const icons={Home:House,Plans:CalendarCheck,Wishes:Heart,Finances:Wallet,Connection:Link2,Settings}
import type {Page,Send,Labels,ChoiceOption} from './bridge'
type Shell={sections:ChoiceOption[],current:string,title:string,label:string,state?:string,online?:boolean}
  & Partial<Record<keyof typeof menuIcons,string>>
type NavPage=Page & {shell?:Shell,create?:boolean,heading?:string,paired?:boolean,desktop?:boolean,readOnly?:boolean,
  language?:string,languageLabel?:string,languages?:{tag:string,label:string}[]}
function createCommand(page:NavPage,text:Labels){
  if(!(page.create||page.heading)||page.filter==='completed'||page.readOnly)return
  if(page.kind==='tasks')return ['task.new',text['copy.action.718e58cc20d6']]
  if(page.kind==='wishes'&&page.paired)return ['wish.grant.new',text['plans.action.addWishes']]
  if(page.kind==='finance')return ['finance.new',{
    reserves:text['finance.action.new.reserves'],expenses:text['finance.action.new.expenses'],bills:text['finance.action.new.bills']
  }[page.tab as 'reserves'|'expenses'|'bills']]
}

export function Navigation({page,text,send,children}:{page:NavPage,text:Labels,send:Send,children:React.ReactNode}) {
  const mobile=useCompact(), narrow=useNarrow()
  const shell=page.shell
  const action=createCommand(page,text)
  if(!shell&&!page.heading&&!page.create)return children
  const secondary=shell&&mobile?shell.sections.slice(4):[]
  const inMenu=narrow&&['finance','tasks','wishes'].includes(page.kind)
  const ledger=page.kind==='finance'
  const more=shell?.changes||ledger&&page.desktop||inMenu&&secondary.length>0
  const link=({value,label}:ChoiceOption)=>{
    const Icon=icons[value as keyof typeof icons]
    const current=value===shell?.current
    return <a key={value} href={'#'+value} id={'nav.'+value.toLowerCase()} aria-current={current?'page':undefined}
      aria-label={label} title={label} onClick={e=>{
        e.preventDefault()
        if(current) window.scrollTo(0,0)
        else send('navigate',value)
      }}>
      <Icon size={22} strokeWidth={current?2.25:1.8} aria-hidden="true"/><span>{label}</span>
    </a>
  }
  const pane=<div className="app-pane">
      <header className="app-toolbar">
        {(shell?.title||page.heading) && <h2 className={page.kind==='home'?'wordmark':undefined}>{shell?.title??page.heading}</h2>}
        {action && <Action icon={<Plus aria-hidden="true" size={18}/>} iconPosition="start" id={action[0]} aria-label={action[1]} title={action[1]}
          onClick={()=>send('create',page.tab??'')}><span className="create-label">{action[1]}</span></Action>}
        {!inMenu && secondary.map(link)}
        {page.language && <Menu>
          <Trigger className="tool-icon" id="settings.language" aria-label={page.languageLabel}><Globe size={21}/></Trigger>
          <Actions align="end">
            <GlassMenuRadioGroup value={page.language} onValueChange={tag=>send('language',tag)}>
              {page.languages?.map(({tag,label})=><GlassMenuRadioItem id={'language.'+tag} key={tag} value={tag}>{label}</GlassMenuRadioItem>)}
            </GlassMenuRadioGroup>
          </Actions>
        </Menu>}
        {more && <Menu>
          <Trigger className="tool-icon" aria-label={text['navigation.more']} id="app.actions"><Ellipsis size={22}/></Trigger>
          <Actions align="end">
            {page.kind==='finance' && <Item id="finance.settings" onSelect={()=>send('settings')}><SlidersHorizontal size={18}/>{text['finance.action.settings']}</Item>}
            {ledger && (shell?.devices || !shell) && <Item id="finance.changes" onSelect={()=>send('changes')}><History size={18}/>{text['finance.action.changes']}</Item>}
            {inMenu&&secondary.map(({value,label})=>{
              const Icon=icons[value as keyof typeof icons]
              return <Item key={value} id={'nav.'+value.toLowerCase()} onSelect={()=>send('navigate',value)}><Icon size={18}/>{label}</Item>
            })}
            {shell?.changes && (ledger||inMenu) && <Separator/>}
            {shell && Object.entries(menuIcons).map(([name,Icon])=>shell[name as keyof typeof menuIcons] &&
              <Item id={'menu.'+name} key={name} onSelect={()=>send('menu',name)}><Icon size={18}/>{shell[name as keyof typeof menuIcons]}</Item>)}
          </Actions>
        </Menu>}
      </header>
      {children}
    </div>
  if(!shell)return <div className="standalone">{pane}</div>
  if(!mobile)return <div className="app-frame">
    <nav aria-label={shell.label}>{shell.sections.map(link)}
      {page.kind!=='connection' && shell.state && <small><span className={shell.online?'online':'offline'}/>{shell.state}</small>}
    </nav>
    {pane}
  </div>

  const items=shell.sections.slice(0,4).map(({value,label})=>{
    const Icon=icons[value as keyof typeof icons]
    return {value,label,id:'nav.'+value.toLowerCase(),icon:<Icon strokeWidth={1.8}/>}
  })
  const main=items.some(item=>item.value===shell.current)
  return <div className="app-frame">
    <GlassTabBar items={items} value={shell.current} aria-label={shell.label}
      className="dock" onValueChange={value=>send('navigate',value)}>
      {items.map(({value})=><GlassTabBarPanel key={value} value={value} keepMounted={false}>
        {value===shell.current && pane}
      </GlassTabBarPanel>)}
    </GlassTabBar>
    {!main && pane}
  </div>
}
