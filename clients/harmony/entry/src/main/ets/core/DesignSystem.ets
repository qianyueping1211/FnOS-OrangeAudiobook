// 橙子听书 · HarmonyOS 统一设计系统（1:1 对齐 iOS 方案 B 沉浸流媒体风）

export class DSColor {
  static readonly ACCENT: string = '#FF7A1A';
  static readonly ACCENT_SOFT: string = '#29FF7A1A';
  static readonly CANVAS: string = '#0D0E12';
  static readonly SURFACE: string = '#12FFFFFF';
  static readonly SURFACE_ELEVATED: string = '#1AFFFFFF';
  static readonly STROKE: string = '#18FFFFFF';
  static readonly DIVIDER: string = '#16FFFFFF';
  static readonly TEXT_PRIMARY: string = '#F7F8FA';
  static readonly TEXT_SECONDARY: string = '#9A9FA8';
  static readonly SUCCESS: string = '#34C759';
  static readonly SUCCESS_SOFT: string = '#2634C759';
  static readonly DANGER: string = '#FF453A';
  static readonly PURPLE: string = '#AF52DE';
  static readonly PURPLE_SOFT: string = '#29AF52DE';
  static readonly RED: string = '#FF453A';
  static readonly RED_SOFT: string = '#29FF453A';
  static readonly BLUE: string = '#0A84FF';
  static readonly BLUE_SOFT: string = '#290A84FF';
}

export class DSSpace {
  static readonly XS: number = 4;
  static readonly SM: number = 8;
  static readonly MD: number = 12;
  static readonly PAGE: number = 16;
  static readonly PLAYER_PAGE: number = 24;
  static readonly GRID: number = 14;
  static readonly SECTION: number = 22;
  static readonly STATUS_BAR: number = 42;
}

export class DSRadius {
  static readonly COVER_SM: number = 8;
  static readonly COVER_MD: number = 12;
  static readonly COVER_LG: number = 16;
  static readonly COVER_XL: number = 20;
  static readonly INPUT: number = 12;
  static readonly BUTTON: number = 14;
  static readonly CARD: number = 16;
  static readonly FLOATING: number = 18;
  static readonly PILL: number = 999;
}

export class DSHeight {
  static readonly TOUCH_MIN: number = 44;
  static readonly INPUT: number = 48;
  static readonly SEARCH: number = 40;
  static readonly BUTTON: number = 48;
  static readonly COMPACT_BTN: number = 32;
  static readonly CHIP: number = 32;
  static readonly TAG: number = 22;
  static readonly SEGMENTED: number = 34;
}

/// 统一矢量图标组件（SVG + fillColor 染色，彻底替代 Emoji/Unicode）
@Component
export struct DSIcon {
  @Prop icon: Resource = $r('app.media.ic_home');
  @Prop iconSize: number = 20;
  @Prop tint: string = DSColor.TEXT_PRIMARY;

  build() {
    Image(this.icon)
      .width(this.iconSize)
      .height(this.iconSize)
      .fillColor(this.tint)
      .objectFit(ImageFit.Contain)
  }
}

/// 沉浸式封面模糊光晕背景（1:1 对齐 iOS AmbientGlowBackdrop，用于详情页/书单页/系列页）
@Component
export struct AmbientGlowBackdrop {
  @Prop url: string = '';
  @Prop glowHeight: number = 360;

  build() {
    Stack({ alignContent: Alignment.Top }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(DSColor.CANVAS)

      if (this.url.length > 0) {
        Image(this.url)
          .width('100%')
          .height(this.glowHeight)
          .objectFit(ImageFit.Cover)
          .blur(65)
          .opacity(0.38)
      } else {
        Column()
          .width('100%')
          .height(this.glowHeight)
          .radialGradient({
            center: ['20%', '0%'],
            radius: 320,
            colors: [['#33FF7A1A', 0.0], ['#000D0E12', 1.0]]
          })
      }

      Column()
        .width('100%')
        .height(this.glowHeight + 40)
        .linearGradient({
          angle: 180,
          colors: [['#200D0E12', 0.0], ['#B80D0E12', 0.58], ['#FF0D0E12', 0.92]]
        })
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct HairlineDivider {
  @Prop leading: number = 84;

  build() {
    Row()
      .width('100%')
      .height(0.5)
      .backgroundColor(DSColor.DIVIDER)
      .margin({ left: this.leading })
  }
}

@Component
export struct DSChip {
  @Prop title: string = '';
  @Prop active: boolean = false;
  onTap: () => void = () => {};

  build() {
    Text(this.title)
      .fontSize(13)
      .fontWeight(this.active ? FontWeight.Bold : FontWeight.Medium)
      .fontColor(this.active ? '#FFFFFF' : DSColor.TEXT_SECONDARY)
      .maxLines(1)
      .padding({ left: 14, right: 14 })
      .height(DSHeight.CHIP)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.active ? DSColor.ACCENT : DSColor.SURFACE)
      .borderRadius(DSRadius.PILL)
      .border({ width: this.active ? 0 : 0.75, color: DSColor.STROKE })
      .onClick(() => this.onTap())
  }
}

@Component
export struct DSTag {
  @Prop title: string = '';
  @Prop tint: string = DSColor.ACCENT;

  build() {
    Text(this.title)
      .fontSize(11)
      .fontWeight(FontWeight.Medium)
      .fontColor(this.tint)
      .padding({ left: 8, right: 8 })
      .height(DSHeight.TAG)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.tint === DSColor.SUCCESS ? DSColor.SUCCESS_SOFT : DSColor.ACCENT_SOFT)
      .borderRadius(DSRadius.PILL)
  }
}

@Component
export struct OrangeSegmentedControl {
  @Prop titles: string[] = [];
  @Link selection: number;

