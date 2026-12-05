// 服务器地址：必须是已备案、HTTPS、443 端口、且不需要飞牛网关 Cookie 的域名，
// 例如把 https://listen.你的域名 反向代理到 NAS 的 3000 直连端口。
// 登录页也可以手动修改，这里只是默认值。
module.exports = {
  defaultServer: 'https://ting.yueping.cc',
  // 飞牛打印：反向代理到 NAS 6310 的域名，代理只放行带下面令牌的请求（请求头 X-Print-Token）。
  // 令牌写在代码里，仓库保持私有，不要外传小程序包；令牌要同步配置到代理里。
  printDirect: 'https://print.yueping.cc',
  printToken: '77e6b2dd0b12a319e3dd3714fb22b389f83eedf0ef3ee280'
}
