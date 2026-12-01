const api = require('../../utils/api')
const { toast } = require('../../utils/util')
const config = require('../../config')

Page({
  data: { server: '', username: '', password: '', busy: false },
  onLoad() {
    this.setData({
      server: wx.getStorageSync('server') || config.defaultServer || '',
      username: wx.getStorageSync('username') || ''
    })
  },
  onInput(e) { this.setData({ [e.currentTarget.dataset.k]: e.detail.value }) },
  async submit() {
    let { server, username, password } = this.data
    server = server.trim().replace(/\/+$/, '')
    if (!/^https:\/\//.test(server)) return toast('服务器地址必须以 https:// 开头')
    if (!username || !password) return toast('请输入用户名和密码')
    this.setData({ busy: true })
    try {
      wx.setStorageSync('server', server)
      // 先探测地址是否可用
      const h = await api.raw('GET', '/api/health', { timeout: 8000 })
      if (h.statusCode !== 200 || typeof h.data === 'string') {
        throw new Error('这个地址不是听书服务（若是飞牛网关地址，需要换成不经网关的 HTTPS 地址）')
      }
      const res = await api.post('/api/auth/login', { username, password })
      wx.setStorageSync('token', res.token)
      wx.setStorageSync('user', res.user || {})
      wx.setStorageSync('username', username)
      api.clearCache()
      wx.switchTab({ url: '/pages/home/home' })
    } catch (e) {
      toast(e.message || '登录失败')
    }
    this.setData({ busy: false })
  }
})
