import {useTheme} from './display'
import {Identity} from './Profiles'
import {Switch} from './components/liquid-glass/controls/Switch'
import React, {useEffect,useState} from 'react'
import {Action,Commands} from './Action'
import {Checkbox} from './components/liquid-glass/controls/Checkbox'

import type {ChoiceOption,ScreenProps} from './bridge'
export type ConnectionPage = {
  busy:boolean,canCancel?:boolean,canCancelVerification?:boolean,canJoin?:boolean,canRetryConnection?:boolean,canVerify?:boolean,
  codeLabel?:string,confirmLabel?:string,confirmRevoke:string,conflicts?:string[],copyLabel?:string,createLabel?:string,
  devices?:{id:string,name:string,status:string,fingerprint:string,revoke:boolean}[],devicesTitle:string,enroll?:string,
  error?:string,expires?:string,failed?:boolean,fingerprint:string,guidance?:string,identity?:ChoiceOption[],invitation?:string,
  invitationLimit?:number,invited?:boolean,joinLabel?:string,name?:string,offline?:boolean,offlineLabel?:string,
  online:boolean,pairError?:string,paired:boolean,partner?:string,paste?:{id:string,value:string},pasteLabel?:string,
  path?:string,persistence?:string,recovery?:boolean,relay?:boolean,retry:string,revoke:string,showPath?:boolean,
  state:string,success?:string,transfers:{name:string,fraction:number,status:string,error?:string}[],unavailable?:boolean,
  verification?:string,verifyLabel?:string,waiting?:string
}
function Verify({page, text, send}:Omit<ScreenProps<ConnectionPage>,'confirm'>) {
  const theme=useTheme()
  const [verified,setVerified] = useState(false)
  const confirm = (action:string)=>send(action,page.verification,{fingerprint:page.fingerprint,verified:String(verified)})
  return <>

    <strong>{page.name}</strong>
    {page.relay && <small>{text['copy.status.3ebca10fcb10']}</small>}
    <code id="pairing.verificationCode">{page.verification}</code>
    <small className="fingerprint">{page.fingerprint}</small>
    <Checkbox size="lg" disabled={page.canVerify===false} checked={verified} onChange={setVerified} color="#ae335a"
      theme={theme}
      label={page.verifyLabel??text['copy.guidance.9132a75101e9']}/>
    <div className="person">
      {page.canCancelVerification !== false && <Action plain id="pairing.cancel" onClick={()=>confirm('cancel')}>{text['copy.action.2cd0f3be8738']}</Action>}
      <Action id="pairing.confirm" primary disabled={!verified||page.canVerify===false}
        onClick={()=>confirm('verify')}>{page.confirmLabel??text['copy.action.2fd9629c1a44']}</Action>
    </div>
  </>
}

