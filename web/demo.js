// Static examples only. Queries never leave the page.
const examples = [
  ['Launch notes', 'Notes', 'Window', 'note'],
  ['RunOrRaise', 'VS Code', 'Window', 'code'],
  ['Terminal', 'Open application', 'App', 'terminal'],
  ['Release checklist', 'Safari', 'Window', 'browser'],
  ['Design review notes', 'Chrome · docs.example', 'Tab', 'browser'],
  ['Notes.swift', 'VS Code · RunOrRaise', 'Tab', 'code'],
  ['Local server', 'iTerm2 · RunOrRaise', 'Tab', 'terminal'],
  ['Release checklist', 'Chrome · github.com', 'Tab', 'browser']
]

const glyphs = {
  note: 'M5 6h14M5 12h14M5 18h9',
  code: 'm7 7-5 5 5 5m10-10 5 5-5 5M14 4l-4 16',
  terminal: 'm4 6 6 6-6 6m9-1h7',
  browser: 'M12 2a10 10 0 1 0 .01 0M2 12h20M12 2q-9 10 0 20 9-10 0-20'
}

const query = document.querySelector('#query')
const mode = document.querySelector('#tabs')
const list = document.querySelector('#results')
const message = document.querySelector('#status')
let tabs = false
let current = 0

function matches(text, term) {
  let offset = 0
  for (const c of term.toLowerCase().replace(/\s/g, '')) {
    const next = text.indexOf(c, offset)
    if (next < 0) return false
    offset = next + 1
  }
  return true
}

function row([title, detail, kind, icon], index) {
  const button = document.createElement('button')
  button.type = 'button'
  button.className = 'row'
  button.innerHTML = '<span class="glyph ' + icon + '"><svg aria-hidden="true" viewBox="0 0 24 24"><path d="' +
    glyphs[icon] + '"/></svg></span><span class="meta"><strong>' + title + '</strong><small>' +
    detail + '</small></span><span class="kind">' + kind + '</span>'
  button.addEventListener('click', () => select(index, true))
  return button
}

function select(index, confirm = false) {
  if (!list.querySelector('.row')) return
  current = Math.max(0, Math.min(index, list.children.length - 1))
  Array.from(list.children).forEach((button, i) => button.classList.toggle('active', i === current))
  const label = list.children[current].querySelector('strong').textContent
  message.textContent = confirm ? 'Selected · ' + label : 'Example results'
}

function render() {
  const results = examples.filter(([title, detail, kind]) =>
    tabs === (kind === 'Tab') && matches((title + ' ' + detail + ' ' + title).toLowerCase(), query.value))
  list.replaceChildren(...results.map(row))
  current = 0
  if (results.length) return select(0)
  message.textContent = 'No matches'
  const empty = document.createElement('p')
  empty.className = 'empty'
  empty.textContent = 'Try “notes” or “release”.'
  list.append(empty)
}

function toggleMode() {
  tabs = !tabs
  mode.setAttribute('aria-pressed', String(tabs))
  query.placeholder = tabs ? 'Search tabs…' : 'Search apps and windows…'
  query.setAttribute('aria-label', tabs ? 'Search example tabs' : 'Search example apps and windows')
  query.focus({preventScroll: true})
  render()
}

query.addEventListener('input', render)
mode.addEventListener('click', toggleMode)
query.addEventListener('keydown', event => {
  if (event.isComposing || event.ctrlKey || event.altKey || event.metaKey || event.shiftKey) return
  switch (event.key) {
    case 'ArrowDown': select(current + 1); break
    case 'ArrowUp': select(current - 1); break
    case 'Enter': select(current, true); break
    case 'Escape': query.value = ''; render(); break
    case 'Tab':
      // Let keyboard users reach the mode button on the next Tab press.
      if (tabs) return
      toggleMode()
      break
    default: return
  }
  event.preventDefault()
})
render()
