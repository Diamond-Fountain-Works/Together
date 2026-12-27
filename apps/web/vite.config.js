import ts from 'typescript'
import {defineConfig} from 'vite'
import tailwind from '@tailwindcss/vite'
import {readFileSync,readdirSync} from 'node:fs'

const catalog = JSON.parse(readFileSync('../../packages/together-core-swift/Sources/TogetherCore/Resources/UI.xcstrings')).strings
const screens = readdirSync('src',{recursive:true}).filter(file=>/\.tsx?$/.test(file)&&!file.startsWith('components/'))
const keys = new Set()
const dynamic = new Map([
  ['role.', ['boyfriend','girlfriend','unknown']],
  ['status.grant.', ['total','fulfilled']]
])
function collect(expr){
  if(ts.isStringLiteralLike(expr)) keys.add(expr.text)
  else if(ts.isConditionalExpression(expr)){
    collect(expr.whenTrue)
    collect(expr.whenFalse)
  }else if(ts.isBinaryExpression(expr) && expr.operatorToken.kind===ts.SyntaxKind.PlusToken &&
           ts.isStringLiteral(expr.left) && dynamic.has(expr.left.text)){
    for(const suffix of dynamic.get(expr.left.text)) keys.add(expr.left.text+suffix)
  }else throw Error('Unregistered label expression '+expr.getText())
}
function visit(node){
  if(ts.isElementAccessExpression(node) && ts.isIdentifier(node.expression) && node.expression.text==='text'){
    collect(node.argumentExpression)
  }
  ts.forEachChild(node,visit)
}
for(const screen of screens.sort()){
  visit(ts.createSourceFile(screen,readFileSync('src/'+screen,'utf8'),ts.ScriptTarget.Latest,true))
}
for(const key of keys) for(const lang of ['en','zh-Hans']){
  if(!catalog[key]?.localizations?.[lang]?.stringUnit?.value) throw Error('Missing '+lang+' label '+key)
}
const labels = Object.fromEntries(['en','zh-Hans'].map(lang => [lang,
  Object.fromEntries([...keys].map(k => [k,catalog[k].localizations[lang].stringUnit.value]))]))
export default defineConfig({
  plugins:[tailwind()],
  define:{'process.env.NODE_ENV':JSON.stringify('production'),TOGETHER_LABELS:JSON.stringify(labels)},
  build:{target:'safari14',lib:{entry:'src/main.tsx',formats:['iife'],name:'TogetherWelcome',fileName:()=> 'welcome.js'}}
})
