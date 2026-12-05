const { toast } = require('../../utils/util')

// ---- 打印选项（值是发给打印服务的字符串；第一项“默认”表示不发送，交给打印机/服务端决定）----
// 若打印服务实际接受的取值不同，只需改这里。
const OPTIONS = {
  paper_size: [['默认', ''], ['A4', 'A4'], ['A3', 'A3'], ['A5', 'A5'], ['B5', 'B5'], ['Letter', 'Letter'], ['Legal', 'Legal']],
  orientation: [['默认', ''], ['纵向', 'portrait'], ['横向', 'landscape']],
  duplex: [['默认', ''], ['单面', 'off'], ['双面（长边翻转）', 'long'], ['双面（短边翻转）', 'short']],
  color_mode: [['默认', ''], ['彩色', 'color'], ['黑白', 'mono']]
}
const PRINT_PORT = 6310
const MAX_FILES = 9

function labels(key) { return OPTIONS[key].map(o => o[0]) }

// 默认打印服务地址：和听书同一台机器（取听书服务器的主机名），端口 6310
function defaultBase() {
  const m = /^https?:\/\/([^\/:]+)/i.exec(wx.getStorageSync('server') || '')
  return m ? 'http://' + m[1] + ':' + PRINT_PORT : 'http://192.168.1.2:' + PRINT_PORT
}

function fmtSize(n) {
  n = Number(n) || 0
  if (n < 1024) return n + ' B'
  if (n < 1024 * 1024) return (n / 1024).toFixed(0) + ' KB'
  return (n / 1024 / 1024).toFixed(1) + ' MB'
}

function extOf(name) {
  const m = /\.([A-Za-z0-9]+)$/.exec(name || '')
  return m ? m[1].toUpperCase().slice(0, 4) : '文件'
}

// 从失败响应里取原因：优先 JSON 里的 error/message，否则原文
function errorText(res) {
  let t = ''
  try {
    const j = JSON.parse(res.data)
    t = j.error || j.message || j.msg || j.detail || j.reason || ''
    if (t && typeof t !== 'string') t = JSON.stringify(t)
  } catch (e) { t = String(res.data || '').slice(0, 120) }
  return t || ('HTTP ' + res.statusCode)
}

function failText(err) {
  const m = (err && err.errMsg) || ''
  if (/domain list/i.test(m)) return '地址不在小程序合法域名内（真机体验版可在右上角「···→打开调试」临时绕过）'
  if (/abort/i.test(m)) return '已取消'
  if (/timeout/i.test(m)) return '连接超时，请确认手机能访问打印服务'
  if (/fail/i.test(m)) return '无法连接打印服务：' + m.replace(/^uploadFile:fail\s*/, '')
  return m || '上传失败'
}

