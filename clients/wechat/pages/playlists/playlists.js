const api = require('../../utils/api')
const { requireLogin, toast } = require('../../utils/util')

Page({
  data: { lists: [], loaded: false },
  async onShow() { if (requireLogin()) this.load() },
  async onPullDownRefresh() { await this.load(); wx.stopPullDownRefresh() },
  async load() {
    try {
      await api.getCached('/api/playlists', {}, d => {
        this.setData({
          lists: (d || []).map(p => ({
            id: p.id, title: p.title, desc: p.description || '',
            count: p.book_count !== undefined ? p.book_count : ((p.books || []).length),
            covers: (p.books || []).slice(0, 3).map(b => api.coverUrl(b, 150))
          })),
          loaded: true
        })
      })
    } catch (e) { this.setData({ loaded: true }) }
  },
  open(e) { wx.navigateTo({ url: '/pages/playlist/playlist?id=' + e.currentTarget.dataset.id }) },
  create() {
    wx.showModal({
      title: '新建书单', editable: true, placeholderText: '书单名称',
      success: async m => {
        const t = (m.content || '').trim()
        if (!m.confirm || !t) return
        try {
          await api.post('/api/playlists', { title: t, book_ids: [] })
          api.clearCache()
          this.load()
        } catch (e) { toast('创建失败') }
      }
    })
  }
})
