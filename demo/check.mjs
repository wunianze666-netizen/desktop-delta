// Development only. The CLI and standalone report do not require Node.
import {resolve,dirname} from 'node:path'
import {readFileSync, writeFileSync, existsSync} from 'node:fs'
import {strict as assert} from 'node:assert'
const read = path => readFileSync(path, 'utf8')
const rows = read('measurements/opencode/run.jsonl').trim().split('\n').map(JSON.parse)
const report = rows.at(-1)
assert.equal(report.type, 'summary')
const data = {}
for (const side of ['A','B']) {
  const launch = rows.find(row => row.app?.side === side)
  const samples = rows.filter(row => row.side === side && row.type === 'sample')
  assert.deepEqual([launch.samples, launch.warmup, launch.interval, samples.length], [5,3,0.5,5])
  const rss = samples.map(row => row.tree.rss_kib).sort((a,b) => a-b)
  assert.deepEqual(report[side], {package_kib:launch.app.package_kib,median_rss_kib:rss[2],peak_rss_kib:rss[4]})
  data[side] = samples.map(row => [row.elapsed_s,row.tree.rss_kib,row.tree.pids.length])
}
for (const key of Object.keys(report.A)) {
  const delta = report.B[key]-report.A[key]
  assert.equal(report.delta[key],delta)
  assert.equal(report.percent[key],+(100*delta/report.A[key]).toFixed(2))
}
const path = 'demo/index.html'
const html = read(path)
const source = `const run = ${JSON.stringify({...data,report})}`
if (process.argv.includes('--refresh')) writeFileSync(path,html.replace(/^const run = .*$/m,source))
assert.ok(read(path).includes(source),'Run node demo/check.mjs --refresh')
for (const file of ['README.md','README.zh-CN.md','measurements/opencode/README.md']) {
  for (const [,link] of read(file).matchAll(/\]\(([^)]+)\)/g)) {
    if (!link.startsWith('https://')) assert.ok(existsSync(resolve(dirname(file),link)),link)
  }
}
console.log('Verified local links, recorded metrics and embedded samples.')
