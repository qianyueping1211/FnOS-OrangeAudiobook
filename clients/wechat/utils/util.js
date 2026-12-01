function formatTime(sec) {
  sec = Math.max(0, Math.floor(Number(sec) || 0))
  const h = Math.floor(sec / 3600)
  const m = Math.floor((sec % 3600) / 60)
  const s = sec % 60
  const pad = n => (n < 10 ? '0' + n : '' + n)
  return h > 0 ? h + ':' + pad(m) + ':' + pad(s) : m + ':' + pad(s)
}

function chapterTitle(ch, n) {
  return ch && ch.title ? ch.title : '第 ' + n + ' 章'
}

function toast(title) {
  wx.showToast({ title: String(title || ''), icon: 'none', duration: 2000 })
}

module.exports = { formatTime, chapterTitle, toast }

function requireLogin() {
  if (wx.getStorageSync('token') && wx.getStorageSync('server')) return true
  wx.reLaunch({ url: '/pages/login/login' })
  return false
}
module.exports.requireLogin = requireLogin