  build() {
    Row({ space: 3 }) {
      ForEach(this.titles, (title: string, idx: number) => {
        Text(title)
          .fontSize(13)
          .fontWeight(this.selection === idx ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.selection === idx ? '#FFFFFF' : DSColor.TEXT_SECONDARY)
          .layoutWeight(1)
          .height(28)
          .textAlign(TextAlign.Center)
          .backgroundColor(this.selection === idx ? DSColor.ACCENT : Color.Transparent)
          .borderRadius(DSRadius.PILL)
          .onClick(() => {
            animateTo({ duration: 200, curve: Curve.EaseOut }, () => {
              this.selection = idx;
            });
          })
      }, (title: string, idx: number) => `${idx}_${title}`)
    }
    .width('100%')
    .height(DSHeight.SEGMENTED)
    .padding(3)
    .backgroundColor(DSColor.SURFACE)
    .borderRadius(DSRadius.PILL)
    .border({ width: 0.75, color: DSColor.STROKE })
  }
}

@Component
export struct DSPrimaryButton {
  @Prop title: string = '';
  @Prop icon: Resource | null = null;
  @Prop loading: boolean = false;
  @Prop isDisabled: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 7 }) {
      if (this.loading) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color('#FFFFFF')
      } else if (this.icon !== null) {
        DSIcon({ icon: this.icon, iconSize: 16, tint: '#FFFFFF' })
      }
      Text(this.title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#FFFFFF')
        .maxLines(1)
    }
    .width('100%')
    .height(DSHeight.BUTTON)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(DSColor.ACCENT)
    .opacity(this.isDisabled || this.loading ? 0.45 : 1.0)
    .borderRadius(DSRadius.BUTTON)
    .shadow({ radius: 14, color: '#4DFF7A1A', offsetY: 5 })
    .onClick(() => {
      if (!this.isDisabled && !this.loading) {
        this.onTap();
      }
    })
  }
}

@Component
export struct DSSecondaryButton {
  @Prop title: string = '';
  @Prop icon: Resource | null = null;
  onTap: () => void = () => {};

  build() {
    Row({ space: 6 }) {
      if (this.icon !== null) {
        DSIcon({ icon: this.icon, iconSize: 16, tint: DSColor.TEXT_PRIMARY })
      }
      Text(this.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor(DSColor.TEXT_PRIMARY)
        .maxLines(1)
    }
    .height(DSHeight.BUTTON)
    .padding({ left: 18, right: 18 })
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(DSColor.SURFACE)
    .borderRadius(DSRadius.BUTTON)
    .border({ width: 0.75, color: DSColor.STROKE })
    .onClick(() => this.onTap())
  }
}

@Component
export struct DSSearchField {
  @Prop placeholder: string = '搜索书名、作者、演播者';
  @Link text: string;
  @Prop showSearchButton: boolean = false;
  onSubmit: () => void = () => {};

  build() {
    Row({ space: 8 }) {
      DSIcon({ icon: $r('app.media.ic_search'), iconSize: 16, tint: DSColor.TEXT_SECONDARY })
      TextInput({ text: this.text, placeholder: this.placeholder })
        .placeholderColor(DSColor.TEXT_SECONDARY)
        .fontColor(DSColor.TEXT_PRIMARY)
        .fontSize(15)
        .enterKeyType(EnterKeyType.Search)
        .backgroundColor(Color.Transparent)
        .layoutWeight(1)
        .height(DSHeight.SEARCH)
        .onChange((val: string) => {
          this.text = val;
        })
        .onSubmit(() => {
          this.onSubmit();
        })
      if (this.text.length > 0) {
        Row() {
          DSIcon({ icon: $r('app.media.ic_close'), iconSize: 14, tint: DSColor.TEXT_SECONDARY })
        }
        .padding(6)
        .onClick(() => {
          this.text = '';
        })
      }
      if (this.showSearchButton) {
        Text('搜索')
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .padding({ left: 12, right: 12 })
          .height(28)
          .textAlign(TextAlign.Center)
          .backgroundColor(DSColor.ACCENT)
          .borderRadius(DSRadius.PILL)
          .onClick(() => {
            this.onSubmit();
          })
      }
    }
    .width('100%')
    .height(DSHeight.SEARCH)
    .padding({ left: 12, right: 6 })
    .backgroundColor(DSColor.SURFACE)
    .borderRadius(DSRadius.INPUT)
    .border({ width: 0.75, color: DSColor.STROKE })
  }
}

@Component
export struct DSTextField {
  @Prop placeholder: string = '';
  @Link text: string;
  @Prop isPassword: boolean = false;
  @Prop isNumber: boolean = false;

  build() {
    TextInput({ text: this.text, placeholder: this.placeholder })
      .placeholderColor(DSColor.TEXT_SECONDARY)
      .fontColor(DSColor.TEXT_PRIMARY)
      .fontSize(15)
      .type(this.isPassword ? InputType.Password : (this.isNumber ? InputType.Number : InputType.Normal))
      .width('100%')
      .height(DSHeight.INPUT)
      .padding({ left: 14, right: 14 })
      .backgroundColor(DSColor.SURFACE)
      .borderRadius(DSRadius.INPUT)
      .border({ width: 0.75, color: DSColor.STROKE })
      .onChange((val: string) => {
        this.text = val;
      })
  }
}
