import assert from 'node:assert/strict'
import { readFileSync } from 'node:fs'
import test from 'node:test'
import { JSDOM } from 'jsdom'

const read = path => readFileSync(new URL('../../web/' + path, import.meta.url), 'utf8')
const production = 'https://runorraise.msxsoftware.com/'

function load(id, url = production) {
  const { window } = new JSDOM(read('index.html'), {url, runScripts: 'outside-only'})
  const source = read('analytics.js').replace(/const measurementId = '[^']*'/, `const measurementId = '${id}'`)
  assert.ok(source.includes(`const measurementId = '${id}'`))
  window.eval(source)
  return window
}
const tag = window => window.document.querySelector('script[src*="googletagmanager"]')
const calls = window => Array.from(window.dataLayer, args => JSON.parse(JSON.stringify(Array.from(args))))

test('both pages load analytics', () => {
  for (const file of ['index.html', 'tab-search.html']) {
    const page = new JSDOM(read(file)).window.document
    assert.equal(page.querySelectorAll('script[src="/analytics.js"]').length, 1, file)
  }
})

test('analytics stays off without an ID and away from production', () => {
  for (const window of [load(''), load('G-TEST123', 'http://localhost:8787/')]) {
    assert.equal(tag(window), null)
    assert.equal(window.dataLayer, undefined)
  }
})

test('consent defaults are set before the tag is configured', () => {
  const window = load('G-TEST123')
  const queue = calls(window)
  assert.equal(tag(window).src, 'https://www.googletagmanager.com/gtag/js?id=G-TEST123')
  assert.deepEqual(queue.map(call => call[0]), ['consent', 'consent', 'js', 'config'])
  assert.equal(queue[0][2].analytics_storage, 'granted')
  assert.equal(queue[1][2].analytics_storage, 'denied')
  for (const region of ['DE', 'GB', 'CH']) assert.ok(queue[1][2].region.includes(region))
})

test('each download is recorded once', () => {
  const window = load('G-TEST123')
  for (const link of window.document.querySelectorAll('a[download]')) {
    link.addEventListener('click', event => event.preventDefault())
    const before = window.dataLayer.length
    link.click()
    const added = calls(window).slice(before)
    const file = link.getAttribute('href').split('/').pop()
    assert.deepEqual(added, [['event', 'app_download', {
      file_name: file, product: file.endsWith('.vsix') ? 'vscode_extension' : 'mac_app'
    }]])
  }
})

test('the security policy allows Google Analytics', () => {
  const policy = read('_headers').match(/Content-Security-Policy: (.*)/)[1]
  const directives = Object.fromEntries(policy.split(';').map(part => {
    const [name, ...sources] = part.trim().split(/\s+/)
    return [name, sources]
  }))
  assert.deepEqual(directives['script-src'], ["'self'", 'https://*.googletagmanager.com'])
  assert.ok(directives['connect-src'].includes('https://*.google-analytics.com'))
})
