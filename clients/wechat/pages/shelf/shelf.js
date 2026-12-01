const api = require('../../utils/api')
const settings = require('../../utils/settings')
const { requireLogin } = require('../../utils/util')

const SORTS = [
  { key: 'created', name: '最近添加' },
  { key: 'title', name: '书名' },
  { key: 'author', name: '作者' },
  { key: 'year', name: '年份' }
]

Page({
  data: { items: [], total: 0, libs: [], libId: '', sort: 'created', sorts: SORTS, loading: false, done: false },
  onLoad() { this.page = 1; this.raw = 0 },
  async onShow() {
    if (!requireLogin()) return
    if (!this.data.libs.length) {
      try {
        const libs = await api.get('/api/libraries')
        this.setData({ libs: (libs || []).filter(l => l.library_type !== 'source') })
      } catch (e) {}
    }
    if (!this.data.items.length) this.reload()
  },
  async onPullDownRefresh() { await this.reload(); wx.stopPullDownRefresh() },
  onReachBottom() { this.more() },
  toCard(b) {
    return {
      id: b.id,
      title: b.title || '未命名',
      sub: b.author || '',
      cover: api.coverUrl(b, 300),
      badge: b.progress_percent > 0 ? Math.round(b.progress_percent) + '%' : ''
    }
  },
  async fetchPage(page) {
    const q = { page, page_size: 30, sort: this.data.sort }
    if (this.data.libId) q.library_id = this.data.libId
    return api.get('/api/books/page', q)
  },
  async reload() {
    this.page = 1
    this.setData({ loading: true, done: false })
    try {
      const p = await this.fetchPage(1)
      const items = (p.items || []).filter(b => b.library_type !== 'source')
      this.raw = (p.items || []).length
      this.setData({ items: items.map(this.toCard), total: p.total || 0, done: this.raw >= (p.total || 0) })
    } catch (e) {}
    this.setData({ loading: false })
  },
  async more() {
    if (this.data.loading || this.data.done) return
    this.setData({ loading: true })
    try {
      const p = await this.fetchPage(this.page + 1)
      const have = {}
      this.data.items.forEach(i => { have[i.id] = 1 })
      const add = (p.items || []).filter(b => b.library_type !== 'source' && !have[b.id]).map(this.toCard)
      this.page += 1
      this.raw += (p.items || []).length
      this.setData({ items: this.data.items.concat(add), done: (p.items || []).length === 0 || this.raw >= (p.total || 0) })
    } catch (e) {}
    this.setData({ loading: false })
  },
  pickLib(e) { this.setData({ libId: e.currentTarget.dataset.id }); this.reload() },
  pickSort(e) { this.setData({ sort: e.currentTarget.dataset.k }); this.reload() },
  openBook(e) { wx.navigateTo({ url: '/pages/book/book?id=' + e.currentTarget.dataset.id }) },
  search() { wx.navigateTo({ url: '/pages/search/search' }) }
})
