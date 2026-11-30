import { DSColor } from '../core/DesignSystem';

/// 网易云风格黑胶唱片（外层磨砂光环 + 67% 大圆形封面 + 高悬居中弯折唱臂，暂停时旋转 -34° 完全抬离碟盘）
@Component
export struct VinylCover {
  @Prop url: string = '';
  @Prop @Watch('onPlayChanged') playing: boolean = false;
  @Prop discSize: number = 256;

  @State private angle: number = 0;
  private timerId: number = -1;
  private armCtx: CanvasRenderingContext2D = new CanvasRenderingContext2D(new RenderingContextSettings(true));

  aboutToAppear(): void {
    if (this.playing) {
      this.startSpin();
    }
  }

  aboutToDisappear(): void {
    this.stopSpin();
  }

  onPlayChanged(): void {
    if (this.playing) {
      this.startSpin();
    } else {
      this.stopSpin();
    }
  }

  private startSpin(): void {
    if (this.timerId >= 0) {
      return;
    }
    this.timerId = setInterval(() => {
      this.angle = (this.angle + 0.85) % 360;
    }, 33);
  }

  private stopSpin(): void {
    if (this.timerId >= 0) {
      clearInterval(this.timerId);
      this.timerId = -1;
    }
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // 唱片整体下移 64vp，给顶部高悬唱臂留足呼吸高度
      Stack({ alignContent: Alignment.Center }) {
        // 1. 外层半透明磨砂托盘环
        Circle()
          .width(this.discSize + 24)
          .height(this.discSize + 24)
          .fill('#14FFFFFF')
          .stroke('#1CFFFFFF')
          .strokeWidth(1)

        // 2. 旋转的黑胶碟盘 + 67% 大圆形封面
        Stack({ alignContent: Alignment.Center }) {
          Circle()
            .width(this.discSize)
            .height(this.discSize)
            .fill('#0B0B0D')
            .stroke('#CC000000')
            .strokeWidth(2)

          // 同心音轨纹路 + 黑胶哑光反光光泽
          Circle()
            .width(this.discSize)
            .height(this.discSize)
            .fill(Color.Transparent)
            .sweepGradient({
              center: [this.discSize / 2, this.discSize / 2],
              start: 0,
              end: 360,
              colors: [['#00FFFFFF', 0.0], ['#1CFFFFFF', 0.12], ['#00FFFFFF', 0.25], ['#00FFFFFF', 0.5], ['#1CFFFFFF', 0.62], ['#00FFFFFF', 0.75], ['#00FFFFFF', 1.0]]
            })
            .borderRadius(999)
          Circle().width(this.discSize - 14).height(this.discSize - 14).fill(Color.Transparent).stroke('#14FFFFFF').strokeWidth(0.8)
          Circle().width(this.discSize - 28).height(this.discSize - 28).fill(Color.Transparent).stroke('#0EFFFFFF').strokeWidth(0.8)
          Circle().width(this.discSize - 42).height(this.discSize - 42).fill(Color.Transparent).stroke('#14FFFFFF').strokeWidth(0.8)
          Circle().width(this.discSize - 56).height(this.discSize - 56).fill(Color.Transparent).stroke('#0EFFFFFF').strokeWidth(0.8)

          // 居中 67% 圆形封面
          Image(this.url.length > 0 ? this.url : $r('app.media.icon'))
            .width(Math.round(this.discSize * 0.67))
            .height(Math.round(this.discSize * 0.67))
            .objectFit(ImageFit.Cover)
            .borderRadius(999)
            .border({ width: 3, color: '#B3000000' })
        }
        .width(this.discSize)
        .height(this.discSize)
        .rotate({ angle: this.angle })
        .shadow({ radius: 24, color: '#99000000', offsetY: 12 })
      }
      .margin({ top: 64 })

      // 3. 顶部居中高悬弯折白色唱臂（Canvas 精确绘制 + 弹簧落针/抬针）
      Canvas(this.armCtx)
        .width(160)
        .height(166)
        .onReady(() => {
          const ctx = this.armCtx;
          ctx.clearRect(0, 0, 160, 166);

          // 弯折白色唱杆
          ctx.beginPath();
          ctx.moveTo(80, 11);
          ctx.quadraticCurveTo(85, 58, 96, 94);
          ctx.lineTo(138, 142);
          ctx.strokeStyle = '#F5FFFFFF';
          ctx.lineWidth = 5;
          ctx.lineCap = 'round';
          ctx.lineJoin = 'round';
          ctx.stroke();

          // 拟真唱头
          ctx.save();
          ctx.translate(141, 145);
          ctx.rotate(-40 * Math.PI / 180);
          ctx.fillStyle = '#FFFFFF';
          ctx.fillRect(-7, -12, 14, 24);
          ctx.fillStyle = '#40000000';
          ctx.fillRect(-4, -3, 8, 1.5);
          ctx.fillRect(-4, 2, 8, 1.5);
          ctx.restore();

          // 顶部中心金属转轴
          ctx.beginPath();
          ctx.arc(80, 11, 11, 0, Math.PI * 2);
          ctx.fillStyle = '#FFFFFF';
          ctx.fill();
          ctx.beginPath();
          ctx.arc(80, 11, 4, 0, Math.PI * 2);
          ctx.fillStyle = '#C8C8C8';
          ctx.fill();
        })
        .rotate({
          angle: this.playing ? 0 : -34,
          centerX: 80,
          centerY: 11
        })
        .animation({ duration: 480, curve: Curve.EaseOut })
    }
    .width(this.discSize + 24)
    .height(this.discSize + 88)
  }
}
