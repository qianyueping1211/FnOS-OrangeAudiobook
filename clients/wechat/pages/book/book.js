const api = require('../../utils/api')
const player = require('../../utils/player')
const { formatTime, chapterTitle, toast } = require('../../utils/util')

const GROUP = 50

Page({
  data: {
    book: null, cover: '', tags: [], chapters: [], tab: 0, group: 0, groups: [], rows: [], asc: true,
    hasExtra: false, resumeLabel: '立即播放', fav: false, loading: true, playingId: '', error: ''
  },
  async onLoad(opts) {
    this.id = opts.id
    this.autoPlay = opts.play === '1'
    this.progress = null
    try {
      const [book, chapters] = await Promise.all([
        api.get('/api/books/' + this.id),
        api.get('/api/books/' + this.id + '/chapters')
      ])
      try { this.progress = await api.get('/api/progress/' + this.id) } catch (e) {}
      this.book = book
      this.chapters = (chapters || []).slice().sort((a, b) => (a.chapter_index || 0) - (b.chapter_index || 0))
      wx.setNavigationBarTitle({ title: book.title || '书籍详情' })
      this.setData({
        book,
        cover: api.coverUrl(book, 600),
        tags: (book.tags || '').split(/[,，]/).map(s => s.trim()).filter(Boolean),
        fav: !!book.is_favorite,
        loading: false,
        hasExtra: this.chapters.some(c => c.is_extra === 1)
      })
      this.buildRows()
      this.updateResume()
      if (this.autoPlay) this.resume()
    } catch (e) {
      this.setData({ loading: false, error: e.message || '加载失败' })
    }
    this.off = player.subscribe(s => {
      const ch = s.book && s.book.id === this.id ? s.chapters[s.index] : null
      if (this.data.playingId !== (ch ? ch.id : '')) this.setData({ playingId: ch ? ch.id : '' })
    })
  },
  onUnload() { if (this.off) this.off() },
  tabIndices() {
    const extra = this.data.tab === 1
    return this.chapters.map((c, i) => i).filter(i => (this.chapters[i].is_extra === 1) === extra)
  },
  buildRows() {
    const idx = this.tabIndices()
    const groups = []
    for (let i = 0; i < idx.length; i += GROUP) groups.push({ n: groups.length, label: (i + 1) + '-' + Math.min(i + GROUP, idx.length) })
    let g = Math.min(this.data.group, Math.max(0, groups.length - 1))
    let slice = idx.slice(g * GROUP, g * GROUP + GROUP)
    if (!this.data.asc) slice = slice.slice().reverse()
    const rows = slice.map(i => {
      const c = this.chapters[i]
      const p = c.progress_position || 0
      let st = ''
      if (p > 0) st = c.duration > 0 && p / c.duration >= 0.95 ? '已听完' : '已听 ' + formatTime(p)
      return { i, id: c.id, title: chapterTitle(c, i + 1), dur: c.duration > 0 ? formatTime(c.duration) : '', st }
    })
    this.setData({ groups, group: g, rows })
  },
  updateResume() {
    const p = this.progress
    let label = '立即播放'
    if (p && p.chapter_id) {
      const i = this.chapters.findIndex(c => c.id === p.chapter_id)
      if (i >= 0) label = '继续播放：' + chapterTitle(this.chapters[i], i + 1)
    }
    this.setData({ resumeLabel: label })
  },
  setTab(e) { this.setData({ tab: Number(e.currentTarget.dataset.t), group: 0 }); this.buildRows() },
  setGroup(e) { this.setData({ group: Number(e.currentTarget.dataset.g) }); this.buildRows() },
  toggleAsc() { this.setData({ asc: !this.data.asc }); this.buildRows() },
  resume() {
    if (!this.chapters.length) return
    const cur = player.S
    if (cur.book && cur.book.id === this.id) {
      if (!cur.playing) player.toggle()
      return wx.navigateTo({ url: '/pages/player/player' })
    }
    let idx = 0, start = 0
    const p = this.progress
    if (p && p.chapter_id) {
      const i = this.chapters.findIndex(c => c.id === p.chapter_id)
      if (i >= 0) { idx = i; start = p.position || 0 }
    }
    player.load(this.book, this.chapters, idx, start)
    wx.navigateTo({ url: '/pages/player/player' })
  },
  playRow(e) {
    const i = Number(e.currentTarget.dataset.i)
    player.load(this.book, this.chapters, i, 0)
    wx.navigateTo({ url: '/pages/player/player' })
  },
  async toggleFav() {
    const now = !this.data.fav
    this.setData({ fav: now })
    try {
      if (now) await api.post('/api/favorites/' + this.id)
      else await api.del('/api/favorites/' + this.id)
    } catch (e) { this.setData({ fav: !now }); toast('操作失败') }
  },
  async addToPlaylist() {
    try {
      const lists = ((await api.get('/api/playlists')) || []).slice(0, 5)
      const names = (lists || []).map(l => l.title)
      names.push('＋ 新建书单')
      wx.showActionSheet({
        itemList: names,
        success: async r => {
          try {
            if (r.tapIndex === lists.length) {
              wx.showModal({
                title: '新建书单', editable: true, placeholderText: '书单名称',
                success: async m => {
                  if (!m.confirm || !(m.content || '').trim()) return
                  await api.post('/api/playlists', { title: m.content.trim(), book_ids: [this.id] })
                  toast('已加入新书单')
                }
              })
              return
            }
            const l = lists[r.tapIndex]
            const full = await api.get('/api/playlists/' + l.id)
            const items = ((full.items && full.items.length ? full.items : (full.books || []).map(b => ({ item_type: 'book', item_id: b.id }))) || [])
              .map(it => ({ item_type: it.item_type, item_id: it.item_id }))
            if (items.some(it => it.item_type === 'book' && it.item_id === this.id)) return toast('书单里已经有这本书了')
            items.push({ item_type: 'book', item_id: this.id })
            await api.put('/api/playlists/' + l.id, { items })
            toast('已加入「' + l.title + '」')
          } catch (e) { toast('加入失败') }
        }
      })
    } catch (e) { toast('读取书单失败') }
  },
  async addBookmark() {
    const s = player.S
    if (!s.book || s.book.id !== this.id) return toast('先播放这本书再添加书签')
    const ch = player.current()
    wx.showModal({
      title: '添加书签', editable: true, placeholderText: '备注（可选）',
      success: async m => {
        if (!m.confirm) return
        try {
          await api.post('/api/bookmarks', { book_id: this.id, chapter_id: ch.id, position: Math.floor(s.position), note: m.content || '' })
          toast('已添加书签')
        } catch (e) { toast('添加失败') }
      }
    })
  }
})
