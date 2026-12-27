import {Avatar} from './Profiles'
import React,{useEffect,useState} from 'react'
import {ImagePlus,AudioLines,Mic} from 'lucide-react'
import {Action,Commands} from './Action'
import type {Send} from './bridge'

type GiftForm = {
  title:string, prompt:string, hint:string, text:string, counter?:string, status?:string, error?:string,
  canSend:boolean, busy:boolean, recording:boolean, paused:boolean, invalid:boolean, hasMedia:boolean,
  photo:string, audio:string, record:string, stop:string, pause:string, resume:string, discard?:string,
  close:string, save:string, guidance?:string
}

function useClose(send:Send) {
  useEffect(()=>{
    function escape(event:KeyboardEvent) {
      if(!event.defaultPrevented && !event.isComposing && event.key==='Escape')send('close')
    }
    document.addEventListener('keydown',escape)
    return ()=>document.removeEventListener('keydown',escape)
  },[send])
}

export function GiftEditor({page,send}:{page:GiftForm,send:Send}) {
  useClose(send)
  const [value,set]=useState(page.text)
  return <div className="editor">
    <h2>{page.title}</h2>
    <div className="fields">
      <label htmlFor="gift.textInput">{page.prompt}</label>
      {page.status && <p role="status">{page.status}</p>}
      <textarea readOnly={page.busy} id="gift.textInput" placeholder={page.hint} rows={5} value={value} aria-invalid={page.invalid}
        onChange={e=>{set(e.target.value); send('text',e.target.value)}}/>
      {page.counter && <small className={page.invalid?'limit':''}>{page.counter}</small>}
      <div className="gift-actions">
        {page.recording ? <>
          <Commands label={page.record}>
            <Action id="gift.pause" onClick={()=>send('pause')}>{page.paused?page.resume:page.pause}</Action>
            <Action id="gift.stop" onClick={()=>send('stop')}>{page.stop}</Action>
          </Commands>
          {page.discard && <Action plain onClick={()=>send('discard')}>{page.discard}</Action>}
        </> : <>
          <Commands label={page.title}>
            <Action id="gift.photo" disabled={page.busy} title={page.photo} aria-label={page.photo} onClick={()=>send('photo')}><ImagePlus size={20}/></Action>
            <Action id="gift.audio" disabled={page.busy} title={page.audio} aria-label={page.audio} onClick={()=>send('audio')}><AudioLines size={20}/></Action>
            <Action id="gift.record" disabled={page.busy} title={page.record} aria-label={page.record} onClick={()=>send('record')}><Mic size={20}/></Action>
          </Commands>
        </>}
      </div>
      {page.busy && <progress id="media.importing"/>}
      {page.error && <p role="alert">{page.error}</p>}
      {page.guidance && <small>{page.guidance}</small>}
    </div>
    <footer>
      <Action plain disabled={page.busy} id="gift.editor.close" onClick={()=>send('close')}>{page.close}</Action>
      <Action primary id="gift.send" disabled={!page.canSend||page.busy||page.recording||page.invalid||(!value.trim()&&!page.hasMedia)}
        onClick={()=>send('send',value)}>{page.save}</Action>
    </footer>
  </div>
}

type Letter = {avatar?:string,title:string,sender:string,date:string,text?:string,ending?:string,status?:string,
  previous?:string,next?:string,position?:string,first:boolean,last:boolean,reply?:string,received:string,close:string}
export function OpenedGift({page,send}:{page:Letter,send:Send}) {
  useClose(send)
  return <div className="editor">
    <div className="person justify-between"><h2>{page.title}</h2>
      <Action plain id="gift.close" onClick={()=>send('close')}>{page.close}</Action></div>
    <div className="fields">
      <div className="person"><Avatar person={{name:page.sender,avatar:page.avatar}}/><strong>{page.sender}</strong></div><small id="gift.sentDate">{page.date}</small>
      {page.text && <p id="gift.privateText" dir="auto">{page.text}</p>}
      {page.ending && <small>{page.ending}</small>}
      {page.status && <small>{page.status}</small>}
      {page.position && <div className="person">
        <Action plain disabled={page.first} onClick={()=>send('previous')}>{page.previous}</Action>
        <small>{page.position}</small>
        <Action plain disabled={page.last} onClick={()=>send('next')}>{page.next}</Action>
      </div>}
    </div>
    <footer>
      {page.reply && <Action plain id="gift.reply" onClick={()=>send('reply')}>{page.reply}</Action>}
      <Action primary id="gift.received" onClick={()=>send('close')}>{page.received}</Action>
    </footer>
  </div>
}
