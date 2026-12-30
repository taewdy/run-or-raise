const { randomUUID } = require('node:crypto')
const fs = require('node:fs')
const net = require('node:net')
const os = require('node:os')
const path = require('node:path')

function createHandler(vscode) {
  const ids = new WeakMap()

  function *editors() {
    for (const group of vscode.window.tabGroups.all) {
      for (const tab of group.tabs) {
        if (!(tab.input instanceof vscode.TabInputText)) continue
        if (!ids.has(tab)) ids.set(tab, randomUUID())
        yield { tab, group, id: ids.get(tab) }
      }
    }
  }

  function describe({ tab, id }) {
    const uri = tab.input.uri
    const file = vscode.workspace.asRelativePath(uri, true)
    const detail = [vscode.workspace.name, file].filter(Boolean).join(' · ')
    return { id, title: tab.label, detail }
  }

  return async request => {
    if (request === 'list') return Array.from(editors(), describe)
    for (const { tab, group, id } of editors()) {
      if (request !== 'focus ' + id) continue
      await vscode.window.showTextDocument(tab.input.uri, {
        viewColumn: group.viewColumn,
        preserveFocus: false,
        preview: tab.isPreview
      })
      await vscode.commands.executeCommand('workbench.action.focusWindow')
      return true
    }
    return false
  }
}

function startServer(directory, handler) {
  fs.mkdirSync(directory, { recursive: true, mode: 0o700 })
  const info = fs.lstatSync(directory)
  if (!info.isDirectory() || info.uid !== process.getuid() || (info.mode & 0o077)) {
    throw new Error('RunOrRaise requires a private socket directory')
  }
  const socketPath = path.join(directory, 'vscode-' + process.pid + '.sock')
  // A crashed extension host may have left a socket with this PID.
  if (fs.lstatSync(socketPath, { throwIfNoEntry: false })?.isSocket()) fs.unlinkSync(socketPath)
  const server = net.createServer(client => {
    client.on('error', () => client.destroy())
    client.setTimeout(3000, () => client.destroy())
    client.setEncoding('utf8')
    let line = ''
    function read(chunk) {
      line += chunk
      if (line.length > 128) return client.destroy()
      if (!line.includes('\n')) return
      client.off('data', read)
      handler(line.trimEnd())
        .then(result => client.end(JSON.stringify(result)))
        .catch(() => client.end('false'))
    }
    client.on('data', read)
  })
  server.on('error', error => console.error('RunOrRaise Tabs', error))
  return server.listen(socketPath)
}

function activate(context) {
  if (process.platform !== 'darwin') return
  const server = startServer(path.join(os.homedir(), '.run-or-raise'), createHandler(require('vscode')))
  context.subscriptions.push({ dispose: () => server.close() })
}

module.exports = { activate, createHandler, startServer }
