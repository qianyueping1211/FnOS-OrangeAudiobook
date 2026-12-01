const api = require('../../utils/api')
const settings = require('../../utils/settings')
const player = require('../../utils/player')
const { requireLogin, formatTime, toast } = require('../../utils/util')

function card(b) {
  return {
    id: b.id || b.book_id,
    title: b.title || b.book_title || '未命名',
    sub: b.author || b.chapter_title || '',
    cover: api.coverUrl(Object.assign({}, b, { id: b.id || b.book_id }), 300),
    badge: b.progress_percent > 0 ? Math.round(b.progress_percent) + '%' : '',
    online: settings.isOnline(b)
  }
}

Page({
  data: { hero: null, recommended: [], latest: [], recent: [], loading: true, failed: false },
  async onShow() {
    if (!requireLogin()) return
    await settings.refresh()
    this.load()
  },
  async onPullDownRefresh() {
    await this.load()
    wx.stopPullDownRefresh()
  },
  async load() {
    let recentRaw = [], latestRaw = [], favRaw = []
    const fail = () => this.setData({ failed: true })
    try {
      await Promise.all([
        api.getCached('/api/progress/recent', {}, d => { recentRaw = d || []; this.render(recentRaw, latestRaw, favRaw) }).catch(fail),
        api.getCached('/api/books/page', { page: 1, page_size: 12, sort: 'created' }, d => { latestRaw = (d && d.items) || []; this.render(recentRaw, latestRaw, favRaw) }).catch(fail),
        api.getCached('/api/favorites', {}, d => { favRaw = d || []; this.render(recentRaw, latestRaw, favRaw) }).catch(fail)
      ])
    } catch (e) {}
    this.setData({ loading: false })
  },
  render(recentRaw, latestRaw, favRaw) {
    const recent = recentRaw.filter(r => settings.visible(r))
    const latest = latestRaw.filter(b => b.library_type !== 'source' && settings.visible(b))
    const fav = favRaw.filter(b => settings.visible(b))
    const seen = {}
    const recommended = fav.concat(latest).filter(b => !seen[b.id] && (seen[b.id] = 1)).slice(0, 6)
    const first = recent[0]
    this.setData({
      hero: first ? {
        book_id: first.book_id,
        title: first.book_title || '未命名',
        chapter: first.chapter_title || '',
        cover: api.coverUrl({ cover_url: first.cover_url, library_id: first.library_id, id: first.book_id }, 400),
        pos: first.position ? '听到 ' + formatTime(first.position) : ''
      } : null,
      recent: recent.slice(0, 8).map(card),
      latest: latest.map(card),
      recommended: recommended.map(card)
    })
  },
  search() { wx.navigateTo({ url: '/pages/search/search' }) },
  openBook(e) { wx.navigateTo({ url: '/pages/book/book?id=' + e.currentTarget.dataset.id }) },
  resume() {
    const h = this.data.hero
    if (h) wx.navigateTo({ url: '/pages/book/book?id=' + h.book_id + '&play=1' })
  },
  toShelf() { wx.switchTab({ url: '/pages/shelf/shelf' }) },
  toPlaylists() { wx.switchTab({ url: '/pages/playlists/playlists' }) },
  toFav() { wx.navigateTo({ url: '/pages/favorites/favorites' }) },
  toHistory() { wx.navigateTo({ url: '/pages/history/history' }) }
})
