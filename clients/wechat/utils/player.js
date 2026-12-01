// 全局播放器：基于 wx.getBackgroundAudioManager，支持后台播放、锁屏控制。
const api = require('./api')

const S = {
  book: null,
  chapters: [],
  index: -1,
  playing: false,
  loading: false,
  error: '',
  position: 0,
  duration: 0,
  rate: 1,
  sleepEnd: 0,
  sleepEpisodes: 0
}

let bam = null
let subs = []
let sleepTimer = null
let token = 0
let lastReport = 0

function emit() {
  subs.forEach(f => { try { f(S) } catch (e) {} })
}

function subscribe(fn) {
  subs.push(fn)
  fn(S)
  return () => { subs = subs.filter(x => x !== fn) }
}

function current() { return S.chapters[S.index] || null }

function report(position, start) {
  const ch = current()
  if (!S.book || !ch) return
  lastReport = Date.now()
  const body = {
    book_id: S.book.id,
    chapter_id: ch.id,
    position: Math.floor(position),
    duration: Math.floor(S.duration || ch.duration || 0)
  }
  if (start !== undefined) body.playback_start = start
  api.post('/api/progress', body).catch(() => {})
}

async function prepare(chapterId, my) {
  // 在线书源：服务端先下载 / 转码，202 表示还没好
  for (let i = 0; i < 90; i++) {
    if (my !== token) return false
    try {
      const res = await api.raw('GET', '/api/stream/' + chapterId, { query: { prepare: 'true' } })
      if (res.statusCode !== 202) return true
    } catch (e) {
      return true
    }
    await new Promise(r => setTimeout(r, 1000))
  }
  return true
}

async function playChapter(index, start) {
  const ch = S.chapters[index]
  if (!ch || !S.book) return
  const my = ++token
  S.index = index
  S.loading = true
  S.error = ''
  S.position = start || 0
  S.duration = ch.duration || 0
  emit()
  if (S.book.library_type === 'source') {
    const ok = await prepare(ch.id, my)
    if (!ok || my !== token) return
  }
  bam.title = ch.title || '第 ' + (index + 1) + ' 章'
  bam.epname = S.book.title || ''
  bam.singer = S.book.author || ''
  const cover = api.coverUrl(S.book, 600)
  if (cover) bam.coverImgUrl = cover
  bam.playbackRate = S.rate
  bam.startTime = start > 1 ? start : 0
  bam.src = api.streamUrl(ch.id)
  report(start || 0, start || 0)
}

function init() {
  if (bam) return
  bam = wx.getBackgroundAudioManager()
  const saved = Number(wx.getStorageSync('rate'))
  if (saved > 0) S.rate = saved
  bam.onCanplay(() => {
    S.loading = false
    if (bam.duration) S.duration = bam.duration
    try { bam.playbackRate = S.rate } catch (e) {}
    emit()
  })
  bam.onPlay(() => { S.playing = true; S.loading = false; S.error = ''; emit() })
  bam.onPause(() => { S.playing = false; report(S.position); emit() })
  bam.onStop(() => { S.playing = false; emit() })
  bam.onWaiting(() => { S.loading = true; emit() })
  bam.onTimeUpdate(() => {
    S.position = bam.currentTime || 0
    if (bam.duration) S.duration = bam.duration
    S.loading = false
    if (Date.now() - lastReport > 15000) report(S.position)
    emit()
  })
  bam.onEnded(() => {
    report(S.duration || S.position)
    if (S.sleepEpisodes > 0) {
      S.sleepEpisodes -= 1
      if (S.sleepEpisodes === 0) { S.playing = false; emit(); return }
    }
    if (S.index + 1 < S.chapters.length) playChapter(S.index + 1, 0)
    else { S.playing = false; emit() }
  })
  bam.onError(() => {
    S.playing = false
    S.loading = false
    S.error = '播放失败，请检查网络或服务器地址'
    emit()
  })
  bam.onNext(() => next())
  bam.onPrev(() => prev())
}

// 开始播放一本书。start 为起始秒数
function load(book, chapters, index, start) {
  init()
  const sameBook = S.book && S.book.id === book.id
  S.book = book
  S.chapters = chapters
  if (sameBook && S.index === index && S.playing && !start) return
  playChapter(index, start || 0)
}

function toggle() {
  if (!bam || !S.book) return
  if (S.playing) bam.pause()
  else if (bam.src) bam.play()
  else playChapter(S.index, S.position)
}

function seek(sec) {
  if (!bam) return
  const t = Math.max(0, Math.min(sec, S.duration || sec))
  bam.seek(t)
  S.position = t
  emit()
}

function skip(delta) { seek((S.position || 0) + delta) }
function next() { if (S.index + 1 < S.chapters.length) playChapter(S.index + 1, 0) }
function prev() {
  if (S.position > 5) return seek(0)
  if (S.index > 0) playChapter(S.index - 1, 0)
}
function jump(index, start) { playChapter(index, start || 0) }

function setRate(r) {
  S.rate = r
  wx.setStorageSync('rate', r)
  if (bam) { try { bam.playbackRate = r } catch (e) {} }
  emit()
}

function clearSleep() {
  if (sleepTimer) clearTimeout(sleepTimer)
  sleepTimer = null
  S.sleepEnd = 0
  S.sleepEpisodes = 0
}

function setSleepMinutes(min) {
  clearSleep()
  if (!(min > 0)) { emit(); return }
  S.sleepEnd = Date.now() + min * 60000
  sleepTimer = setTimeout(() => {
    sleepTimer = null
    S.sleepEnd = 0
    if (bam) bam.pause()
    emit()
  }, min * 60000)
  emit()
}

function setSleepEpisodes(n) {
  clearSleep()
  S.sleepEpisodes = n > 0 ? n : 0
  emit()
}

module.exports = {
  S, init, subscribe, current, load, toggle, seek, skip, next, prev, jump,
  setRate, setSleepMinutes, setSleepEpisodes, clearSleep
}
