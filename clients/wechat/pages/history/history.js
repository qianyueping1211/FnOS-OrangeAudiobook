const api = require('../../utils/api')
const settings = require('../../utils/settings')
const { formatTime, toast } = require('../../utils/util')

Page({
  data: { items: [], loaded: false },
  onShow() { this.load() },
  async onPullDownRefresh() { await this.load(); wx.stopPullDownRefresh() },
  async load() {
    try {
      const r = await api.get('/api/progress/recent')
      const seen = {}
      const items = (r || []).filter(x => settings.visible(x) && !seen[x.book_id] && (seen[x.book_id] = 1)).map(x => ({
        id: x.book_id, title: x.book_title || '未命名', chapter: x.chapter_title || '',
        pos: x.position ? formatTime(x.position) : '',
        cover: api.coverUrl({ cover_url: x.cover_url, library_id: x.library_id, id: x.book_id }, 150)
      }))
      this.setData({ items, loaded: true })
    } catch (e) { this.setData({ loaded: true }) }
  },
  open(e) { wx.navigateTo({ url: '/pages/book/book?id=' + e.currentTarget.dataset.id }) },
  remove(e) {
    const id = e.currentTarget.dataset.id
    wx.showModal({
      title: '删除记录', content: '从最近收听中移除这本书？',
      success: async m => {
        if (!m.confirm) return
        try { await api.post('/api/progress/recent/delete', { book_ids: [id] }); api.clearCache(); this.load() } catch (err) { toast('删除失败') }
      }
    })
  },
  clearAll() {
    wx.showModal({
      title: '清空历史', content: '清空全部最近收听记录？此操作不可恢复。',
      success: async m => {
        if (!m.confirm) return
        try { await api.post('/api/progress/recent/delete', { all: true }); api.clearCache(); this.load() } catch (err) { toast('清空失败') }
      }
    })
  }
})
