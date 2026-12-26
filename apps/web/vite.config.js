import {defineConfig} from 'vite'
import tailwind from '@tailwindcss/vite'
import {readFileSync} from 'node:fs'

const catalog = JSON.parse(readFileSync('../../packages/together-core-swift/Sources/TogetherCore/Resources/UI.xcstrings')).strings
const screens = ['main','SetupStep','Workspace','History','Navigation','Profiles','Connection','Finance','FinanceEditor','Action','PlanEditor']
const keys = new Set(['role.boyfriend','role.girlfriend','role.unknown','copy.guidance.cdbeaea998d1','copy.guidance.91b5dcb6e512',
  'plans.filter.pending','nav.upcoming','copy.status.cad05cf5be73','status.grant.total','status.grant.fulfilled','status.grant.remaining',
  'copy.guidance.217cfe7db1e3','copy.guidance.dbcd5e7bb7a0','copy.guidance.60acc53f13a5'])
for(const screen of screens){
  const source = readFileSync('src/'+screen+'.jsx','utf8')
  for(const match of source.matchAll(/text\['([^']+)'\]/g)) keys.add(match[1])
}
const labels = Object.fromEntries(['en','zh-Hans'].map(lang => [lang,
  Object.fromEntries([...keys].map(k => [k,catalog[k].localizations[lang].stringUnit.value]))]))
export default defineConfig({
  plugins:[tailwind()],
  define:{'process.env.NODE_ENV':JSON.stringify('production'),TOGETHER_LABELS:JSON.stringify(labels)},
  build:{target:'safari14',lib:{entry:'src/main.jsx',formats:['iife'],name:'TogetherWelcome',fileName:()=> 'welcome.js'}}
})
