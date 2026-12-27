import workspace from './Workspace.css?inline'
import typography from './typography.css?inline'
import 'core-js/actual/array/at.js'
import 'core-js/actual/string/at.js'
import 'core-js/actual/object/has-own.js'
import React, {useEffect, useRef, useState} from 'react'
import {createRoot} from 'react-dom/client'
import {SlideToOpen} from './SlideToOpen'
import {Action} from './Action'
import {GlassTabs} from './components/liquid-glass/glass-tabs'
import {Workspace} from './Workspace'
import {WorkspaceController,type Initial} from './bridge'
import css from './welcome.css?inline'

const style = document.createElement('style')
style.textContent = css + '\n' + typography + '\n' + workspace
document.head.append(style)
const host = window.webkit?.messageHandlers?.togetherSetup ?? window.TogetherAndroid
const initial:Initial = window.togetherSetup ?? (window.TogetherAndroid ? JSON.parse(window.TogetherAndroid.initial()) : {})
const lang = initial.lang ?? (navigator.language.startsWith('zh') ? 'zh-Hans' : 'en')
const text = TOGETHER_LABELS[lang] ?? TOGETHER_LABELS.en
document.documentElement.lang = lang

function Welcome({onOpen}:{onOpen:()=>void}) {
  return <main className="welcome">
    <h1>{text['copy.status.330e6de0a0e3']}</h1>
    <SlideToOpen label={text['setup.slide.open']} onOpen={onOpen}/>
  </main>
}

function Setup() {
  const [choose,setChoose] = useState(Boolean(initial.role))
  const [role,setRole] = useState(initial.role)
  const heading = useRef<HTMLHeadingElement>(null)
  useEffect(()=>{
    if(choose) heading.current?.focus({preventScroll:true})
  },[choose])
  if(!choose) return <Welcome onOpen={()=>setChoose(true)}/>
  return <main className="roles">
    <h2 ref={heading} tabIndex={-1}>{text['setup.title.role']}</h2>
    <GlassTabs size="lg" className="choices" highlightClassName="selection"
      aria-label={text['setup.title.role']} value={role??null} onValueChange={setRole}
      options={['boyfriend','girlfriend'].map(value=>({value,label:text['role.'+value]}))}/>
    <footer>
      <Action plain onClick={()=>setChoose(false)}>{text['copy.action.a57b08a480b8']}</Action>
      {host && <Action primary disabled={!role}
        onClick={()=>role && host.postMessage(role)}>{text['copy.action.31fbef162594']}</Action>}
    </footer>
  </main>
}
const root = createRoot(document.getElementById('root')!)
if(initial.screen!=null && host){
  const controller = new WorkspaceController(host, initial)
  window.togetherUpdate = controller.update
  root.render(<Workspace controller={controller}/>)
} else root.render(<Setup/>)
