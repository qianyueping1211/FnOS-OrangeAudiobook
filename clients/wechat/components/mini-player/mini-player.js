const player = require('../../utils/player')
const api = require('../../utils/api')

Component({
  data: { onTab: true, show: false, title: '', book: '', cover: '', playing: false, percent: 0 },
  lifetimes: {
    attached() {
      const pages = getCurrentPages()
      const route = pages.length ? pages[pages.length - 1].route : ''
      this.setData({ onTab: ['pages/home/home', 'pages/shelf/shelf', 'pages/playlists/playlists', 'pages/mine/mine'].indexOf(route) >= 0 })
      this._off = player.subscribe(s => {
        const ch = s.chapters[s.index]
        this.setData({
          show: !!s.book,
          title: ch ? (ch.title || '第 ' + (s.index + 1) + ' 章') : '',
          book: s.book ? s.book.title : '',
          cover: s.book ? api.coverUrl(s.book, 150) : '',
          playing: s.playing,
          percent: s.duration ? Math.min(100, (s.position / s.duration) * 100) : 0
        })
      })
    },
    detached() { if (this._off) this._off() }
  },
  methods: {
    open() { wx.navigateTo({ url: '/pages/player/player' }) },
    toggle() { player.toggle() },
    next() { player.next() }
  }
})
