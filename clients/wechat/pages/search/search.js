const api = require('../../utils/api')
const settings = require('../../utils/settings')
const { toast } = require('../../utils/util')

Page({
  data: { q: '', mode: 0, local: [], online: [], busy: false, onlineBusy: false, onlineMsg: '', onlineOn: true, opening: '', pick: '', added: {} },
  seq: 0,
  onLoad(opts) {
    this.seq = 0
    this.setData({ onlineOn: settings.get().onlineBooks, pick: opts.pick || '' })
    if (opts.pick) wx.setNavigationBarTitle({ title: '添加到书单' })
  },
  async addToList(bookId) {
    if (this.data.added[bookId]) return toast('已经添加过了')
    try {
      const full = await api.get('/api/playlists/' + this.data.pick)
      const items = ((full.items && full.items.length ? full.items : (full.books || []).map(b => ({ item_type: 'book', item_id: b.id }))) || [])
        .map(r => ({ item_type: r.item_type, item_id: r.item_id }))
      if (items.some(it => it.item_type === 'book' && it.item_id === bookId)) {
        this.setData({ added: Object.assign({}, this.data.added, { [bookId]: true }) })
        return toast('书单里已经有这本书了')
      }
      items.push({ item_type: 'book', item_id: bookId })
      await api.put('/api/playlists/' + this.data.pick, { items })
      api.clearCache()
      this.setData({ added: Object.assign({}, this.data.added, { [bookId]: true }) })
      toast('已加入书单')
    } catch (e) { toast('添加失败') }
  },
  onInput(e) {
    this.setData({ q: e.detail.value })
    clearTimeout(this.timer)
    this.timer = setTimeout(() => this.run(), 350)
  },
  setMode(e) { this.setData({ mode: Number(e.currentTarget.dataset.m) }); this.run() },
  async run() {
    const q = this.data.q.trim()
    const my = ++this.seq
    if (!q) return this.setData({ local: [], online: [], onlineMsg: '' })
    const { mode, onlineOn } = this.data
    if (mode !== 2) this.searchLocal(q, my)
    else this.setData({ local: [] })
    if (onlineOn && mode !== 1) this.searchOnline(q, my)
    else this.setData({ online: [], onlineMsg: '' })
  },
  async searchLocal(q, my) {
    this.setData({ busy: true })
    try {
      const all = await api.get('/api/books', { search: q })
      if (my !== this.seq) return
      const kw = q.toLowerCase()
      const local0 = (all || [])
        .filter(b => b.library_type !== 'source' && (b.title || '').toLowerCase().indexOf(kw) >= 0)
        .slice(0, 60)
        .map(b => ({ id: b.id, title: b.title || '未命名', sub: b.author || '', cover: api.coverUrl(b, 200) }))
      this.setData({ local: local0 })
    } catch (e) {}
    if (my === this.seq) this.setData({ busy: false })
  },
  async searchOnline(q, my) {
    this.setData({ onlineBusy: true, onlineMsg: '' })
    try {
      const src = await api.get('/api/scraper/sources')
      const ids = ((src && src.sources) || []).filter(s => s.book_source).map(s => s.id)
      if (!ids.length) {
        if (my === this.seq) this.setData({ online: [], onlineMsg: '没有可用的在线书源' })
      } else {
        const seen = {}
        const out = []
        let failed = false
        for (const sid of ids) {
          try {
            const r = await api.post('/api/v1/scraper/search', { source: sid, query: q, page: 1, page_size: 20 })
            ;((r && r.items) || []).forEach(it => {
              const t = (it.title || '').toLowerCase()
              const key = sid + ':' + it.id
              if (t.indexOf(q.toLowerCase()) >= 0 && !seen[key]) {
                seen[key] = 1
                out.push({ key, source: sid, id: it.id, title: it.title || '未命名', sub: [it.author, it.narrator].filter(Boolean).join(' · '), cover: it.cover_url || '' })
              }
            })
          } catch (e) { failed = true }
        }
        if (my === this.seq) this.setData({ online: out, onlineMsg: out.length ? '' : (failed ? '检索在线书源失败' : '没有在线结果') })
      }
    } catch (e) {
      if (my === this.seq) this.setData({ online: [], onlineMsg: '检索在线书源失败' })
    }
    if (my === this.seq) this.setData({ onlineBusy: false })
  },
  openLocal(e) {
    const id = e.currentTarget.dataset.id
    if (this.data.pick) return this.addToList(id)
    wx.navigateTo({ url: '/pages/book/book?id=' + id })
  },
  async openOnline(e) {
    const it = this.data.online[e.currentTarget.dataset.i]
    if (!it || this.data.opening) return
    this.setData({ opening: it.key })
    try {
      const r = await api.post('/api/v1/scraper/books', { source: it.source, book: { id: it.id } })
      if (r && r.book_id && this.data.pick) await this.addToList(r.book_id)
      else if (r && r.book_id) wx.navigateTo({ url: '/pages/book/book?id=' + r.book_id })
      else toast('打开这本书失败')
    } catch (err) { toast('打开这本书失败') }
    this.setData({ opening: '' })
  }
})
