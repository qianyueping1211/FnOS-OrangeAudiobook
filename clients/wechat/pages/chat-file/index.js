const api = require('../../utils/api')
const { toast } = require('../../utils/util')

// 打印流程（打印服务在 NAS 上）：
// 默认走 print 域名（反向代理到 NAS 6310，请求头 Authorization: Bearer <令牌>），在外面也能用；手动填内网地址时手机直连：
//   ① POST {base}/api/preview/async 上传文件，马上返回 task_id；每 2 秒 GET {base}/api/preview/status/<task_id> 直到 done（含 preview_token / page_count）或 failed
//   ② GET  {base}/preview/<token>/page/<n>.png     每页预览图（先 downloadFile 再显示）
//   ③ POST {base}/upload       用 preview_token 确认打印（表单，不再传文件；每个 token 只能打印一次）
// 取值对照 NAS 打印接口：orientation: auto / portrait / landscape；duplex: none / long / short；color_mode: color / mono
const ORIENT = [['auto', '自动'], ['portrait', '纵向'], ['landscape', '横向']]
const MORE = {
  paper_size: [['默认（A4）', ''], ['A4', 'A4'], ['A3', 'A3'], ['A5', 'A5'], ['B5', 'B5'], ['Letter', 'Letter'], ['Legal', 'Legal']],
  duplex: [['默认', ''], ['单面', 'none'], ['双面（长边翻转）', 'long'], ['双面（短边翻转）', 'short']],
  color_mode: [['默认', ''], ['彩色', 'color'], ['黑白', 'mono']]
}
const LINES = { direct: '直连', proxy: '代理' }
const MAX_FILES = 9
const PREVIEW_TIMEOUT = 300000  // 转换最长等待 5 分钟

let seq = 0

