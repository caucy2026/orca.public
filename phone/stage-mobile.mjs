import {readFileSync, writeFileSync, mkdirSync, existsSync} from 'node:fs'
import {brotliDecompressSync} from 'node:zlib'
import {join,dirname} from 'node:path'
import {createHash} from 'node:crypto'
import assert from 'node:assert/strict'
const [, , src, dest] = process.argv
const m = JSON.parse(readFileSync(join(src,'manifest.json')))
assert.equal(m.desktopVersion,'1.4.323')
assert.equal(m.buildId,'ddb38810ae1b126b875517c3e05c140c8425591aeec4fb4c8f392c8224812468')
const types = {}
for(const a of [...m.assets,...m.catalogs]){
  assert(/^(index\.html|(assets|catalogs)\/[a-zA-Z0-9_.-]+)$/.test(a.path),a.path)
  assert(!Object.hasOwn(types,a.path))
  const f=join(src,a.path)
  const b=existsSync(f)?readFileSync(f):brotliDecompressSync(readFileSync(f+'.br'))
  assert.equal(b.length,a.byteLength)
  assert.equal(createHash('sha256').update(b).digest('hex'),a.sha256)
  const out=join(dest,a.path)
  mkdirSync(dirname(out),{recursive:true})
  writeFileSync(out,b)
  types[a.path]=(a.contentType??'application/json').split(';')[0]
}
assert(types['index.html'])
const routes=m.routes.map(r=>r.pathname)
for(const part of ['files/','session/','items/','new-workspace'])assert(routes.some(r=>r.includes(part)))
writeFileSync(join(dest,'mime.json'),JSON.stringify(types))
writeFileSync(join(dest,'manifest.json'),JSON.stringify(m))
console.log(m.desktopVersion,m.assets.length,routes.length)
