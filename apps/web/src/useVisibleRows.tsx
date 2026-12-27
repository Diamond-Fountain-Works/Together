import {useEffect,useRef,useState} from 'react'

const batch=40

// Keep the first paint small. Include a restored scroll target even on a long list.
export function useVisibleRows<T extends {id:string}>(items:T[], scope:string|undefined, anchor?:string) {
  const sentinel=useRef<HTMLButtonElement>(null)
  const [limit,setLimit]=useState(batch)
  const count=Math.max(limit, anchor ? items.findIndex(item=>item.id===anchor)+1 : 0)
  useEffect(()=>setLimit(batch),[scope])
  useEffect(()=>{
    const target=sentinel.current
    if(!target || typeof IntersectionObserver==='undefined')return
    const observer=new IntersectionObserver(entries=>{
      if(entries.some(entry=>entry.isIntersecting))setLimit(count+batch)
    },{rootMargin:'300px'})
    observer.observe(target)
    return ()=>observer.disconnect()
  },[count,items.length,scope])
  const text=TOGETHER_LABELS[document.documentElement.lang]??TOGETHER_LABELS.en
  return {rows:items.slice(0,count), more:count<items.length ?
    <button type="button" ref={sentinel} className="plain-command" onClick={()=>setLimit(count+batch)}>
      {text['workspace.more']}
    </button>:null}
}
