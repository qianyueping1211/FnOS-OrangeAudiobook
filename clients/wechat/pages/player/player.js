const api = require('../../utils/api')
const player = require('../../utils/player')
const { formatTime, chapterTitle, toast } = require('../../utils/util')

const RATES = [0.75, 1, 1.25, 1.5, 1.75, 2, 2.5, 3]
const GROUP = 50

Page({
  data: {
    cover: '', book: '', title: '', playing: false, loading: false, error: '',
    pos: 0, dur: 0, posText: '0:00', remText: '-0:00', rate: 1, sleepLabel: '定时',
    sheet: '', rows: [], tab: 0, hasExtra: false, groups: [], group: 0, curIndex: -1,
    bookmarks: [], customMin: ''
  },
  dragging: false,
  onLoad() {
    this.off = player.subscribe(s => this.sync(s))
  },
  onUnload() { if (this.off) this.off() },
  sync(s) {
    if (!s.book) return
    const ch = s.chapters[s.index]
    let sleepLabel = '定时'
    if (s.sleepEpisodes > 0) sleepLabel = s.sleepEpisodes + ' 集后'
    else if (s.sleepEnd > Date.now()) sleepLabel = Math.ceil((s.sleepEnd - Date.now()) / 60000) + ' 分钟后'
    const d = {
      cover: api.coverUrl(s.book, 800),
      book: s.book.title || '',
      title: ch ? chapterTitle(ch, s.index + 1) : '',
      playing: s.playing, loading: s.loading, error: s.error,
      dur: Math.floor(s.duration || 0), rate: s.rate, sleepLabel, curIndex: s.index
    }
    if (!this.dragging) {
      d.pos = Math.floor(s.position || 0)
      d.posText = formatTime(s.position)
      d.remText = '-' + formatTime(Math.max(0, (s.duration || 0) - (s.position || 0)))
    }
    this.setData(d)
  },
  toggle() { player.toggle() },
  prev() { player.prev() },
  next() { player.next() },
  back15() { player.skip(-15) },
  fwd30() { player.skip(30) },
  onDrag(e) {
    this.dragging = true
    this.setData({ posText: formatTime(e.detail.value), remText: '-' + formatTime(Math.max(0, this.data.dur - e.detail.value)) })
  },
  onSeek(e) {
    this.dragging = false
    player.seek(e.detail.value)
  },
  // 倍速
  openRate() { this.setData({ sheet: 'rate' }) },
  pickRate(e) { player.setRate(Number(e.currentTarget.dataset.r)); this.close() },
  // 定时
  openSleep() { this.setData({ sheet: 'sleep' }) },
  pickSleepMin(e) { player.setSleepMinutes(Number(e.currentTarget.dataset.m)); this.close(); toast('已设置') },
  pickSleepEp(e) { player.setSleepEpisodes(Number(e.currentTarget.dataset.n)); this.close(); toast('已设置') },
  onCustom(e) { this.setData({ customMin: e.detail.value }) },
  startCustom() {
    const n = parseInt(this.data.customMin, 10)
    if (!(n > 0)) return toast('请输入分钟数')
    player.setSleepMinutes(n)
    this.close()
  },
  cancelSleep() { player.setSleepMinutes(0); this.close() },
  // 章节
  openChapters() {
    const s = player.S
    const hasExtra = s.chapters.some(c => c.is_extra === 1)
    const cur = s.chapters[s.index]
    this.setData({ sheet: 'chapters', hasExtra, tab: cur && cur.is_extra === 1 ? 1 : 0 })
    this.buildRows(true)
  },
  buildRows(jump) {
    const s = player.S
    const extra = this.data.tab === 1
    const idx = s.chapters.map((c, i) => i).filter(i => (s.chapters[i].is_extra === 1) === extra)
    const groups = []
    for (let i = 0; i < idx.length; i += GROUP) groups.push({ n: groups.length, label: (i + 1) + '-' + Math.min(i + GROUP, idx.length) })
    let g = this.data.group
    if (jump) {
      const pos = idx.indexOf(s.index)
      g = pos >= 0 ? Math.floor(pos / GROUP) : 0
    }
    g = Math.min(g, Math.max(0, groups.length - 1))
    const rows = idx.slice(g * GROUP, g * GROUP + GROUP).map(i => {
      const c = s.chapters[i]
      return { i, id: c.id, title: chapterTitle(c, i + 1), dur: c.duration > 0 ? formatTime(c.duration) : '' }
    })
    this.setData({ groups, group: g, rows })
  },
  setTab(e) { this.setData({ tab: Number(e.currentTarget.dataset.t), group: 0 }); this.buildRows(false) },
  setGroup(e) { this.setData({ group: Number(e.currentTarget.dataset.g) }); this.buildRows(false) },
  pickChapter(e) { player.jump(Number(e.currentTarget.dataset.i), 0); this.close() },
  // 书签
  async openBookmarks() {
    this.setData({ sheet: 'bookmarks' })
    await this.loadBookmarks()
  },
  async loadBookmarks() {
    const b = player.S.book
    if (!b) return
    try {
      const p = await api.get('/api/bookmarks/books/' + b.id, { page_size: 100 })
      this.setData({ bookmarks: ((p && p.items) || []).map(m => ({
        id: m.id, chapter_id: m.chapter_id, position: m.position, note: m.note || '',
        chapter: m.chapter_title || '', time: formatTime(m.position)
      })) })
    } catch (e) { toast('读取书签失败') }
  },
  addBookmark() {
    const s = player.S
    const ch = player.current()
    if (!s.book || !ch) return
    wx.showModal({
      title: '在 ' + formatTime(s.position) + ' 添加书签', editable: true, placeholderText: '备注（可选）',
      success: async m => {
        if (!m.confirm) return
        try {
          await api.post('/api/bookmarks', { book_id: s.book.id, chapter_id: ch.id, position: Math.floor(s.position), note: m.content || '' })
          this.loadBookmarks()
        } catch (e) { toast('添加失败') }
      }
    })
  },
  jumpBookmark(e) {
    const m = this.data.bookmarks[e.currentTarget.dataset.i]
    const s = player.S
    const i = s.chapters.findIndex(c => c.id === m.chapter_id)
    if (i < 0) return toast('找不到这个章节')
    player.jump(i, m.position)
    this.close()
  },
  editBookmark(e) {
    const m = this.data.bookmarks[e.currentTarget.dataset.i]
    wx.showActionSheet({
      itemList: ['修改备注', '删除书签'],
      success: r => {
        if (r.tapIndex === 0) {
          wx.showModal({
            title: '修改备注', editable: true, content: m.note,
            success: async x => {
              if (!x.confirm) return
              try { await api.put('/api/bookmarks/' + m.id, { note: x.content || '' }); this.loadBookmarks() } catch (err) { toast('修改失败') }
            }
          })
        } else {
          wx.showModal({
            title: '删除书签', content: '确定删除这个书签吗？',
            success: async x => {
              if (!x.confirm) return
              try { await api.del('/api/bookmarks/' + m.id); this.loadBookmarks() } catch (err) { toast('删除失败') }
            }
          })
        }
      }
    })
  },
  close() { this.setData({ sheet: '' }) },
  noop() {}
})
