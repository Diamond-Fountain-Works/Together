import * as v from 'valibot'

export const kinds = ['giftEditor','openedGift','devices','home','tasks','wishes','finance','settings','account','connection','changes',
  'editor','grantDetail','financeEditor','giftHistory','sealedGift','setupProfile','setupConnection','loading'] as const
const fields = v.record(v.string(), v.string())
const header = v.looseObject({
  kind: v.picklist(kinds), token: v.optional(v.string()), filter: v.optional(v.string()),
  type: v.optional(v.string()), anchor: v.nullish(v.string()), tab: v.optional(v.string())
})
const taskRow = v.looseObject({id:v.string(),title:v.string(),notes:v.string(),details:v.array(v.string())})
const plans = v.looseObject({filter:v.picklist(['pending','completed']),rows:v.array(taskRow)})
const envelope = v.object({kind:v.literal('sealedGift'),id:v.pipe(v.string(),v.nonEmpty()),
  title:v.string(),intro:v.string(),open:v.string()})
const editor = v.looseObject({type:v.string(),values:fields})
const shell = v.looseObject({current:v.string(),sections:v.array(v.object({value:v.string(),label:v.string()}))})
export type Page = v.InferOutput<typeof header>
export type Fields = v.InferOutput<typeof fields>
export type Initial = {screen?:string, lang?:string, role?:string, checkpoint?:string}
export type NativeHost = {postMessage:(message:string)=>void}
export type Send = (action:string,value?:string,fields?:Fields)=>void
export type Confirmation = {action:string,id:string,label:string,subject:string,fields?:Fields}
export type Labels = Record<string,string>
export type ChoiceOption={value:string,label:string,disabled?:boolean}
export type ScreenProps<T>={page:T,send:Send,text:Labels,confirm:(request:Confirmation)=>void}
export type FormProjection={kind:string,type:string,values:Fields,token?:string,editing:boolean,readOnly?:boolean}

declare global {
  const TOGETHER_LABELS: Record<string,Labels>
  interface Window {
    webkit?: {messageHandlers?: {togetherSetup?: NativeHost}}
    TogetherAndroid?: NativeHost & {initial:()=>string}
    togetherSetup?: Initial
    togetherUpdate?: (screen:string,lang:string)=>void
  }
}

export function decodePage(raw:string):Page {
  const data = JSON.parse(raw)
  const page = v.parse(header, data.content && data.shell ? {
    ...data.content,shell:data.shell,token:data.shell.current,language:data.shell.language,
    languageLabel:data.shell.languageLabel,languages:data.shell.languages
  } : data)
  if (page.shell) v.assert(shell,page.shell)
  if (page.kind==='tasks') v.assert(plans,page)
  if (page.kind==='editor'||page.kind==='financeEditor') v.assert(editor,page)
  if (page.kind==='sealedGift') return v.parse(envelope,page)
  return page
}

// Reserved fields always come from the active screen, never from form data.
export function encodeCommand(page:Page,action:string,value='',values:Fields={}) {
  v.assert(v.pipe(v.string(),v.nonEmpty()),action)
  v.assert(v.string(),value)
  v.assert(fields,values)
  return JSON.stringify({...values,action,value,filter:page.filter,token:page.token})
}

type Snapshot = {screen:string,lang:string,page:Page,text:Labels}
export class WorkspaceController {
  #snapshot!:Snapshot
  #listeners = new Set<()=>void>()
  #host:NativeHost
  constructor(host:NativeHost, initial:Initial) {
    this.#host=host
    this.update(initial.screen??'',initial.lang??'en',initial.checkpoint)
  }
  update = (screen:string,lang:string,checkpoint?:string) => {
    if (screen===this.#snapshot?.screen && lang===this.#snapshot.lang) return
    const text=TOGETHER_LABELS[lang]??TOGETHER_LABELS.en
    let page:Page
    try {
      page=decodePage(screen)
    } catch {
      // Do not retain actionable controls from an obsolete page or log private input.
      page={kind:'loading',state:text['copy.status.330e6de0a0e3'],error:text['workspace.invalidPage']}
    }
    if(checkpoint && (page.kind==='editor'||page.kind==='financeEditor')){
      try {
        const saved=JSON.parse(checkpoint)
        if(page.token && saved.token===page.token && saved.type===page.type && saved.kind===page.kind){
          const restored=v.parse(fields,saved.values)
          page.quotes=v.parse(v.record(v.string(),fields),saved.quotes??{})
          page.restored=restored
        }
      } catch { /* A malformed transient draft cannot replace the original record. */ }
    }
    this.#snapshot={screen,lang,page,text}
    document.documentElement.lang=lang
    this.#listeners.forEach(notify=>notify())
  }
  subscribe = (notify:()=>void) => {
    this.#listeners.add(notify)
    return ()=>{ this.#listeners.delete(notify) }
  }
  snapshot = ()=>this.#snapshot
  forPage = (page:Page):Send => (action,value,values)=>{
    const active=this.#snapshot.page
    if (active.kind!==page.kind || active.token!==page.token || active.filter!==page.filter ||
        (page.kind==='sealedGift' && active.id!==page.id)) return
    this.#host.postMessage(encodeCommand(page,action,value,values))
  }
}
