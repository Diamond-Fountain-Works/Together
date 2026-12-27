import {readFileSync,writeFileSync,renameSync} from 'node:fs'
const read = path => readFileSync(path,'utf8')
const licenses = ['node_modules/valibot/LICENSE.md','LiquidGlass-LICENSE.txt','src/brand/DFW-Afterglow-OFL.txt','src/brand/DFW-LICENSE.md', ...['react','lucide-react','react-dom','scheduler','@fontsource-variable/inter','core-js','@ui-sdk/react','@ui-sdk/core'].map(p=>'node_modules/'+p+'/LICENSE')]
const surface = read('src/components/liquid-glass/glass-surface.tsx')
const opticsLicense = surface.slice(surface.indexOf('//   MIT License'),surface.indexOf('OTHER DEALINGS IN THE SOFTWARE.')+'OTHER DEALINGS IN THE SOFTWARE.'.length)
const notice = opticsLicense + '\n' + licenses.map(read).join('\n') + '\n' + read('src/components/liquid-glass/glass-wave-model.ts').split('/* Distortion waves')[0]
const script = read('dist/welcome.js').replace(/<\/script/gi,'<\\/script')
const html = read('index.html').replace(/<script.*?<\/script>/,()=>'<script>'+script+'</script>')
const document=html+'\n<!--'+notice.replace(/[ \t]+$/gm,'').replaceAll('--','—')+'-->\n'
writeFileSync('dist/TogetherWelcome.html',document)
if(process.argv.includes('--publish')){
  const resource='../apple/macOS/Sources/TogetherApp/Web/TogetherWelcome.html'
  writeFileSync(resource+'.new',document)
  renameSync(resource+'.new',resource)
}
