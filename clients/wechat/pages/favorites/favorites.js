const api = require('../../utils/api')
const settings = require('../../utils/settings')

Page({
  data: { items: [], loaded: false },
  onShow() { this.load() },
  async onPullDownRefresh() { await this.load(); wx.stopPullDownRefresh() },
  async load() {
    try {
      const r = await api.get('/api/favorites')
      this.setData({
        items: (r || []).filter(b => settings.visible(b)).map(b => ({
          id: b.id, title: b.title || '未命名', sub: b.author || '', cover: api.coverUrl(b, 300), online: settings.isOnline(b)
        })),
        loaded: true
      })
    } catch (e) { this.setData({ loaded: true }) }
  },
  open(e) { wx.navigateTo({ url: '/pages/book/book?id=' + e.currentTarget.dataset.id }) }
})
