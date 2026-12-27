import {useSyncExternalStore} from 'react'

function media(query:string){
  const match=matchMedia(query)
  const listen=(fn:()=>void)=>{match.addListener(fn);return ()=>match.removeListener(fn)}
  return ()=>useSyncExternalStore(listen,()=>match.matches)
}
export const useCompact=media('(max-width:719px)')
export const useNarrow=media('(max-width:480px)')

const useDark=media('(prefers-color-scheme:dark)')
export function useTheme(){
  return useDark()?'dark':'light'
}
