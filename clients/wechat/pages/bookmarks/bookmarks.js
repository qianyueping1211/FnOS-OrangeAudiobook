const api = require('../../utils/api')
const player = require('../../utils/player')
const { formatTime, chapterTitle, toast } = require('../../utils/util')

Page({
  data: { books: [], marks: [], bookId: '', title: '', loaded: false },
  onLoad(opts) {
    this.setData({ bookId: opts.book_id || '', title: opts.title ? decodeURIComponent(opts.title) : '' })
    if (opts.title) wx.setNavigationBarTitle({ title: decodeURIComponent(opts.title) })
  },
  onShow() { this.load() },
  async onPullDownRefresh() { await this.load(); wx.stopPullDownRefresh() },
  async load() {
    try {
      if (!this.data.bookId) {
        const p = await api.get('/api/bookmarks/books', { page_size: 100 })
        this.setData({
          books: ((p && p.items) || []).map(b => ({
            id: b.book_id, title: b.book_title || '未命名', n: b.chapter_count || 0, note: b.latest_note || '',
            cover: api.coverUrl({ cover_url: b.cover_url, library_id: b.library_id, id: b.book_id }, 150)
          })),
          loaded: true
        })
      } else {
        const p = await api.get('/api/bookmarks/books/' + this.data.bookId, { page_size: 100 })
        this.setData({
          marks: ((p && p.items) || []).map(m => ({
            id: m.id, chapter_id: m.chapter_id, position: m.position, chapter: m.chapter_title || '书签',
            time: formatTime(m.position), note: m.note || ''
          })),
          loaded: true
        })
      }
    } catch (e) { this.setData({ loaded: true }) }
  },
  openBook(e) {
    const b = this.data.books[e.currentTarget.dataset.i]
    wx.navigateTo({ url: '/pages/bookmarks/bookmarks?book_id=' + b.id + '&title=' + encodeURIComponent(b.title) })
  },
  async jump(e) {
    const m = this.data.marks[e.currentTarget.dataset.i]
    try {
      const [book, chapters] = await Promise.all([
        api.get('/api/books/' + this.data.bookId),
        api.get('/api/books/' + this.data.bookId + '/chapters')
      ])
      const list = (chapters || []).slice().sort((a, b) => (a.chapter_index || 0) - (b.chapter_index || 0))
      const i = list.findIndex(c => c.id === m.chapter_id)
      if (i < 0) return toast('找不到这个章节')
      player.load(book, list, i, m.position)
      wx.navigateTo({ url: '/pages/player/player' })
    } catch (err) { toast('打开失败') }
  },
  more(e) {
    const m = this.data.marks[e.currentTarget.dataset.i]
    wx.showActionSheet({
      itemList: ['修改备注', '删除书签'],
      success: r => {
        if (r.tapIndex === 0) {
          wx.showModal({
            title: '修改备注', editable: true, content: m.note,
            success: async x => {
              if (!x.confirm) return
              try { await api.put('/api/bookmarks/' + m.id, { note: x.content || '' }); this.load() } catch (err) { toast('修改失败') }
            }
          })
        } else {
          wx.showModal({
            title: '删除书签', content: '确定删除这个书签吗？',
            success: async x => {
              if (!x.confirm) return
              try { await api.del('/api/bookmarks/' + m.id); this.load() } catch (err) { toast('删除失败') }
            }
          })
        }
      }
    })
  }
})
