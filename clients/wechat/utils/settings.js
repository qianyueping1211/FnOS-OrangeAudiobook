// 账号设置（和网页端、iOS 共用同一份 /api/settings），以及「在线书籍」开关的隐藏逻辑
const api = require('./api')

let state = { onlineBooks: true, playbackSpeed: 1, sourceLibs: [] }
try {
  const s = wx.getStorageSync('settings_state')
  if (s) state = Object.assign(state, s)
} catch (e) {}

function pick(o, k) {
  const e = (o && o.settings_json) || {}
  if (o && o[k] !== undefined && o[k] !== null) return o[k]
  if (e[k] !== undefined && e[k] !== null) return e[k]
  return undefined
}

async function refresh() {
  try {
    const o = await api.get('/api/settings')
    const ob = pick(o, 'online_books_enabled')
    state.onlineBooks = ob !== false
    const sp = Number(pick(o, 'playback_speed'))
    if (sp > 0) state.playbackSpeed = sp
  } catch (e) {}
  try {
    const libs = await api.get('/api/libraries')
    state.sourceLibs = (libs || []).filter(l => l.library_type === 'source').map(l => l.id)
  } catch (e) {}
  try { wx.setStorageSync('settings_state', state) } catch (e) {}
  return state
}

function get() { return state }

async function save(patch) {
  await api.post('/api/settings', patch)
}

function isOnline(b) {
  if (!b) return false
  if (b.library_type === 'source') return true
  return !!(b.library_id && state.sourceLibs.indexOf(b.library_id) >= 0)
}

// 开关关闭时隐藏在线书
function visible(b) { return state.onlineBooks || !isOnline(b) }

module.exports = { refresh, get, save, isOnline, visible }
