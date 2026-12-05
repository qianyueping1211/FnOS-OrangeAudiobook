const api = require('../../utils/api')
const { toast } = require('../../utils/util')

// 打印选项（值就是发给打印服务的字符串）。取值对照 NAS 打印接口：
// orientation: auto / portrait / landscape；duplex: none / long / short；color_mode: color / mono
const ORIENT = [['auto', '自动'], ['portrait', '纵向'], ['landscape', '横向']]
const MORE = {
  paper_size: [['默认（A4）', ''], ['A4', 'A4'], ['A3', 'A3'], ['A5', 'A5'], ['B5', 'B5'], ['Letter', 'Letter'], ['Legal', 'Legal']],
  duplex: [['默认', ''], ['单面', 'none'], ['双面（长边翻转）', 'long'], ['双面（短边翻转）', 'short']],
  color_mode: [['默认', ''], ['彩色', 'color'], ['黑白', 'mono']]
}
const MAX_FILES = 9
// 不限制可选的文件类型，能不能打印由打印服务决定；下面两类可以在手机上预览
const DOC_EXT = ['pdf', 'doc', 'docx', 'xls', 'xlsx', 'ppt', 'pptx']
const IMG_EXT = ['jpg', 'jpeg', 'png', 'gif', 'webp', 'bmp']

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

// 失败原因：优先取服务端 JSON 里的 error / message，否则原文
function errorText(res) {
  if (res.statusCode === 401) return '登录已过期，请退出后重新登录'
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
  if (/domain list/i.test(m)) return '手机访问不了这个地址：请确认已连上和打印服务同一个 Wi-Fi；部分手机需在体验版右上角「···→打开调试」'
  if (/abort/i.test(m)) return '已取消'
  if (/timeout/i.test(m)) return '连接超时，请确认手机和打印服务在同一局域网'
  if (/fail/i.test(m)) return '无法连接打印服务：' + m.replace(/^uploadFile:fail\s*/, '')
  return m || '上传失败'
}

