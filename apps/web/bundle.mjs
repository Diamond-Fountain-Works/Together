import {readFileSync,writeFileSync} from 'node:fs'
const read = path => readFileSync(path,'utf8')
const licenses = ['LiquidGlass-LICENSE.txt','src/brand/DFW-Afterglow-OFL.txt','src/brand/DFW-LICENSE.md', ...['react','lucide-react','react-dom','scheduler','@fontsource-variable/inter','core-js','@ui-sdk/react','@ui-sdk/core'].map(p=>'node_modules/'+p+'/LICENSE')]
const notice = licenses.map(read).join('\n') + '\n' + read('src/components/liquid-glass/glass-wave-model.ts').split('/* Distortion waves')[0]
const script = read('dist/welcome.js').replace(/<\/script/gi,'<\\/script')
const html = read('index.html').replace(/<script.*?<\/script>/,()=>'<script>'+script+'</script>')
writeFileSync('dist/TogetherWelcome.html',html+'\n<!--'+notice.replace(/[ \t]+$/gm,'').replaceAll('--','—')+'-->\n')
