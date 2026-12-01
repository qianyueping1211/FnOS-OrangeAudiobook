const api = require('../../utils/api')
const settings = require('../../utils/settings')
const { toast } = require('../../utils/util')

Page({
  data: { title: '', desc: '', items: [], q: '' },
  async onLoad(opts) { this.id = opts.id },
  onShow() { this.load() },
  async load() {
    try {
      const p = await api.get('/api/playlists/' + this.id)
      this.p = p
      const raw = (p.items && p.items.length) ? p.items : (p.books || []).map(b => ({ item_type: 'book', item_id: b.id, book: b }))
      this.raw = raw
      wx.setNavigationBarTitle({ title: p.title || '书单' })
      this.setData({ title: p.title, desc: p.description || '' })
      this.render()
    } catch (e) { toast('加载失败') }
  },
  render() {
    const q = this.data.q.trim().toLowerCase()
    const items = (this.raw || []).map((it, i) => {
      const isSeries = it.item_type === 'series'
      const src = isSeries ? (it.series || {}) : (it.book || {})
      return {
        key: it.item_type + ':' + it.item_id, type: it.item_type, id: it.item_id, i,
        title: (isSeries ? src.title : src.title) || '未命名',
        sub: isSeries ? '系列' : (src.author || ''),
        cover: api.coverUrl(Object.assign({}, src, { id: it.item_id }), 150),
        hidden: !isSeries && !settings.visible(src)
      }
    }).filter(x => !x.hidden && (!q || x.title.toLowerCase().indexOf(q) >= 0))
    this.setData({ items })
  },
  onSearch(e) { this.setData({ q: e.detail.value }); this.render() },
  open(e) {
    const it = this.data.items[e.currentTarget.dataset.n]
    if (it.type === 'book') wx.navigateTo({ url: '/pages/book/book?id=' + it.id })
    else toast('系列请到电脑或 iOS 端查看')
  },
  longpress(e) {
    const it = this.data.items[e.currentTarget.dataset.n]
    wx.showModal({
      title: '移出书单', content: '把「' + it.title + '」移出这个书单？',
      success: async m => {
        if (!m.confirm) return
        const items = this.raw.filter(r => !(r.item_type === it.type && r.item_id === it.id)).map(r => ({ item_type: r.item_type, item_id: r.item_id }))
        try { await api.put('/api/playlists/' + this.id, { items }); this.load() } catch (err) { toast('操作失败') }
      }
    })
  },
  add() { wx.navigateTo({ url: '/pages/search/search?pick=' + this.id }) },
  menu() {
    wx.showActionSheet({
      itemList: ['重命名', '删除书单'],
      success: r => {
        if (r.tapIndex === 0) {
          wx.showModal({
            title: '重命名', editable: true, content: this.data.title,
            success: async m => {
              const t = (m.content || '').trim()
              if (!m.confirm || !t) return
              try { await api.put('/api/playlists/' + this.id, { title: t }); api.clearCache(); this.load() } catch (e) { toast('修改失败') }
            }
          })
        } else {
          wx.showModal({
            title: '删除书单', content: '删除后不可恢复（不会删除书籍），确定吗？',
            success: async m => {
              if (!m.confirm) return
              try { await api.del('/api/playlists/' + this.id); api.clearCache(); wx.navigateBack() } catch (e) { toast('删除失败') }
            }
          })
        }
      }
    })
  }
})
