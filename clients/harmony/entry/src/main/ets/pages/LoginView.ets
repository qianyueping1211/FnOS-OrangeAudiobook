import { webview } from '@kit.ArkWeb';
import { AuthStore } from '../core/AuthStore';
import { DSColor, DSPrimaryButton, DSRadius, DSSpace, DSTextField } from '../core/DesignSystem';

@Component
export struct LoginView {
  @StorageLink('auth_last_input') server: string = '';
  @StorageLink('auth_username') username: string = '';
  @StorageLink('auth_gateway_url') gatewayUrl: string = '';

  @State private password: string = '';
  @State private busy: boolean = false;
  @State private errorText: string = '';
  private webController: webview.WebviewController = new webview.WebviewController();

  private canSubmit(): boolean {
    return this.server.trim().length > 0 && this.username.trim().length > 0 && this.password.length > 0 && !this.busy;
  }

  private async submit(): Promise<void> {
    this.errorText = '';
    this.busy = true;
    try {
      const res = await AuthStore.getInstance().login(this.server, this.username, this.password);
      if (res === 'NEED_GATEWAY') {
        this.errorText = '';
      }
    } catch (e) {
      this.errorText = e instanceof Error ? e.message : '登录失败';
    } finally {
      this.busy = false;
    }
  }

  private finishGatewayLogin(): void {
    try {
      const cookie = webview.WebCookieManager.fetchCookieSync(this.gatewayUrl);
      if (cookie && cookie.length > 0) {
        AuthStore.getInstance().saveGatewayCookie(cookie);
      }
    } catch (_) {
    }
    this.gatewayUrl = '';
    if (this.canSubmit()) {
      this.submit();
    }
  }

  build() {
    Stack() {
      Scroll() {
        Column({ space: 22 }) {
          Column({ space: 12 }) {
            Image($r('app.media.icon'))
              .width(84)
              .height(84)
              .borderRadius(22)
              .shadow({ radius: 22, color: '#66FF7A1A', offsetY: 10 })
            Text('橙子听书')
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
            Text('连接你的飞牛 fnOS 有声书库')
              .fontSize(14)
              .fontColor(DSColor.TEXT_SECONDARY)
          }
          .margin({ top: 56 })

          Column({ space: 16 }) {
            Column({ space: 6 }) {
              Text('服务器地址')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(DSColor.TEXT_SECONDARY)
              DSTextField({ placeholder: '公网地址，如 nas.example.com:5666', text: $server })
              Text('自动识别 http/https 与服务路径，无需手动写内部端口或 /app/ting-reader。')
                .fontSize(11)
                .fontColor(DSColor.TEXT_SECONDARY)
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')

            Column({ space: 8 }) {
              Text('账号与密码')
                .fontSize(12)
                .fontWeight(FontWeight.Medium)
                .fontColor(DSColor.TEXT_SECONDARY)
              DSTextField({ placeholder: '用户名', text: $username })
              DSTextField({ placeholder: '密码', text: $password, isPassword: true })
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')

            if (this.errorText.length > 0) {
              Text(this.errorText)
                .fontSize(12)
                .fontColor(DSColor.DANGER)
                .width('100%')
                .padding(10)
                .backgroundColor('#1FFF453A')
                .borderRadius(DSRadius.INPUT)
            }

            DSPrimaryButton({
              title: this.busy ? '正在连接…' : '登录',
              loading: this.busy,
              isDisabled: !this.canSubmit(),
              onTap: () => { this.submit(); }
            })
              .margin({ top: 4 })
          }
          .width('100%')
          .padding(18)
          .backgroundColor(DSColor.SURFACE)
          .borderRadius(DSRadius.CARD)
          .border({ width: 0.75, color: DSColor.STROKE })
        }
        .padding({ left: 20, right: 20, bottom: 40 })
        .width('100%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(DSColor.CANVAS)

      // 飞牛网关 WebView 登录弹层
      if (this.gatewayUrl.length > 0) {
        Column() {
          Row() {
            Text('取消')
              .fontSize(15)
              .fontColor(DSColor.TEXT_SECONDARY)
              .padding(12)
              .onClick(() => { this.gatewayUrl = ''; })
            Text('飞牛账号登录')
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .layoutWeight(1)
              .textAlign(TextAlign.Center)
            Text('已完成')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.ACCENT)
              .padding(12)
              .onClick(() => { this.finishGatewayLogin(); })
          }
          .width('100%')
          .padding({ top: 36, left: 8, right: 8 })
          .backgroundColor(DSColor.CANVAS)

          Web({ src: this.gatewayUrl, controller: this.webController })
            .domStorageAccess(true)
            .javaScriptAccess(true)
            .layoutWeight(1)
            .width('100%')
        }
        .width('100%')
        .height('100%')
        .backgroundColor(DSColor.CANVAS)
      }
    }
    .width('100%')
    .height('100%')
  }
}
