// 服务端接口封装。字段保持服务端的 snake_case。
function base() { return (wx.getStorageSync('server') || '').replace(/\/+$/, '') }
function token() { return wx.getStorageSync('token') || '' }

function qs(o) {
  return Object.keys(o || {})
    .filter(k => o[k] !== undefined && o[k] !== null && o[k] !== '')
    .map(k => encodeURIComponent(k) + '=' + encodeURIComponent(o[k]))
    .join('&')
}

function url(path, query) {
  const q = qs(query)
  return base() + path + (q ? '?' + q : '')
}

function logout() {
  wx.removeStorageSync('token')
  wx.removeStorageSync('user')
  const pages = getCurrentPages()
  const cur = pages.length ? pages[pages.length - 1].route : ''
  if (cur !== 'pages/login/login') wx.reLaunch({ url: '/pages/login/login' })
}

// 返回完整响应（含状态码），不解析错误
function raw(method, path, opts) {
  opts = opts || {}
  return new Promise((resolve, reject) => {
    wx.request({
      url: url(path, opts.query),
      method,
      data: opts.data,
      timeout: opts.timeout || 20000,
      header: { Authorization: 'Bearer ' + token(), 'Content-Type': 'application/json' },
      success: resolve,
      fail: e => reject(new Error(e.errMsg || '网络错误'))
    })
  })
}

async function request(method, path, opts) {
  const res = await raw(method, path, opts)
  if (res.statusCode === 401) {
    logout()
    throw new Error('登录已过期，请重新登录')
  }
  if (typeof res.data === 'string' && res.data.indexOf('invalid token') >= 0) {
    throw new Error('服务器要求飞牛网关登录，请改用不经过网关的地址')
  }
  if (res.statusCode < 200 || res.statusCode >= 300) {
    const msg = res.data && (res.data.error || res.data.message)
    throw new Error(msg || 'HTTP ' + res.statusCode)
  }
  return res.data
}

const get = (path, query) => request('GET', path, { query })
const post = (path, data) => request('POST', path, { data })
const put = (path, data) => request('PUT', path, { data })
const del = (path, data) => request('DELETE', path, { data })

// 先回调缓存，再回调最新数据，减少白屏
function getCached(path, query, apply) {
  const key = 'c:' + path + '?' + qs(query)
  try {
    const c = wx.getStorageSync(key)
    if (c) apply(c, true)
  } catch (e) {}
  return get(path, query).then(d => {
    try { wx.setStorageSync(key, d) } catch (e) {}
    apply(d, false)
    return d
  })
}

function clearCache() {
  try {
    const info = wx.getStorageInfoSync()
    info.keys.filter(k => k.indexOf('c:') === 0).forEach(k => wx.removeStorageSync(k))
  } catch (e) {}
}

function coverUrl(b, width) {
  if (!b) return ''
  const cover = b.cover_url
  const libraryId = b.library_id
  if (!cover) return ''
  if (/^http/.test(cover) && cover.indexOf('#referer=') < 0) return cover
  if (!libraryId && !/^http/.test(cover)) return base() + (cover[0] === '/' ? cover : '/' + cover)
  return url('/api/proxy/cover', {
    path: cover,
    library_id: libraryId,
    book_id: b.id || b.book_id,
    w: width || 400,
    token: token()
  })
}

function streamUrl(chapterId) {
  return url('/api/stream/' + chapterId, { token: token() })
}

module.exports = { base, token, url, raw, request, get, post, put, del, getCached, clearCache, coverUrl, streamUrl, logout }
