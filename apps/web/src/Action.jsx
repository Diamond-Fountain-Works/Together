import React from 'react'
import {Ellipsis} from 'lucide-react'
import {GlassDropdownMenuTrigger} from './components/liquid-glass/glass-dropdown-menu'
import {GlassButton} from './components/liquid-glass/glass-button'

import {GlassDialog, GlassDialogContent, GlassDialogTitle, GlassDialogDescription,
  GlassDialogFooter, GlassDialogClose} from './components/liquid-glass/glass-dialog'

export function Action({primary=false,children,...props}) {
  return <GlassButton size="lg" pull={false} material={primary?'tinted':'clear'}
    className={primary?'primary bg-[#ae335a] text-white':'secondary'} {...props}>
    {children}
  </GlassButton>
}

export function RowMenuButton({label}) {
  return <GlassDropdownMenuTrigger asChild>
    <button className="options" aria-label={label}><Ellipsis size={19} aria-hidden="true"/></button>
  </GlassDropdownMenuTrigger>
}

export function ConfirmAction({request, cancel, send, text}) {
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