export function Connection({page,text,send,confirm}:ScreenProps<ConnectionPage>) {
  const theme=useTheme()
  const [invitation,setInvitation] = useState('')
  const placeholder = page.codeLabel??text['copy.guidance.c8b56dca7aed']
  useEffect(()=>{if(page.paste) setInvitation(page.paste.value)},[page.paste?.id])
  useEffect(()=>{if(page.paired||page.verification) setInvitation('')},[page.paired,page.verification])
  const disabled = page.busy||page.canJoin===false
  return <div className="preferences connection">
    <strong id="connection.state"><span className={page.online?'online':'offline'}/>{page.state}</strong>
    {page.error && <aside role="alert">{page.error}</aside>}
    {page.pairError && <aside id="partner.error" role="alert">{page.pairError}</aside>}
    {page.canRetryConnection && page.error && <Action onClick={()=>send('reconnect')}>{page.retry}</Action>}
    {page.success && <strong role="status">♥ {page.success}</strong>}
    {page.conflicts?.map((message,i)=><aside role="alert" key={i}>{message}</aside>)}
    {page.paired || page.unavailable ? null : page.verification ? <Verify key={JSON.stringify([page.verification,page.fingerprint,page.canVerify])} page={page} text={text} send={send}/> :
      page.partner!=null ? <>
        <strong>{page.partner}</strong>
        <Commands label={page.partner}>
          <Action disabled={page.recovery} onClick={()=>send('reconnect')}>{text['copy.action.68891ab35cab']}</Action>
          <Action disabled={!page.online} onClick={()=>send('sync')}>{text['copy.action.dcfe516d1114']}</Action>
          {!page.relay && <Action disabled={!page.online} onClick={()=>send('disconnect')}>{text['native.connection.disconnect']}</Action>}
        </Commands>
        <div>{page.persistence}<small>{page.path}</small></div>
      </> : <>
        <Action id="partner.create" disabled={disabled} primary onClick={()=>send('invite')}>
          {page.createLabel??text['copy.action.1032f5e75333']}
        </Action>
        {page.invitation && <>
          <code className="invitation">{page.invitation}</code>
          <small>{page.expires}</small>
          <Commands label={page.state}>
            <Action onClick={()=>send('copy',page.invitation)}>{page.copyLabel??text['copy.action.52c229c10699']}</Action>
            {page.canCancel && <Action onClick={()=>send('cancelInvite',page.invitation)}>{text['copy.action.2cd0f3be8738']}</Action>}
          </Commands>
        </>}
        {page.invited && <>
          <div>{text['native.pairing.contactReady']}<small>{page.expires}</small></div>
          <Commands label={page.state}>
            <Action onClick={()=>send('copy')}>{text['copy.action.52c229c10699']}</Action>
            <Action onClick={()=>send('cancelInvite')}>{text['copy.action.2cd0f3be8738']}</Action>
          </Commands>
        </>}
        <textarea id="partner.codeInput" disabled={disabled} maxLength={page.invitationLimit} rows={invitation.length>36?3:1} autoCapitalize="none" autoComplete="off" spellCheck={false} aria-label={placeholder}
          value={invitation} placeholder={placeholder} onChange={e=>setInvitation(e.target.value)}/>
        <div className="person join-actions">{page.pasteLabel && <Action plain onClick={()=>send('paste')}>{page.pasteLabel}</Action>}
        <Action id="partner.join" disabled={disabled||!invitation.trim()} onClick={()=>send('join',invitation)}>{page.joinLabel??text['copy.action.d8392ef9f3fb']}</Action></div>
      </>}
    {page.waiting && <small role="status">{page.waiting}</small>}
    {page.showPath && page.path && <small>{page.path}</small>}
    {page.offline!=null && <Switch theme={theme}
      color="#ae335a" label={page.offlineLabel} checked={page.offline} onChange={value=>send('offline',String(value))}/>}
    {page.devices && page.devices.length>0 && <div className="devices">
      <strong>{page.devicesTitle}</strong>
      {page.devices.map(d=><details className="fold" key={d.id}>
        <summary><strong>{d.name}</strong><small>{d.status}</small></summary>
        <small className="fingerprint">{d.fingerprint}</small>
        {d.revoke && <Action onClick={()=>confirm({id:d.id,action:'revoke',label:page.revoke,
          fields:{fingerprint:d.fingerprint},subject:[d.name,d.fingerprint,page.confirmRevoke].join(' · ')})}>{page.revoke}</Action>}
      </details>)}
    </div>}
    {page.guidance && <small>{page.guidance}</small>}
    {page.enroll && <Action id="device.add" onClick={()=>send('enroll')}>{page.enroll}</Action>}
    {page.identity && <details className="fold">
      <summary>{text['device.title']}</summary>
      <Identity fields={page.identity}/>
    </details>}
    {page.busy && <progress/>}
    {page.transfers.length>0 && <strong>{text['copy.status.1c39d7d54b8f']}</strong>}
    {page.transfers.map((transfer,i)=><div key={i}>
      {transfer.name}<progress max="1" value={transfer.fraction}/><small>{transfer.status}</small>
      {transfer.error && <aside role="alert">{transfer.error}</aside>}
    </div>)}
    {page.failed && <Action onClick={()=>send('retryMedia')}>{page.retry}</Action>}
  </div>
}