Page({
  data: {
    printBase: '',
    editing: false,
    baseInput: '',
    files: [],
    printer: '',
    copies: 1,
    pageRange: '',
    sel: { paper_size: 0, orientation: 0, duplex: 0, color_mode: 0 },
    L: { paper_size: labels('paper_size'), orientation: labels('orientation'), duplex: labels('duplex'), color_mode: labels('color_mode') },
    showOpts: true,
    busy: false
  },

  onLoad() {
    const base = wx.getStorageSync('printBase') || defaultBase()
    this.setData({ printBase: base, baseInput: base })
  },
  onUnload() { if (this.task) { try { this.task.abort() } catch (e) {} } },

  // ---- 打印服务地址 ----
  editBase() { this.setData({ editing: true, baseInput: this.data.printBase }) },
  onBaseInput(e) { this.setData({ baseInput: e.detail.value }) },
  saveBase() {
    let v = (this.data.baseInput || '').trim().replace(/\/+$/, '').replace(/\/api\/print$/i, '')
    if (!/^https?:\/\/[^\s\/]+/i.test(v)) return toast('地址要以 http:// 或 https:// 开头')
    wx.setStorageSync('printBase', v)
    this.setData({ printBase: v, editing: false })
    toast('已保存')
  },
  resetBase() {
    wx.removeStorageSync('printBase')
    const v = defaultBase()
    this.setData({ printBase: v, baseInput: v, editing: false })
  },

  // ---- 选文件 ----
  choose() {
    if (this.data.busy) return
    const left = MAX_FILES - this.data.files.length
    if (left <= 0) return toast('一次最多 ' + MAX_FILES + ' 个文件')
    wx.chooseMessageFile({
      count: left,
      type: 'file',
      success: r => {
        const files = this.data.files.slice()
        ;(r.tempFiles || []).forEach(f => {
          if (files.some(x => x.path === f.path)) return
          files.push({ path: f.path, name: f.name || '未命名', size: fmtSize(f.size), ext: extOf(f.name), status: 'wait', msg: '' })
        })
        this.setData({ files })
      },
      fail: e => { if (!/cancel/i.test((e && e.errMsg) || '')) toast('选择文件失败') }
    })
  },
  removeFile(e) {
    if (this.data.busy) return
    const files = this.data.files.slice()
    files.splice(e.currentTarget.dataset.i, 1)
    this.setData({ files })
  },
  clearFiles() { if (!this.data.busy) this.setData({ files: [] }) },

  // ---- 选项 ----
  toggleOpts() { this.setData({ showOpts: !this.data.showOpts }) },
  onPicker(e) {
    const key = e.currentTarget.dataset.key
    this.setData({ ['sel.' + key]: Number(e.detail.value) })
  },
  onPrinter(e) { this.setData({ printer: e.detail.value }) },
  onRange(e) { this.setData({ pageRange: e.detail.value }) },
  minus() { this.setData({ copies: Math.max(1, this.data.copies - 1) }) },
  plus() { this.setData({ copies: Math.min(99, this.data.copies + 1) }) },

  buildForm() {
    const d = this.data
    const form = { copies: String(d.copies) }
    if (d.printer.trim()) form.printer = d.printer.trim()
    if (d.pageRange.trim()) form.page_range = d.pageRange.trim().replace(/，/g, ',').replace(/\s+/g, '')
    Object.keys(OPTIONS).forEach(k => {
      const v = OPTIONS[k][d.sel[k]][1]
      if (v) form[k] = v
    })
    return form
  },

  // ---- 提交 ----
  upload(file, form) {
    return new Promise(resolve => {
      this.task = wx.uploadFile({
        url: this.data.printBase + '/api/print',
        filePath: file.path,
        name: 'file',
        formData: form,
        timeout: 120000,
        success: res => {
          let j = null
          try { j = JSON.parse(res.data) } catch (e) {}
          if (res.statusCode === 200 && j && j.success === true) resolve({ ok: true, jobId: j.job_id })
          else resolve({ ok: false, msg: errorText(res) })
        },
        fail: err => resolve({ ok: false, msg: failText(err) }),
        complete: () => { this.task = null }
      })
    })
  },
  async print() {
    if (this.data.busy) return
    const todo = this.data.files.map((f, i) => i).filter(i => this.data.files[i].status !== 'ok')
    if (!todo.length) return toast(this.data.files.length ? '文件都已提交' : '请先选择文件')
    const form = this.buildForm()
    this.setData({ busy: true })
    let ok = 0
    for (const i of todo) {
      this.setData({ ['files[' + i + '].status']: 'up', ['files[' + i + '].msg']: '' })
      const r = await this.upload(this.data.files[i], form)
      if (r.ok) {
        ok++
        this.setData({ ['files[' + i + '].status']: 'ok', ['files[' + i + '].msg']: r.jobId != null ? '任务 #' + r.jobId : '已提交' })
      } else {
        this.setData({ ['files[' + i + '].status']: 'fail', ['files[' + i + '].msg']: r.msg })
      }
    }
    this.setData({ busy: false })
    const bad = todo.length - ok
    toast(bad ? ok + ' 个已提交，' + bad + ' 个失败' : '已提交打印')
  }
})
