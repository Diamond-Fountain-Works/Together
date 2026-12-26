import React, {useSyncExternalStore} from 'react'
import {House,CalendarCheck,Heart,Wallet,Link2,Settings,Ellipsis,Globe,Check,Plus} from 'lucide-react'
import {Action} from './Action'
import {GlassDropdownMenu as Menu, GlassDropdownMenuSeparator as Separator, GlassDropdownMenuTrigger as Trigger, GlassDropdownMenuContent as Actions, GlassDropdownMenuItem as Item} from './components/liquid-glass/glass-dropdown-menu'

const icons={Home:House,Plans:CalendarCheck,Wishes:Heart,Finances:Wallet,Connection:Link2,Settings}
function media(query){
  const match=matchMedia(query)
  const listen=fn=>{match.addListener(fn);return ()=>match.removeListener(fn)}
  return ()=>useSyncExternalStore(listen,()=>match.matches)
}
const useCompact=media('(max-width:719px)')
export const useNarrow=media('(max-width:480px)')

function createCommand(page,text){
  if(!(page.create||page.heading)||page.filter==='completed'||page.readOnly)return
  if(page.kind==='tasks')return ['task.new',text['copy.action.718e58cc20d6']]
  if(page.kind==='wishes'&&page.paired)return ['wish.grant.new',text['plans.action.addWishes']]
  if(page.kind==='finance')return ['finance.new',{
    reserves:text['finance.action.new.reserves'],expenses:text['finance.action.new.expenses'],bills:text['finance.action.new.bills']
  }[page.tab]]
}

export function Navigation({page,text,send,children}) {
  const mobile=useCompact(), narrow=useNarrow()
  const shell=page.shell
  const action=createCommand(page,text)
  if(!shell&&!page.heading&&!page.create)return children
  const secondary=shell&&mobile?shell.sections.slice(4):[]
  const inMenu=narrow&&['finance','tasks','wishes'].includes(page.kind)
  const ledger=page.kind==='finance'
  const more=shell?.changes||ledger&&page.desktop||inMenu&&secondary.length>0
  const link=({value,label})=>{
    const Icon=icons[value]
    const current=value===shell.current
    return <a key={value} href={'#'+value} id={'nav.'+value.toLowerCase()} aria-current={current?'page':undefined}
      aria-label={label} title={label} onClick={e=>{
        e.preventDefault()
        if(current) window.scrollTo(0,0)
        else send('navigate',value)
      }}>
      <Icon size={22} strokeWidth={current?2.25:1.8} aria-hidden="true"/><span>{label}</span>
    </a>
  }
  return <div className={shell?"app-frame":"standalone"}>
    {shell && <nav aria-label={shell.label}>{(mobile?shell.sections.slice(0,4):shell.sections).map(link)}
      {!mobile && page.kind!=='connection' && shell.state && <small><span className={shell.online?'online':'offline'}/>{shell.state}</small>}
    </nav>}
    <div className="app-pane">
      <header className="app-toolbar">
        {(shell?.title||page.heading) && <h2 className={page.kind==='home'?'wordmark':undefined}>{shell?.title??page.heading}</h2>}
        {action && <Action primary id={action[0]} aria-label={action[1]} title={action[1]}
          onClick={()=>send('create',page.tab??'')}><Plus aria-hidden="true" size={18}/><span>{action[1]}</span></Action>}
        {!inMenu && secondary.map(link)}
        {page.language && <Menu>
          <Trigger asChild><button id="settings.language" aria-label={page.languageLabel}><Globe size={21}/></button></Trigger>
          <Actions align="end">
            {page.languages.map(({tag,label})=><Item id={'language.'+tag} key={tag} onSelect={()=>send('language',tag)}>
              {label}{tag===page.language && <Check size={16}/>}
            </Item>)}
          </Actions>
        </Menu>}
        {more && <Menu>
          <Trigger asChild><button aria-label={text['navigation.more']} id="app.actions"><Ellipsis size={22}/></button></Trigger>
          <Actions align="end">
            {page.kind==='finance' && <Item id="finance.settings" onSelect={()=>send('settings')}>{text['finance.action.settings']}</Item>}
            {ledger && (shell?.devices || !shell) && <Item id="finance.changes" onSelect={()=>send('changes')}>{text['finance.action.changes']}</Item>}
            {inMenu&&secondary.map(({value,label})=>{
              const Icon=icons[value]
              return <Item key={value} id={'nav.'+value.toLowerCase()} onSelect={()=>send('navigate',value)}><Icon size={18}/>{label}</Item>
            })}
            {shell?.changes && (ledger||inMenu) && <Separator/>}
            {shell && ['gift','gifts','changes','devices','advisor','whatsNew'].map(name=>shell[name] && <Item id={'menu.'+name} key={name} onSelect={()=>send('menu',name)}>{shell[name]}</Item>)}
          </Actions>
        </Menu>}
      </header>
      {children}
    </div>
  </div>
}
