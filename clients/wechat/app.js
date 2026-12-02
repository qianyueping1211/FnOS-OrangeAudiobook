const player = require('./utils/player')

App({
  onLaunch() {
    // 迁移：旧域名已弃用，清掉缓存的地址与登录状态，登录页会改用 config.js 的默认地址
    try {
      if (/yueping1211/.test(wx.getStorageSync('server') || '')) {
        wx.removeStorageSync('server')
        wx.removeStorageSync('token')
      }
    } catch (e) {}
    player.init()
  },
  globalData: {}
})
