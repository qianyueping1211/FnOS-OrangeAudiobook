// 飞牛打印：取令牌 + 选线。进入「飞牛打印」前（我的页点击时）就检测，结果交给打印页直接使用。
const api = require('./api')

const LINES = { direct: '直连', proxy: '代理' }
let pending = null

// ting.xxx.xx → https://print.xxx.xx（三段以上换掉第一段，否则直接加 print.），不带端口
function printUrlFrom(server) {
  const m = /^https?:\/\/([^\/:?#]+)/i.exec(server || '')
  if (!m) return ''
  const parts = m[1].split('.')
  if (parts.length < 2 || /^\d+$/.test(parts[parts.length - 1])) return ''
  if (parts.length >= 3) parts[0] = 'print'
  else parts.unshift('print')
  return 'https://' + parts.join('.')
}

// 直连 https://print-upload.<主域名>，代理 https://print.<主域名>（主域名取自 host 去掉第一段）
function lineBase(host, k) {
  return 'https://' + (k === 'direct' ? 'print-upload.' : 'print.') + String(host).split('.').slice(1).join('.')
}

// GET /api/print/token → {success, token, url?}；取不到时用上次缓存的令牌
async function fetchToken() {
  let info = null
  try { info = await api.get('/api/print/token') } catch (e) {}
  const fromServer = (info && info.token) || ''
  if (fromServer) wx.setStorageSync('printToken', fromServer)
  const cached = wx.getStorageSync('printToken') || ''
  return {
    token: fromServer || cached,
    tokenFrom: fromServer ? '听书服务器' : (cached ? '本机缓存' : '无'),
    url: (info && info.url) || ''
  }
}

// 只检测地址能不能连上：有任何 HTTP 响应（哪怕 401、404）都算通
function probe(base, token, timeout) {
  return new Promise(resolve => {
    wx.request({
      url: base + '/api/ping',
      method: 'GET',
      timeout,
      header: { Authorization: 'Bearer ' + token },
      success: res => resolve({ ok: true, why: 'HTTP ' + res.statusCode }),
      fail: err => resolve({ ok: false, why: ((err && err.errMsg) || '连不上').replace(/^request:fail\s*/, '') })
    })
  })
}

// 返回 { ok, line, host, token, tokenFrom, skipped, err }；opts.reuse 为上次的结果时只重新选线，不再取令牌
async function detect(opts) {
  const reuse = opts && opts.reuse
  const t = reuse ? { token: reuse.token, tokenFrom: reuse.tokenFrom, url: '' } : await fetchToken()
  const host = reuse ? reuse.host : (() => {
    const url = t.url || printUrlFrom(api.base())
    return url ? url.replace(/^https?:\/\//i, '').replace(/[:\/].*$/, '') : ''
  })()
  const base = { ok: false, line: '', host, token: t.token, tokenFrom: t.tokenFrom, skipped: '', err: '' }
  if (!host) return Object.assign(base, { err: '无法从登录地址推出打印域名，请在「更多设置」手动填写' })
  if (!t.token) return Object.assign(base, { err: '没有从听书服务器取到打印令牌（GET /api/print/token 没有返回 token），请到听书设置里填写打印服务 token' })
  const why = []
  for (const k of ['direct', 'proxy']) {
    const r = await probe(lineBase(host, k), t.token, 3000)
    if (r.ok) return Object.assign(base, { ok: true, line: k, skipped: why.join('；') })
    why.push(LINES[k] + '：' + r.why)
  }
  return Object.assign(base, { err: '连不上 NAS，请确认 NAS 在线\n' + why.join('\n') })
}

module.exports = {
  LINES,
  lineBase,
  detect,
  setPending(r) { pending = r },
  takePending() { const r = pending; pending = null; return r }
}
