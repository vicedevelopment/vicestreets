import { readFileSync, readdirSync, existsSync } from 'node:fs'
import { join } from 'node:path'
import assert from 'node:assert/strict'

const root = process.argv[2]
assert(root, 'Pass a VISE source checkout or the installed VISE bin directory')
const read = file => readFileSync(file, 'utf8').replaceAll('\r','')
const sdk = file => read(join(root,file))
const types = sdk('sdk/luau/vise.d.luau')
const facade = sdk('scripts/lib/game_ui.luau') + '\n' + sdk('scripts/lib/phone_comms.luau')
const examples = ['scripts/lib/game_ui.luau','scripts/lib/npc_director.luau','scripts/lib/phone_comms.luau',
  'scripts/lib/body_prop.luau','scripts/lib/debug_draw.luau','docs/modding-guide.md']
  .filter(f => existsSync(join(root,f))).map(sdk).join('\n').replace(/"\s*,\s*"/g, '", "')
// VISE v0.9.10 documents additional native signatures under docs/re-deep/
// ambient-speech-1.0.2.1.md and docs/re-shards/sweep-ped-entity-player-1.0.2.1.md.
const interaction = new Map([
  // v0.9.10 docs/luau-cookbook.md, localized stock label lookup.
  ['VISE::_GET_TEXT_LABEL','u32,buf,i32->i32'],
  ['PLAYER::GET_PLAYER_INTERACTION_TARGET_ENTITY','i32,buf,b,b->b'],
  ['ENTITY::IS_ENTITY_A_PED','h->b'], ['PED::IS_PED_A_PLAYER','h->b'], ['PED::IS_PED_HUMAN','h->b']
])
const dir = process.argv[3] || 'vise'
const source = [read(join(dir,'vicestreets.luau')),...readdirSync(join(dir,'lib'))
  .filter(f=>f.endsWith('.luau')).map(f=>read(join(dir,'lib',f)))].join('\n')
const members = new Set(Array.from(source.matchAll(/\bvise\.([\w.]+)(?=\(|,)/g),m=>m[1]))
for(const member of members) {
  let api = 'ViseApi'
  const parts = member.split('.')
  for (const [i,part] of parts.entries()) {
    const body = types.split('type '+api+' = {')[1]?.split('\n}')[0]
    if (i===parts.length-1) assert(body?.includes('    '+part+': ('), member)
    else {
      api = body?.match(new RegExp('    '+part+': (Vise\\w+Api),'))?.[1]
      assert(api,member)
    }
  }
}
for(const [,method] of source.matchAll(/\bbridge\.(\w+)(?=\(|,)/g)){
  assert(types.split('type ViseGameUiPhoneApi = {')[1].split('\n}')[0].includes('    '+method+': ('),method)
}
const calls = [...source.matchAll(/native\.call[(,]"([^"]+)",\s*"([^"]+)"/g)]
assert(calls.length && calls.length === source.split('vise.native.call').length-1)
for (const [,name,sig] of calls) {
  assert(types.includes('"'+name+'"'),name)
  assert(examples.includes('"'+name+'", "'+sig+'"') || interaction.get(name)===sig, name+' signature')
}
for(const [file,method] of [['ui_kit','UI.tick'],['ui_kit','UI.hud'],['ui_kit','UI.hints'],['ui_kit','UI.text'],['world_nav','WorldNav.add_radius_blip'],['world_nav','WorldNav.remove_blip']])
  assert(sdk('scripts/lib/'+file+'.luau').includes('function '+method+'('),method)
const methods = new Set([...source.matchAll(/(?<!\.)\b(game|game\.phone|map|map\.destination|phone)\.(\w+)(?=\(|,)/g)].map(m=>
  ({game:'GameUI','game.phone':'phone',map:'map',phone:'PhoneComms','map.destination':'destination'})[m[1]]+'.'+m[2]))
for(const method of methods) assert(facade.includes('function '+method+'('),method)
assert(methods.has('destination.set_coords') && methods.has('map.row') && methods.has('map.poi'))
assert(methods.has('PhoneComms.contact') && methods.has('PhoneComms.send_sms'))
assert(!/vise\.subtitle\.|gameui\.(save_|page|notice)|game\.hint|spawn_async|open_thread|_ADD_TEXT_MESSAGE|_SMS_CLEAR_THREAD/.test(source))
assert(methods.has("phone.app") && methods.has("GameUI.menu") && !source.includes("kit.label") && !source.includes("vise.gameui.prompt("))
for (const icon of ['corner','phone']) assert(existsSync(join(dir,'vicestreets',icon+'.png')))
console.log(members.size,'SDK members,',methods.size,'facade methods and',calls.length,'native signature pairs matched')
