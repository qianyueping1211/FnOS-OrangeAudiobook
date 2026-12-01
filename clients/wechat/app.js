const player = require('./utils/player')

App({
  onLaunch() {
    player.init()
  },
  globalData: {}
})
