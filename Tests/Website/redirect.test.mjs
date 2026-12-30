import test from 'node:test'
import assert from 'node:assert/strict'
import worker from '../../worker.mjs'
const host = 'runorraise.msxsoftware.com'
for (const path of ['/', '/tab-search?q=test%20case','/downloads/RunOrRaise-0.1.0.zip','//other.test/path']) {
  test('Redirect to HTTPS retaining path and query '+path, async () => {
    const response = await worker.fetch(new Request('http://'+host+path), {})
    assert.equal(response.status,301)
    assert.equal(response.headers.get('location'),'https://'+host+path)
  })
}
for (const url of ['https://'+host+'/tab-search','http://localhost:8787/']) {
  test('Serve assets for '+url, async () => {
    const request = new Request(url,{method:'HEAD'})
    const env = { ASSETS: {fetch: input => input}}
    assert.equal(await worker.fetch(request,env),request)
  })
}
