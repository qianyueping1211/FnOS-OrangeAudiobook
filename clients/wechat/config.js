// 服务器地址：必须是已备案、HTTPS、443 端口、且不需要飞牛网关 Cookie 的域名，
// 例如把 https://listen.你的域名 反向代理到 NAS 的 3000 直连端口。
// 登录页也可以手动修改，这里只是默认值。
module.exports = {
  defaultServer: 'https://ting.yueping.cc',
  // 临时：联调打印链路时先写死令牌；后端 GET /api/print/token 完成后删掉，改回从后端获取（见 pages/chat-file/index.js 的 loadBase）
  // 飞牛打印：在家时先试这个内网地址（2 秒内能连上就直连），连不上再用 print 域名
  printLan: 'http://192.168.3.11:36310',
  printToken: 'Jx9EcFEJNkkPxq-yl_6rIqn0UtY5KczB02oxKYFVOwE'
}