Page({
  data: {
    files: [],
    orient: 'auto',
    orients: ORIENT.map(o => ({ v: o[0], t: o[1] })),
    rangeMode: 'all',
    pageRange: '',
    copies: 1,
    sel: { paper_size: 0, duplex: 0, color_mode: 0 },
    L: { paper_size: labels('paper_size'), duplex: labels('duplex'), color_mode: labels('color_mode') },
    printer: '',
    showMore: false,
    printUrl: '',
    urlInput: '',
    urlNote: '',
    editingUrl: false,
    busy: false
  },

  onLoad() { this.loadUrl() },
  onUnload() { if (this.task) { try { this.task.abort() } catch (e) {} } },

  // ---- 选文件 ----
  addFiles(list) {
    const files = this.data.files.slice()
    list.forEach(f => {
      const ext = extOf(f.name)
      if (files.length >= MAX_FILES || files.some(x => x.path === f.path)) return
      files.push({ path: f.path, name: f.name, size: fmtSize(f.size), ext: ext || '文件', status: 'wait', msg: '' })
    })
    this.setData({ files })
  },
  // 本地上传：小程序没有读取手机任意本地文件的接口，能放开的上限是相册 / 拍照（图片和视频）
  pickLocal() {
    if (this.data.busy) return
    const n = MAX_FILES - this.data.files.length
    if (n <= 0) return toast('一次最多 ' + MAX_FILES + ' 个文件')
    wx.chooseMedia({
      count: n,
      mediaType: ['image', 'video'],
      sourceType: ['album', 'camera'],
      success: r => {
        const base = this.data.files.length
        this.addFiles((r.tempFiles || []).map((f, i) => {
          const m = /\.([A-Za-z0-9]+)$/.exec(f.tempFilePath || '')
          const video = f.fileType === 'video'
          return { path: f.tempFilePath, name: (video ? '视频 ' : '照片 ') + (base + i + 1) + '.' + (m ? m[1].toLowerCase() : (video ? 'mp4' : 'jpg')), size: f.size }
        }))
      },
      fail: e => { if (!/cancel/i.test((e && e.errMsg) || '')) toast('选择失败') }
    })
  },
  // 微信上传：从微信聊天（含文件传输助手）里选文件，不限类型
  pickWechat() {
    if (this.data.busy) return
    const n = MAX_FILES - this.data.files.length
    if (n <= 0) return toast('一次最多 ' + MAX_FILES + ' 个文件')
    wx.chooseMessageFile({
      count: n,
      type: 'file',
      success: r => this.addFiles((r.tempFiles || []).map(f => ({ path: f.path, name: f.name || '未命名', size: f.size }))),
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

  // ---- 预览：图片看大图，Word / Excel / PPT / PDF 用系统方式打开，其他格式不预览 ----
  preview(e) {
    const f = this.data.files[e.currentTarget.dataset.i]
    if (!f) return
    const t = f.ext.toLowerCase()
    if (IMG_EXT.indexOf(t) >= 0) {
      const imgs = this.data.files.filter(x => IMG_EXT.indexOf(x.ext.toLowerCase()) >= 0).map(x => x.path)
      return wx.previewImage({ urls: imgs, current: f.path })
    }
    if (DOC_EXT.indexOf(t) < 0) return toast('这种格式不支持预览，可直接打印')
    wx.openDocument({ filePath: f.path, fileType: t, showMenu: false, fail: () => toast('预览失败') })
  },

  // ---- 打印设置 ----
  setOrient(e) { this.setData({ orient: e.currentTarget.dataset.v }) },
  setRange(e) { this.setData({ rangeMode: e.currentTarget.dataset.v }) },
  onRange(e) { this.setData({ pageRange: e.detail.value }) },
  minus() { this.setData({ copies: Math.max(1, this.data.copies - 1) }) },
  plus() { this.setData({ copies: Math.min(99, this.data.copies + 1) }) },
  toggleMore() { this.setData({ showMore: !this.data.showMore }) },
  onPicker(e) { this.setData({ ['sel.' + e.currentTarget.dataset.key]: Number(e.detail.value) }) },
  onPrinter(e) { this.setData({ printer: e.detail.value }) },

  // ---- 打印地址：默认由听书服务器提供（本机内网地址），也可手动改 ----
  async loadUrl() {
    const custom = wx.getStorageSync('printUrl')
    if (custom) return this.setData({ printUrl: custom, urlInput: custom, urlNote: '手动填写' })
    this.setData({ urlNote: '正在向听书服务器获取…' })
    try {
      const r = await api.get('/api/print/info')
      if (r && r.upload_url) this.setData({ printUrl: r.upload_url, urlInput: r.upload_url, urlNote: '由听书服务器提供' })
      else this.setData({ printUrl: '', urlNote: '服务器没有给出打印地址，请手动填写' })
    } catch (e) {
      this.setData({ printUrl: '', urlNote: '没能从听书服务器获取，请先更新服务器或手动填写' })
    }
  },
  editUrl() { this.setData({ editingUrl: true, urlInput: this.data.printUrl }) },
  onUrlInput(e) { this.setData({ urlInput: e.detail.value }) },
  saveUrl() {
    const v = (this.data.urlInput || '').trim()
    if (!/^https?:\/\/[^\s\/]+/i.test(v)) return toast('地址要以 http:// 或 https:// 开头')
    wx.setStorageSync('printUrl', v)
    this.setData({ printUrl: v, editingUrl: false, urlNote: '手动填写' })
    toast('已保存')
  },
  resetUrl() {
    wx.removeStorageSync('printUrl')
    this.setData({ editingUrl: false })
    this.loadUrl()
  },

  normalizedRange() {
    return (this.data.pageRange || '').replace(/[，、;；]/g, ',').replace(/[－—–~～]/g, '-').replace(/\s+/g, '')
  },
  buildForm() {
    const d = this.data
    const form = { copies: String(d.copies), orientation: d.orient }
    if (d.rangeMode === 'custom') form.page_range = this.normalizedRange()
    Object.keys(MORE).forEach(k => {
      const v = MORE[k][d.sel[k]][1]
      if (v) form[k] = v
    })
    if (d.printer.trim()) form.printer = d.printer.trim()
    return form
  },

  // ---- 提交 ----
  send(url, file, form, withToken) {
    const header = withToken ? { Authorization: 'Bearer ' + (wx.getStorageSync('token') || '') } : {}
    return new Promise(resolve => {
      this.task = wx.uploadFile({
        url,
        filePath: file.path,
        name: 'file',
        formData: form,
        header,
        timeout: 120000,
        success: res => {
          let j = null
          try { j = JSON.parse(res.data) } catch (e) {}
          const ok = res.statusCode >= 200 && res.statusCode < 300 && !(j && j.success === false)
          if (ok) resolve({ ok: true, jobId: j && j.job_id })
          else resolve({ ok: false, msg: errorText(res) })
        },
        fail: err => resolve({ ok: false, net: true, msg: failText(err) }),
        complete: () => { this.task = null }
      })
    })
  },
  // 先直连内网打印服务；手机不在同一局域网、连不上时，自动改走听书服务器转发
  async upload(file, form) {
    const via = api.base() + '/api/print'
    if (!this.data.printUrl) return this.send(via, file, form, true)
    const r = await this.send(this.data.printUrl, file, form, false)
    if (r.ok || !r.net || /abort|已取消/.test(r.msg) || this.data.printUrl === via) return r
    const r2 = await this.send(via, file, form, true)
    return r2.ok ? r2 : { ok: false, msg: r2.msg + '（直连：' + r.msg + '）' }
  },
  async print() {
    const d = this.data
    if (d.busy) return
    if (!d.printUrl && !api.base()) return toast('请先在「更多设置」里填写打印地址')
    const todo = d.files.map((f, i) => i).filter(i => d.files[i].status !== 'ok')
    if (!todo.length) return toast(d.files.length ? '文件都已提交' : '请先选择要打印的文件')
    if (d.rangeMode === 'custom') {
      const r = this.normalizedRange()
      if (!/^\d+(-\d+)?(,\d+(-\d+)?)*$/.test(r)) return toast('页码格式不对，例如 1-5,8')
    }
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