function labels(key) { return MORE[key].map(o => o[0]) }
function fmtSize(n) {
  n = Number(n) || 0
  if (n < 1024) return n + ' B'
  if (n < 1024 * 1024) return (n / 1024).toFixed(0) + ' KB'
  return (n / 1024 / 1024).toFixed(1) + ' MB'
}
function extOf(name) {
  const m = /\.([A-Za-z0-9]+)$/.exec(name || '')
  return m ? m[1].toUpperCase().slice(0, 4) : ''
}
// ting.xxx.xx → https://print.xxx.xx（三段以上换掉第一段，否则直接加 print.），不带端口
function printUrlFrom(server) {
  const m = /^https?:\/\/([^\/:?#]+)/i.exec(server || '')
  if (!m) return ''
  const parts = m[1].split('.')
  if (parts.length < 2 || /^\d+$/.test(parts[parts.length - 1])) return ''
  if (parts.length >= 3) parts[0] = 'print'
  else parts.unshift('print')
  return 'https://' + parts.join('.')
}
function originOf(u) {
  const m = /^(https?:\/\/[^\/\s?#]+)/i.exec(u || '')
  return m ? m[1] : ''
}
function parseJson(d) {
  if (d && typeof d === 'object') return d
  try { return JSON.parse(d) } catch (e) { return null }
}
// 失败原因：服务端 JSON 里的 message / error 等，否则原文
function msgOf(res) {
  const j = parseJson(res.data)
  let t = ''
  if (j) {
    t = j.message || j.error || j.msg || j.detail || j.reason || ''
    if (t && typeof t !== 'string') t = JSON.stringify(t)
  } else t = String(res.data || '').slice(0, 120)
  return t || ('HTTP ' + res.statusCode)
}
function failText(err) {
  const m = (err && err.errMsg) || ''
  if (/domain list/i.test(m)) return '手机访问不了这个地址：请确认已连上和打印服务同一个 Wi-Fi；部分手机需在体验版右上角「···→打开调试」'
  if (/abort/i.test(m)) return '已取消'
  if (/timeout/i.test(m)) return '连接超时，请确认手机和打印服务在同一局域网'
  if (/fail/i.test(m)) return '无法连接打印服务：' + m.replace(/^(uploadFile|request|downloadFile):fail\s*/, '')
  return m || '请求失败'
}
// 校验页码范围（如 1-5,8），返回错误说明；通过则返回 ''
function checkRange(r, count) {
  if (!/^\d+(-\d+)?(,\d+(-\d+)?)*$/.test(r)) return '页码格式不对，例如 1-5,8'
  for (const part of r.split(',')) {
    const [a, b] = part.split('-').map(Number)
    const hi = b == null ? a : b
    if (a < 1 || hi < a) return '页码范围不对：' + part
    if (count && hi > count) return '页码超出，这个文件共 ' + count + ' 页'
  }
  return ''
}

Page({
  data: {
    files: [],
    orient: 'auto',
    orients: ORIENT.map(o => ({ v: o[0], t: o[1] })),
    rangeMode: 'all',
    multi: false,
    isPc: false,
    pageRange: '',
    copies: 1,
    sel: { paper_size: 0, duplex: 0, color_mode: 0 },
    L: { paper_size: labels('paper_size'), duplex: labels('duplex'), color_mode: labels('color_mode') },
    printer: '',
    showMore: false,
    base: '',
    urlInput: '',
    urlNote: '',
    editingUrl: false,
    busy: false,
    canPrint: false,
    anyStale: false,
    pendingCount: 0,
    readyCount: 0
  },

  onLoad() {
    this.cache = {}
    // 电脑（Windows / Mac / 开发者工具）两个入口都显示；手机只保留「微信上传」
    let platform = ''
    try { platform = (wx.getDeviceInfo ? wx.getDeviceInfo() : wx.getSystemInfoSync()).platform || '' } catch (e) {}
    this.setData({ isPc: /^(windows|mac|devtools)$/i.test(platform) })
    this.baseReady = this.loadBase()
  },
  onUnload() { this.gone = true; if (this.task) { try { this.task.abort() } catch (e) {} } },

  // ---- 打印地址：默认由听书服务器提供（本机内网地址），也可手动改 ----
  // 打印通道：默认用 print 域名（把登录地址第一段换成 print，例如 ting.xxx.xx → https://print.xxx.xx，不带端口），
  // 令牌由听书服务器保存，登录后从 GET /api/print/info 取；也可在「更多设置」手动填内网地址直连。
  // 直连 https://print-upload.<主域名>，代理 https://print.<主域名>（主域名取自登录地址去掉第一段）
  lineBase(k) { return 'https://' + (k === 'direct' ? 'print-upload.' : 'print.') + this.host.split('.').slice(1).join('.') },
  applyLine(k, skipped) {
    this.line = k
    wx.setStorageSync('printLine', { host: this.host, k })
    wx.setNavigationBarTitle({ title: '飞牛打印 - ' + LINES[k] })
    this.lineErr = ''
    this.setData({ base: this.lineBase(k), urlNote: LINES[k] + '线路（令牌来自' + this.tokenFrom + '）' + (skipped ? '；' + skipped : '') }, () => this.calc())
  },
  // 探测 /api/ping：ok=通，auth=401 令牌不对，down=连不上；超时 1 秒
  probeLine(base, timeout) {
    return new Promise(resolve => {
      wx.request({
        url: base + '/api/ping',
        method: 'GET',
        timeout,
        header: { Authorization: 'Bearer ' + this.token },
        success: res => resolve({ r: res.statusCode >= 200 && res.statusCode < 300 ? 'ok' : (res.statusCode === 401 ? 'auth' : 'down'), why: 'HTTP ' + res.statusCode }),
        fail: err => resolve({ r: 'down', why: ((err && err.errMsg) || '连不上').replace(/^request:fail\s*/, '') })
      })
    })
  },
  // 先试直连 print-upload（1 秒），不通再试代理 print（3 秒）；返回是否找到可用线路
  async detectLine() {
    let auth = false
    const why = []
    for (const k of ['direct', 'proxy']) {
      const { r, why: w } = await this.probeLine(this.lineBase(k), k === 'direct' ? 1000 : 3000)
      if (r === 'ok') { this.applyLine(k, why.join('；')); return true }
      if (r === 'auth') auth = true
      why.push(LINES[k] + '：' + w)
    }
    wx.removeStorageSync('printLine')
    this.noLine((auth ? '打印令牌不对，请检查听书设置里的打印服务 token' : '连不上 NAS，请确认 NAS 在线') + '\n' + why.join('\n'))
    return false
  },
  // 没有可用线路：标题显示「未连接」，并提示原因
  noLine(msg) {
    this.lineErr = msg
    wx.setNavigationBarTitle({ title: '飞牛打印 - 未连接' })
    this.setData({ base: '', urlNote: msg })
    this.calc()
    wx.showModal({ title: '打印服务未连接', content: msg, showCancel: false, confirmText: '知道了', confirmColor: '#f97316' })
  },
  // 请求失败（网络层）后重新检测线路，最多一次
  async redetect() {
    if (this.data.base && wx.getStorageSync('printBase')) return false
    wx.removeStorageSync('printLine')
    return this.detectLine()
  },
  async loadBase() {
    const custom = wx.getStorageSync('printBase')
    if (custom) {
      this.setData({ base: custom, urlInput: custom, urlNote: '手机直连，需连着同一个 Wi-Fi' }, () => this.calc())
      return
    }
    this.setData({ base: '', urlNote: '正在向听书服务器获取打印令牌…' })
    // 令牌由听书后端保存：GET /api/print/token → {success, token}；取不到时用上次从服务器取到并缓存的
    let info = null
    try { info = await api.get('/api/print/token') } catch (e) {}
    const fromServer = (info && info.token) || ''
    if (fromServer) wx.setStorageSync('printToken', fromServer)
    const token = fromServer || wx.getStorageSync('printToken') || ''
    this.tokenFrom = fromServer ? '听书服务器' : (wx.getStorageSync('printToken') ? '本机缓存' : '无')
    this.token = token
    const url = (info && info.url) || printUrlFrom(api.base())
    this.host = url ? url.replace(/^https?:\/\//i, '').replace(/[:\/].*$/, '') : ''
    if (!this.host) this.noLine('无法从登录地址推出打印域名，请在「更多设置」手动填写')
    else if (!token) this.noLine('没有从听书服务器取到打印令牌（GET /api/print/token 没有返回 token），请到听书设置里填写打印服务 token')
    else {
      // 线路：本地 https://域名:36310 或远程 https://域名；选中的线路缓存在本机，请求失败时重新检测
      const cached = wx.getStorageSync('printLine')
      if (cached && cached.host === this.host && LINES[cached.k]) this.applyLine(cached.k)
      else await this.detectLine()
    }
    this.calc()
  },
  routes(token, n) {
    const d = this.data
    const header = d.base && !wx.getStorageSync('printBase') && this.token ? { Authorization: 'Bearer ' + this.token } : {}
    return {
      preview: d.base + '/api/preview/async',
      status: d.base + '/api/preview/status/',
      page: d.base + '/preview/' + token + '/page/' + n + '.png',
      confirm: d.base + '/upload',
      header
    }
  },
  editUrl() { this.setData({ editingUrl: true, urlInput: this.data.base }) },
  onUrlInput(e) { this.setData({ urlInput: e.detail.value }) },
  saveUrl() {
    const b = originOf((this.data.urlInput || '').trim())
    if (!b) return toast('地址要以 http:// 或 https:// 开头，例如 http://192.168.3.11:6310')
    wx.setStorageSync('printBase', b)
    this.setData({ base: b, urlInput: b, editingUrl: false, urlNote: '手动填写' })
    toast('已保存')
  },
  resetUrl() {
    wx.removeStorageSync('printBase')
    this.setData({ editingUrl: false })
    this.loadBase()
  },

  // ---- 文件列表辅助 ----
  idx(id) { return this.data.files.findIndex(f => f.id === id) },
  file(id) { return this.data.files[this.idx(id)] },
  upd(id, patch) {
    const i = this.idx(id)
    if (i < 0) return false
    const o = {}
    Object.keys(patch).forEach(k => { o['files[' + i + '].' + k] = patch[k] })
    this.setData(o, () => this.calc())
    return true
  },
  // 影响预览内容的设置：改了之后旧预览需要更新
  sig() { return [this.data.printer.trim(), MORE.paper_size[this.data.sel.paper_size][1], this.data.orient].join('|') },
  calc() {
    const sig = this.sig()
    const files = this.data.files
    const o = {}
    let stale = false
    files.forEach((f, i) => {
      const s = f.status === 'ready' && f.sig !== sig
      if (!!f.stale !== s) o['files[' + i + '].stale'] = s
      if (s) stale = true
    })
    o.anyStale = stale
    // 多个文件时不能指定页码（各文件页数不同，容易设错），自动回到全部页码
    o.multi = files.length > 1
    if (o.multi && this.data.rangeMode === 'custom') o.rangeMode = 'all'
    const pending = files.filter(f => f.status !== 'ok')
    const ready = pending.filter(f => f.status === 'ready').length
    o.pendingCount = pending.length
    o.readyCount = ready
    o.canPrint = pending.length > 0 && ready === pending.length && !stale
    this.setData(o)
  },

  // ---- 选文件 ----
  addFiles(list) {
    const files = this.data.files.slice()
    list.forEach(f => {
      if (files.length >= MAX_FILES || files.some(x => x.path === f.path)) return
      files.push({ id: ++seq, path: f.path, name: f.name, size: fmtSize(f.size), ext: extOf(f.name) || '文件', status: 'new', msg: '', token: '', pageCount: 0, pages: [], sig: '', stale: false })
    })
    this.setData({ files }, () => { this.calc(); this.runQueue() })
  },
  left() {
    const n = MAX_FILES - this.data.files.length
    if (n <= 0) toast('一次最多 ' + MAX_FILES + ' 个文件')
    return n
  },
  // 本地上传（仅电脑显示）：优先用电脑端的 wx.chooseFile（本地磁盘文件选择框，保留原文件名）；
  // 没有这个接口或调用失败时退回 wx.chooseMedia（开发者工具里也是本地选择框，但拿不到原文件名）
  pickLocal() {
    if (this.data.busy) return
    const n = this.left()
    if (n <= 0) return
    const viaMedia = () => wx.chooseMedia({
      count: n,
      mediaType: ['image', 'video'],
      sourceType: ['album', 'camera'],
      success: r => {
        const base = this.data.files.length
        this.addFiles((r.tempFiles || []).map((f, i) => {
          const m = /\.([A-Za-z0-9]+)$/.exec(f.tempFilePath || '')
          const video = f.fileType === 'video'
          return { path: f.tempFilePath, name: (/^(jpe?g|png|gif|webp|heic|bmp)$/i.test(m ? m[1] : '') ? '照片 ' : video ? '视频 ' : '文件 ') + (base + i + 1) + '.' + (m ? m[1].toLowerCase() : (video ? 'mp4' : 'jpg')), size: f.size }
        }))
      },
      fail: e => { if (!/cancel/i.test((e && e.errMsg) || '')) toast('选择失败') }
    })
    if (typeof wx.chooseFile !== 'function') return viaMedia()
    wx.chooseFile({
      count: n,
      success: r => this.addFiles((r.tempFiles || []).map(f => ({ path: f.path || f.tempFilePath, name: String(f.name || '').split(/[\\/]/).pop() || '未命名', size: f.size }))),
      fail: e => {
        const msg = (e && e.errMsg) || ''
        if (/cancel/i.test(msg)) return
        if (/not support|not exist|no permission|is not a function/i.test(msg)) return viaMedia()
        toast('选择失败')
      }
    })
  },
  // 微信上传：从微信聊天（含文件传输助手）里选文件，不限类型
  pickWechat() {
    if (this.data.busy) return
    const n = this.left()
    if (n <= 0) return
    wx.chooseMessageFile({
      count: n,
      type: 'file',
      success: r => this.addFiles((r.tempFiles || []).map(f => ({ path: f.path, name: f.name || '未命名', size: f.size }))),
      fail: e => { if (!/cancel/i.test((e && e.errMsg) || '')) toast('选择文件失败') }
    })
  },
  removeFile(e) {
    if (this.data.busy) return
    const id = e.currentTarget.dataset.id
    if (id === this.curId && this.task) { try { this.task.abort() } catch (err) {} }
    const files = this.data.files.filter(f => f.id !== id)
    this.setData({ files }, () => this.calc())
  },
  clearFiles() {
    if (this.data.busy) return
    if (this.task) { try { this.task.abort() } catch (e) {} }
    this.setData({ files: [] }, () => this.calc())
  },
  retry(e) { this.upd(e.currentTarget.dataset.id, { status: 'new', msg: '' }); this.runQueue() },
  refreshAll() {
    const sig = this.sig()
    this.data.files.forEach(f => { if (f.status === 'ready' && f.sig !== sig) this.upd(f.id, { status: 'new' }) })
    this.runQueue()
  },

  // ---- ① 生成预览 ----
  async runQueue() {
    if (this.running) return
    this.running = true
    try {
      for (;;) {
        if (this.gone) break
        const f = this.data.files.find(x => x.status === 'new')
        if (!f) break
        await this.makePreview(f.id)
      }
    } finally { this.running = false; this.calc() }
  },
  previewForm() {
    const d = this.data
    const form = { orientation: d.orient }
    const paper = MORE.paper_size[d.sel.paper_size][1]
    if (paper) form.paper_size = paper
    if (d.printer.trim()) form.printer = d.printer.trim()
    return form
  },
  // wx.uploadFile 发给服务端的文件名取自路径，临时文件名是乱码；先复制成原文件名再上传
  namedPath(f) {
    try {
      const fs = wx.getFileSystemManager()
      const dir = wx.env.USER_DATA_PATH + '/print_' + f.id
      try { fs.mkdirSync(dir, true) } catch (e) {}
      const safe = String(f.name).replace(/[\\/:*?"<>|]/g, '_') || 'file'
      const dst = dir + '/' + safe
      try { fs.unlinkSync(dst) } catch (e) {}
      fs.copyFileSync(f.path, dst)
      return dst
    } catch (e) { return f.path }
  },
  async pollPreview(id, taskId) {
    const t0 = Date.now()
    let errs = 0
    while (Date.now() - t0 < PREVIEW_TIMEOUT) {
      await new Promise(r => setTimeout(r, 2000))
      if (this.gone || !this.file(id)) return null
      const r = this.routes()
      const res = await new Promise(resolve => {
        wx.request({
          url: r.status + taskId,
          method: 'GET',
          timeout: 20000,
          header: r.header,
          success: resolve,
          fail: err => resolve({ netErr: failText(err) })
        })
      })
      if (this.gone || !this.file(id)) return null
      if (res.netErr) {
        if (++errs === 2 && await this.redetect()) continue
        if (errs >= 5) return { ok: false, msg: res.netErr }
        continue
      }
      errs = 0
      let j = res.data
      if (typeof j === 'string') j = parseJson(j)
      if (res.statusCode < 200 || res.statusCode >= 300) return { ok: false, msg: msgOf(res) }
      const st = j && j.status
      const body = j && (j.preview_token ? j : (j.result || j.data || j))
      if (st === 'done' || (!st && body && body.preview_token)) {
        if (body && body.preview_token) return { ok: true, token: body.preview_token, count: Number(body.page_count) || 0 }
        return { ok: false, msg: '预览结果里没有 preview_token' }
      }
      if (st === 'failed') return { ok: false, msg: msgOf({ data: j, statusCode: 200 }) || '转换失败' }
    }
    return { ok: false, msg: '转换超时，请重试' }
  },
  async makePreview(id) {
    const f0 = this.file(id)
    if (!f0) return
    if (this.baseReady) await this.baseReady
    if (!this.data.base) return this.upd(id, { status: 'fail', msg: this.lineErr || '还没有可用的打印地址，请稍后重试，或在「更多设置」手动填写' })
    const sig = this.sig()
    this.upd(id, { status: 'previewing', stage: '文件上传中…', msg: '', token: '', pageCount: 0, pages: [], stale: false })
    this.curId = id
    // ① 上传拿 task_id；服务端还没有 /api/preview/async（404）时退回旧的同步接口 /api/preview
    const send = (url, isAsync) => new Promise(resolve => {
      this.task = wx.uploadFile({
        url,
        header: this.routes().header,
        filePath: this.namedPath(f0),
        name: 'file',
        formData: this.previewForm(),
        timeout: isAsync ? 120000 : PREVIEW_TIMEOUT,
        success: res => {
          const j = parseJson(res.data)
          const okHttp = res.statusCode >= 200 && res.statusCode < 300 && j && j.success !== false
          if (okHttp && isAsync && j.task_id) resolve({ ok: true, taskId: j.task_id })
          else if (okHttp && !isAsync && j.preview_token) resolve({ ok: true, direct: { ok: true, token: j.preview_token, count: Number(j.page_count) || 0 } })
          else resolve({ ok: false, status: res.statusCode, msg: msgOf(res) + ' [' + res.statusCode + ' ' + url.replace(/^https?:\/\//, '') + ']' })
        },
        fail: err => resolve({ ok: false, msg: failText(err) }),
        complete: () => { this.task = null }
      })
      if (this.task && this.task.onProgressUpdate) {
        this.task.onProgressUpdate(p => { if (p) this.upd(id, { stage: p.progress < 100 ? '文件上传中 ' + p.progress + '%' : '文件上传完成，正在进行格式转换…' }) })
      }
    })
    let up = await send(this.routes().preview, true)
    if (!up.ok && !up.status && this.file(id) && await this.redetect()) up = await send(this.routes().preview, true)
    if (!up.ok && up.status === 404 && this.file(id)) up = await send(this.routes().preview.replace(/\/async$/, ''), false)
    this.curId = 0
    if (!this.file(id)) return
    if (!up.ok) return this.upd(id, { status: 'fail', msg: up.msg })
    // ② 每 2 秒查一次进度：pending → done / failed
    this.upd(id, { stage: '文件上传完成，正在进行格式转换…' })
    const r = up.direct || await this.pollPreview(id, up.taskId)
    if (!r) return
    if (!r.ok) return this.upd(id, { status: 'fail', msg: r.msg })
    this.upd(id, { status: 'ready', token: r.token, pageCount: r.count, sig, pages: [] })
  },

  // ---- ② 下载并显示预览页 ----
  downloadPage(token, n, retried) {
    return new Promise(resolve => {
      wx.downloadFile({
        url: this.routes(token, n).page,
        header: this.routes().header,
        timeout: 60000,
        success: res => resolve(res.statusCode === 200 ? res.tempFilePath : ''),
        fail: async () => {
          if (!retried && await this.redetect()) resolve(await this.downloadPage(token, n, true))
          else resolve('')
        }
      })
    })
  },
  // 点「预览」图标：下载各页后用大图预览浏览全部页
  async openPage(e) {
    const { id, p } = e.currentTarget.dataset
    const f = this.file(id)
    if (!f) return
    if (f.status !== 'ready' && f.status !== 'printing') {
      wx.showToast({ title: f.status === 'fail' ? '预览生成失败，请重试' : '预览还在生成中', icon: 'none' })
      return
    }
    const c = (this.cache[f.token] = this.cache[f.token] || {})
    const need = []
    for (let k = 1; k <= f.pageCount; k++) if (!c[k]) need.push(k)
    if (need.length) {
      wx.showLoading({ title: '加载预览…', mask: true })
      for (const k of need) {
        const path = await this.downloadPage(f.token, k)
        if (path) c[k] = path
      }
      wx.hideLoading()
    }
    const urls = []
    for (let k = 1; k <= f.pageCount; k++) if (c[k]) urls.push(c[k])
    if (!urls.length) return toast('预览图加载失败')
    wx.previewImage({ urls, current: c[p] || urls[0] })
  },

  // ---- 打印设置 ----
  setOrient(e) { this.setData({ orient: e.currentTarget.dataset.v }, () => this.calc()) },
  setRange(e) {
    const v = e.currentTarget.dataset.v
    if (v === 'custom' && this.data.files.length > 1) return toast('选了多个文件时只能打印全部页码')
    this.setData({ rangeMode: v })
  },
  onRange(e) { this.setData({ pageRange: e.detail.value }) },
  minus() { this.setData({ copies: Math.max(1, this.data.copies - 1) }) },
  plus() { this.setData({ copies: Math.min(99, this.data.copies + 1) }) },
  toggleMore() { this.setData({ showMore: !this.data.showMore }) },
  onPicker(e) { this.setData({ ['sel.' + e.currentTarget.dataset.key]: Number(e.detail.value) }, () => this.calc()) },
  onPrinter(e) { this.setData({ printer: e.detail.value }, () => this.calc()) },
  normalizedRange() {
    return (this.data.pageRange || '').replace(/[，、;；]/g, ',').replace(/[－—–~～]/g, '-').replace(/\s+/g, '')
  },

  // ---- ③ 确认打印（用预览令牌，表单提交，不再传文件）----
  confirm(f, retried) {
    const d = this.data
    const data = { preview_token: f.token, copies: String(d.copies), orientation: d.orient }
    if (d.rangeMode === 'custom') data.page_range = this.normalizedRange()
    Object.keys(MORE).forEach(k => {
      const v = MORE[k][d.sel[k]][1]
      if (v) data[k] = v
    })
    if (d.printer.trim()) data.printer = d.printer.trim()
    return new Promise(resolve => {
      wx.request({
        url: this.routes().confirm,
        method: 'POST',
        timeout: 60000,
        header: Object.assign({ 'X-Requested-With': 'XMLHttpRequest', 'content-type': 'application/x-www-form-urlencoded' }, this.routes().header),
        data,
        success: res => {
          const j = parseJson(res.data)
          if (res.statusCode >= 200 && res.statusCode < 300 && j && j.success === true) resolve({ ok: true, jobId: j.job_id })
          else resolve({ ok: false, msg: msgOf(res) })
        },
        fail: async err => {
          if (!retried && await this.redetect()) resolve(await this.confirm(f, true))
          else resolve({ ok: false, msg: failText(err) })
        }
      })
    })
  },
  // 提示（弹窗，需要点“知道了”）
  hint(content) { wx.showModal({ title: '还不能打印', content, showCancel: false, confirmText: '知道了', confirmColor: '#f97316' }) },
  async print() {
    const d = this.data
    if (d.busy) return
    if (!d.files.length) return toast('请先选择要打印的文件')
    const pending = d.files.filter(f => f.status !== 'ok')
    if (!pending.length) return toast('文件都已提交')
    // 必须所有文件都已生成预览（= 云端转换完成）才能打印
    if (pending.some(f => f.status === 'new' || f.status === 'previewing')) {
      return this.hint('还有文件正在生成预览（Word / PPT 可能要几十秒）。等所有文件的预览都出来后再点打印。')
    }
    if (pending.some(f => f.status === 'fail')) {
      return this.hint('有文件的预览没有生成成功，请点该文件的「重试」，或把它删除后再打印。')
    }
    if (d.anyStale) return this.hint('打印设置（方向、纸张或打印机）已更改，请先点「更新预览」，让预览和实际打印保持一致。')
    if (d.rangeMode === 'custom') {
      const bad = checkRange(this.normalizedRange(), 0)
      if (bad) return this.hint(bad)
      for (const f of pending) {
        const e2 = checkRange(this.normalizedRange(), f.pageCount)
        if (e2) return this.hint('「' + f.name + '」：' + e2)
      }
    }
    const todo = pending.map(f => f.id)
    this.setData({ busy: true })
    let ok = 0
    for (const id of todo) {
      let f = this.file(id)
      if (!f) continue
      if (!f.token) continue
      this.upd(id, { status: 'printing', msg: '' })
      const r = await this.confirm(f)
      if (r.ok) {
        ok++
        this.upd(id, { status: 'ok', msg: r.jobId != null ? '任务 #' + r.jobId : '已提交' })
      } else {
        // 预览令牌只能用一次：失败后清掉，重试时会重新生成预览
        this.upd(id, { status: 'fail', msg: r.msg, token: '' })
      }
    }
    this.setData({ busy: false }, () => this.calc())
    const bad = todo.length - ok
    toast(bad ? ok + ' 个已提交，' + bad + ' 个未成功' : '已提交打印')
  }
})
