import {useLayoutEffect,useRef,useState} from 'react'
import type {Fields,Send} from './bridge'

type Editor = {values:Fields,kind:string,type:string,token?:string,restored?:Fields,quotes?:Record<string,Fields>}

// Transient, scoped to the native sheet. Never write financial drafts to browser storage.
export function useEditorDraft(page:Editor,send:Send) {
  const [draft,setDraft]=useState<Fields>(()=>page.restored??page.values)
  const quotes=useRef(new Map(Object.entries(page.quotes??{})))
  const last=useRef(draft)
  useLayoutEffect(()=>{
    if(last.current===draft)return
    last.current=draft
    const checkpoint=JSON.stringify({kind:page.kind,type:page.type,token:page.token,
      values:draft,quotes:Object.fromEntries(quotes.current)})
    send('draft',checkpoint)
  },[draft,send,page.kind,page.token,page.type])
  return {draft,setDraft,quotes}
}
