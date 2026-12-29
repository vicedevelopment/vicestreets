import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { join } from 'node:path'
import assert from 'node:assert/strict'

const root = process.argv[2]
assert(root, 'Pass a VISE source checkout or the installed VISE bin directory')
const read = file => readFileSync(file, 'utf8').replaceAll('\r','')
const sdk = file => read(join(root,file))
const types = sdk('sdk/luau/vise.d.luau')
const facade = sdk('scripts/lib/game_ui.luau') + '\n' + sdk('scripts/lib/world_nav.luau')
const examples = ['scripts/lib/npc_director.luau','scripts/lib/world_nav.luau',
  'scripts/lib/body_prop.luau','scripts/lib/debug_draw.luau','docs/modding-guide.md']
  .filter(f => existsSync(join(root,f))).map(sdk).join('\n').replace(/"\s*,\s*"/g, '", "')
const dir = process.argv[3] || 'vise'
const source = [read(join(dir,'vicestreets.luau')),...readdirSync(join(dir,'lib'))
  .filter(f=>f.endsWith('.luau')).map(f=>read(join(dir,'lib',f)))].join('\n')
const members = new Set(Array.from(source.matchAll(/\bvise\.([\w.]+)(?=\(|,)/g),m=>m[1]))
for(const member of members) {
  const [group,name] = member.split('.')
  const api = name ? types.match(new RegExp('    '+group+': (Vise\\w+Api),'))?.[1] : 'ViseApi'
  const body = types.split('type '+api+' = {')[1]?.split('\n}')[0]
  assert(body?.includes('    '+(name || group)+': ('), member)
}
const calls = [...source.matchAll(/native\.call\("([^"]+)",\s*"([^"]+)"/g)]
assert(calls.length && calls.length === source.split('vise.native.call(').length-1)
for (const [,name,sig] of calls) {
  assert(types.includes('"'+name+'"'),name)
  assert(examples.includes('"'+name+'", "'+sig+'"'), name+' signature')
}
const methods = new Set([...source.matchAll(/\b(game|map|map\.destination|world)\.(\w+)\(/g)].map(m=>
  ({game:'GameUI',map:'map',world:'WorldNav','map.destination':'destination'})[m[1]]+'.'+m[2]))
for(const method of methods) assert(facade.includes('function '+method+'('),method)
assert(methods.has('destination.set_coords') && methods.has('map.row') && methods.has('map.poi'))
assert(methods.has('GameUI.menu') && methods.has('GameUI.hint') && methods.has('WorldNav.add_radius_blip'))
assert(!source.includes('gameui.page'))
assert(members.has('gameui.notice') && members.has('gameui.picture_rgba'))
assert(!/vise\.(subtitle|ui)\.|gameui\.save_|spawn_async|director:cleanup/.test(source))
console.log(members.size,'SDK members,',methods.size,'facade methods and',calls.length,'native signature pairs matched')
