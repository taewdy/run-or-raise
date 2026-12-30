const test = require('node:test')
const assert = require('node:assert/strict')
const { createHandler } = require('./extension')

function fixture() {
  class TabInputText {
    constructor(uri) { this.uri = uri }
  }
  const tabs = ['one/main.ts', 'two/main.ts'].map(path => ({
    label: 'main.ts', input: new TabInputText(path)
  }))
  const group = { tabs, viewColumn: 2 }
  const calls = []
  const handler = createHandler({
    TabInputText,
    workspace: { name: 'Project', asRelativePath: path => path },
    window: {
      tabGroups: { all: [group] },
      showTextDocument: async (...args) => calls.push(args)
    },
    commands: { executeCommand: async name => calls.push(name) }
  })
  return { handler, tabs, calls }
}

test('focuses the correct open tab and group after reordering duplicate names', async () => {
  const { handler, tabs, calls } = fixture()
  tabs.push({ label: 'Terminal', input: {} })
  const rows = await handler('list')
  assert.equal(rows.length, 2)
  assert.notEqual(rows[0].detail, rows[1].detail)
  tabs.reverse()
  assert.equal(await handler('focus ' + rows[0].id), true)
  assert.equal(calls[0][0], 'one/main.ts')
  assert.equal(calls[0][1].viewColumn, 2)
  assert.equal(calls[1], 'workbench.action.focusWindow')
})

test('refuses closed tabs and arbitrary requests', async () => {
  const { handler, tabs, calls } = fixture()
  const [row] = await handler('list')
  tabs.shift()
  assert.equal(await handler('focus ' + row.id), false)
  assert.equal(await handler('focus other/file'), false)
  assert.equal(await handler('open ../anything'), false)
  assert.deepEqual(calls, [])
})
