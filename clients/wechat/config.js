// 服务器地址：必须是已备案、HTTPS、443 端口、且不需要飞牛网关 Cookie 的域名，
// 例如把 https://listen.你的域名 反向代理到 NAS 的 3000 直连端口。
// 登录页也可以手动修改，这里只是默认值。
module.exports = {
  defaultServer: 'https://ting.yueping.cc',
  // 备用令牌：正常由听书后端 GET /api/print/token 提供，取不到时才用这个；确认后端稳定后可以删掉
  printToken: 'Jx9EcFEJNkkPxq-yl_6rIqn0UtY5KczB02oxKYFVOwE'
}
