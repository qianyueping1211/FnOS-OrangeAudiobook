const api = require('../../utils/api')
const settings = require('../../utils/settings')
const player = require('../../utils/player')
const pl = require('../../utils/printline')
const { requireLogin, formatTime, toast } = require('../../utils/util')

const RATES = [0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3]

Page({
  data: { username: '', server: '', summary: '', online: true, rate: 1 },
  async onShow() {
    if (!requireLogin()) return
    const u = wx.getStorageSync('user') || {}
    const st = settings.get()
    this.setData({ username: u.username || wx.getStorageSync('username') || '', server: api.base(), online: st.onlineBooks, rate: st.playbackSpeed })
    try {
      const s = await api.get('/api/history/summary')
      this.setData({ summary: (s.books || 0) + ' 本书 · ' + (s.chapters || 0) + ' 章 · 共听 ' + formatTime(s.position_seconds || 0) })
    } catch (e) {}
    const st2 = await settings.refresh()
    this.setData({ online: st2.onlineBooks, rate: st2.playbackSpeed })
  },
  go(e) { wx.navigateTo({ url: e.currentTarget.dataset.url }) },
  // 点「飞牛打印」时先检测线路（直连 / 代理），检测好再进入，页面标题一开始就是对的
  async openPrint() {
    if (this.checking) return
    if (wx.getStorageSync('printBase')) return wx.navigateTo({ url: '/pages/chat-file/index' })
    this.checking = true
    wx.showLoading({ title: '检测打印线路…', mask: true })
    let r
    try { r = await pl.detect() } finally { wx.hideLoading(); this.checking = false }
    const enter = () => { pl.setPending(r); wx.navigateTo({ url: '/pages/chat-file/index' }) }
    if (r.ok) return enter()
    wx.showModal({
      title: '打印服务未连接', content: r.err, confirmText: '仍然进入', cancelText: '取消', confirmColor: '#f97316',
      success: m => { if (m.confirm) enter() }
    })
  },
  async toggleOnline(e) {
    const v = e.detail.value
    this.setData({ online: v })
    try {
      await settings.save({ online_books_enabled: v })
      await settings.refresh()
      api.clearCache()
    } catch (err) { this.setData({ online: !v }); toast('保存失败') }
  },
  pickRate() {
    wx.showActionSheet({
      itemList: RATES.map(r => r + 'x'),
      success: async r => {
        const v = RATES[r.tapIndex]
        this.setData({ rate: v })
        player.setRate(v)
        try { await settings.save({ playback_speed: v }) } catch (e) {}
      }
    })
  },
  logout() {
    wx.showModal({
      title: '退出登录', content: '确定退出当前账号吗？',
      success: m => {
        if (!m.confirm) return
        player.clearSleep()
        api.clearCache()
        wx.removeStorageSync('token')
        wx.reLaunch({ url: '/pages/login/login' })
      }
    })
  }
})
