import assert from 'node:assert/strict'
import { readFileSync, existsSync } from 'node:fs'
import test from 'node:test'
import { JSDOM } from 'jsdom'

const origin = 'https://runorraise.msxsoftware.com'
const web = new URL('../../web/', import.meta.url)
const asset = path => new URL(path.replace(/^\//, ''), web)
const read = path => readFileSync(asset(path), 'utf8')
const pages = new Map([
  ['/', 'index.html'],
  ['/tab-search', 'tab-search.html']
].map(([path, file]) => [path, new JSDOM(read(file), {url: origin + path}).window.document]))

function structuredData(page) {
  return JSON.parse(page.querySelector('script[type="application/ld+json"]').textContent)
}

for (const [path, page] of pages) {
  test(path + ' has a canonical URL, static content and a shareable preview', () => {
    const meta = key => page.querySelector(`meta[name="${key}"],meta[property="${key}"]`)?.content
    assert.equal(page.querySelectorAll('h1').length, 1)
    assert.equal(page.querySelector('link[rel=canonical]').href, origin + path)
    assert.ok(!meta('robots')?.includes('noindex'))
    assert.equal(meta('og:url'), origin + path)
    assert.equal(meta('og:title'), page.title)
    assert.ok(meta('description'))
    assert.equal(meta('og:description'), meta('description'))
    assert.equal(meta('twitter:card'), 'summary_large_image')
    const image = new URL(meta('og:image'))
    assert.equal(image.origin, origin)
    const png = readFileSync(asset(image.pathname))
    assert.equal(png.readUInt32BE(16), Number(meta('og:image:width')))
    assert.equal(png.readUInt32BE(20), Number(meta('og:image:height')))
    assert.equal(structuredData(page).url, origin + path)
    assert.equal(structuredData(page)['@context'], 'https://schema.org')
    for (const term of ['Chrome', 'iTerm2', 'VS Code', 'Automation']) {
      assert.ok(page.body.textContent.includes(term), term)
    }
  })

  test(path + ' links to the other page and references valid fragments and files', () => {
    const links = new Set()
    for (const el of page.querySelectorAll('a[href],link[href],script[src],img[src]')) {
      const target = new URL(el.href || el.src)
      if (target.origin !== origin) continue
      const destination = pages.get(target.pathname)
      if (!destination) assert.ok(existsSync(asset(target.pathname)), target.href)
      if (destination && target.hash) {
        assert.ok(destination.getElementById(target.hash.slice(1)), target.href)
      }
      if (el.tagName === 'A') links.add(target.pathname)
    }
    for (const other of pages.keys()) {
      if (other !== path) assert.ok(links.has(other), other)
    }
  })
}

test('the guide and app metadata refer to the same published download', () => {
  const home = pages.get('/')
  const guide = pages.get('/tab-search')
  const app = structuredData(home)
  assert.notEqual(home.title, guide.title)
  assert.notEqual(home.querySelector('meta[name=description]').content, guide.querySelector('meta[name=description]').content)
  assert.equal(app['@type'], 'SoftwareApplication')
  assert.equal(app.downloadUrl, home.querySelector('a[download]').href)
  assert.ok(app.downloadUrl.endsWith('/RunOrRaise-' + app.softwareVersion + '.zip'))
  assert.ok(app['@id'])
  assert.equal(structuredData(guide).about['@id'], app['@id'])
})

test('robots.txt advertises the sitemap and only canonical pages appear in it', () => {
  const xml = new JSDOM(read('sitemap.xml'), {contentType: 'application/xml'}).window.document
  const urls = [...xml.querySelectorAll('url > loc')].map(item => item.textContent)
  assert.deepEqual(urls.sort(), [...pages.keys()].map(path => origin + path).sort())
  assert.ok(read('robots.txt').includes('Sitemap: ' + origin + '/sitemap.xml'))
  assert.match(read('404.html'), /noindex/)
})
