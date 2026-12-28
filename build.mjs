import {readFileSync,writeFileSync} from 'node:fs'
import {stripTypeScriptTypes} from 'node:module'
const read=f=>readFileSync(f,'utf8')
const js=stripTypeScriptTypes(read('core.ts')).replaceAll('export ','')+'\n'+read('scene.js')+'\n'+read('play.js')
new Function(js)
writeFileSync('Vice Streets.html',read('shell.html').replace('/*GAME*/',()=>js))
