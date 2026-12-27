import React, {useState} from 'react'
import {Avatar} from './Profiles'
import {Action,Commands} from './Action'
import {GlassInput} from './components/liquid-glass/glass-input'
import {Connection} from './Connection'

const graphemes = typeof Intl.Segmenter==='function' ? new Intl.Segmenter() : null

import type {ScreenProps} from './bridge'
import type {ConnectionPage} from './Connection'
export function SetupStep({page,send,confirm,text}:ScreenProps<{avatar?:string,canCrop:boolean,connection:ConnectionPage,
  guidance:string,importing:boolean,kind:string,name?:string,paired:boolean,title:string}>) {
  const profile=page.kind==='setupProfile'
  const [name,setName]=useState(page.name??'')
  const length=graphemes ? Array.from(graphemes.segment(name)).length : Array.from(name).length
  const skip=!profile&&!page.paired
  const placeholder=text['copy.guidance.591976fa354e']
  return <div className="editor setup-step">
    <small>{text['copy.status.3a4fb6e6ee20'].replace('%@',profile?'3':'4')}</small>
    <h2>{profile?page.title:text['setup.title.connect']}</h2>
    <div className="fields">
      {profile ? <>
        <div className="person">
          <Avatar person={{name,avatar:page.avatar}}/>
          <Commands label={page.title}>
            <Action id="setup.avatar" disabled={page.importing} onClick={()=>send('avatar')}>{text['copy.action.7a7ceed76b69']}</Action>
            {page.canCrop && <Action id="setup.crop" disabled={page.importing} onClick={()=>send('crop')}>{text['copy.action.c33392c5ea4a']}</Action>}
          </Commands>
        </div>
        <p>{page.guidance}</p>
        {page.importing && <progress aria-label={text['status.avatar.savingOriginal']}/>}
        <GlassInput id="setup.name" size="lg" placeholder={placeholder} aria-label={placeholder} clearable={false}
          value={name} onValueChange={setName}/>
        <small className={length>80?'limit':undefined}>{length} / 80</small>
      </> : <>
        <p>{skip?text['copy.guidance.34509ac3c987']:text['copy.status.854395e0abf2']}</p>
        <details>
          <summary>{text['copy.action.e3b0859f5da0']}</summary>
          <Connection page={page.connection} send={send} confirm={confirm} text={text}/>
        </details>
      </>}
    </div>
    <footer>
      <Action plain id="setup.back" disabled={page.importing} onClick={()=>send('back',name)}>{text['copy.action.a57b08a480b8']}</Action>
      <Action id="setup.next" primary disabled={profile&&(!name.trim()||page.importing||length>80)}
        onClick={()=>send('continue',name)}>{skip?text['copy.action.0b4fa4b9e083']:text['copy.action.31fbef162594']}</Action>
    </footer>
  </div>
}
