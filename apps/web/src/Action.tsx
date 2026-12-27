import React from 'react'
import type {Send,Labels,Confirmation} from './bridge'
import {Ellipsis} from 'lucide-react'
import {GlassDropdownMenuTrigger} from './components/liquid-glass/glass-dropdown-menu'
import {GlassButtonGroup, GlassButtonGroupItem} from './components/liquid-glass/glass-button-group'
import {GlassButton} from './components/liquid-glass/glass-button'

import {GlassDialog, GlassDialogContent, GlassDialogTitle, GlassDialogDescription,
  GlassDialogFooter, GlassDialogClose} from './components/liquid-glass/glass-dialog'

const InGroup=React.createContext(false)

export function Action({primary=false,plain=false,className='',children,...props}:Pick<React.ButtonHTMLAttributes<HTMLButtonElement>,'children'|'id'|'type'|'className'|'disabled'|'title'|'aria-label'>&{
  onClick?:()=>void,
  primary?:boolean,plain?:boolean,icon?:React.ReactNode,iconPosition?:'start'|'end'
}) {
  if(React.useContext(InGroup))return <GlassButtonGroupItem className={className} {...props}>{children}</GlassButtonGroupItem>
  if(plain) return <button type="button" className={'plain-command '+className} {...props}>{children}</button>
  return <GlassButton size="lg" pull={false} material="tinted"
    className={(primary?'primary ':'secondary ')+className} {...props}>{children}</GlassButton>
}

// A shared lens is reserved for short actions on the same object.
export function Commands({label,children}:{label:string,children:React.ReactNode}) {
  const items=React.Children.toArray(children)
  if(items.length<2)return items
  return <GlassButtonGroup size="lg" material="tinted" className="commands" aria-label={label}>
    <InGroup.Provider value={true}>{items}</InGroup.Provider>
  </GlassButtonGroup>
}

export function RowMenuButton({label}:{label:string}) {
  return <GlassDropdownMenuTrigger className="options" aria-label={label}><Ellipsis size={19} aria-hidden="true"/></GlassDropdownMenuTrigger>
}

export function ConfirmAction({request, cancel, send, text}:{request:Confirmation,cancel:()=>void,send:Send,text:Labels}) {
  return <GlassDialog alert open={!!request} onOpenChange={open=>{if(!open) cancel()}}>
    <GlassDialogContent>
      <GlassDialogTitle>{request?.label}</GlassDialogTitle>
      <GlassDialogDescription className="break-words">{request?.subject}</GlassDialogDescription>
      <GlassDialogFooter>
        <GlassDialogClose>{text['copy.action.2cd0f3be8738']}</GlassDialogClose>
        <GlassDialogClose variant="destructive" onClick={()=>{
          if(request) send(request.action,request.id,request.fields)
        }}>{request?.label}</GlassDialogClose>
      </GlassDialogFooter>
    </GlassDialogContent>
  </GlassDialog>
}
