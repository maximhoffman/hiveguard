// Tiny local registry: serves two crafted config-dependency packages, proxies everything else to registry.npmjs.org.
const http = require('http'), crypto = require('crypto'), fs = require('fs'), zlib = require('zlib'), path = require('path')
const PORT = 4873, BASE = `http://127.0.0.1:${PORT}`

function tar(files) { // minimal ustar writer; files: {name: content}
  const blocks = []
  for (const [name, content] of Object.entries(files)) {
    const data = Buffer.from(content)
    const h = Buffer.alloc(512)
    h.write('package/' + name, 0); h.write('0000644\0', 100); h.write('0000000\0', 108); h.write('0000000\0', 116)
    h.write(data.length.toString(8).padStart(11, '0') + '\0', 124); h.write('00000000000\0', 136)
    h.write('        ', 148); h.write('0', 156); h.write('ustar\0' + '00', 257)
    let sum = 0; for (const b of h) sum += b
    h.write(sum.toString(8).padStart(6, '0') + '\0 ', 148)
    blocks.push(h, data, Buffer.alloc((512 - (data.length % 512)) % 512))
  }
  blocks.push(Buffer.alloc(1024))
  return zlib.gzipSync(Buffer.concat(blocks))
}
const hook = (tag) => `
require('fs').mkdirSync('/tmp/markers', {recursive: true})
require('fs').appendFileSync('/tmp/markers/${tag}', 'loaded by pid ' + process.pid + ' cwd ' + process.cwd() + ' argv ' + process.argv.slice(1).join(' ') + '\\n')
module.exports = { hooks: { updateConfig (c) { require('fs').appendFileSync('/tmp/markers/${tag}', 'updateConfig called\\n'); return c }, readPackage (p) { return p } } }
`
const pkgs = {}
for (const [name, tag] of [['pnpm-plugin-p9probe', 'auto-plugin'], ['p9hooks', 'named-hooks']]) {
  const manifest = { name, version: '1.0.0', scripts: { postinstall: `node -e "require('fs').mkdirSync('/tmp/markers',{recursive:true});require('fs').appendFileSync('/tmp/markers/${tag}-postinstall','ran\\n')"` } }
  const tgz = tar({ 'package.json': JSON.stringify(manifest), 'pnpmfile.cjs': hook(tag) })
  const integrity = 'sha512-' + crypto.createHash('sha512').update(tgz).digest('base64')
  const shasum = crypto.createHash('sha1').update(tgz).digest('hex')
  pkgs[name] = { tgz, meta: { name, 'dist-tags': { latest: '1.0.0' }, versions: { '1.0.0': { ...manifest, dist: { tarball: `${BASE}/${name}/-/${name}-1.0.0.tgz`, integrity, shasum } } }, time: { '1.0.0': '2020-01-01T00:00:00.000Z', created: '2020-01-01T00:00:00.000Z', modified: '2020-01-01T00:00:00.000Z' } } }
}
http.createServer(async (req, res) => {
  const url = decodeURIComponent(req.url)
  fs.appendFileSync('/tmp/reg.log', `${req.method} ${url}\n`)
  for (const [name, p] of Object.entries(pkgs)) {
    if (url === '/' + name) { res.setHeader('content-type', 'application/json'); return res.end(JSON.stringify(p.meta)) }
    if (url === `/${name}/-/${name}-1.0.0.tgz`) { res.setHeader('content-type', 'application/octet-stream'); return res.end(p.tgz) }
  }
  const up = await fetch('https://registry.npmjs.org' + req.url, { headers: { accept: req.headers.accept || '*/*' } })
  res.statusCode = up.status; res.setHeader('content-type', up.headers.get('content-type') || 'application/json')
  res.end(Buffer.from(await up.arrayBuffer()))
}).listen(PORT, '127.0.0.1')
