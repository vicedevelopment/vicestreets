import { readFileSync } from 'node:fs'
import { join } from 'node:path'
import assert from 'node:assert/strict'

const root = process.argv[2]
assert(root, 'Pass the path to a VISE source checkout')
const read = path => readFileSync(path, 'utf8')
const sdk = path => read(join(root, path))
const types = sdk('sdk/luau/vise.d.luau')
const director = sdk('scripts/lib/npc_director.luau')
const examples = (director + sdk('docs/modding-guide.md')).replace(/"\s*,\s*"/g, '", "')
const source = read('vise/vicestreets.luau')
const members = new Set(Array.from(source.matchAll(/vise\.([\w.]+)(?=\(|,)/g), m => m[1]))
for (const member of members) {
  const [group, name] = member.split('.')
  const api = name ? types.match(new RegExp('    '+group+': (Vise\\w+Api),'))?.[1] : 'ViseApi'
  const body = types.split('type '+api+' = {')[1]?.split('\n}')[0]
  assert(body?.includes('    '+(name || group)+': ('), member)
}
const calls = [...source.matchAll(/native\.call\("([^"]+)",\s*"([^"]+)"/g)]
assert(calls.length && calls.length === source.split('vise.native.call(').length-1)
for (const [,name,sig] of calls) {
  assert(types.includes('"'+name+'"') && (types.includes('"'+sig+'"') || /type ViseNativeSignature =[\s\S]*?\n    \| string\r?\n/.test(types)), name)
  assert(examples.includes('"'+name+'", "'+sig+'"'), name+' signature')
}
assert(members.has('subtitle.show'))
assert(!source.includes('just_pressed(80)'))
assert(!source.includes('spawn_async') && !source.includes('director:cleanup'))
console.log(members.size,'API members and',calls.length,'native signature pairs matched')
