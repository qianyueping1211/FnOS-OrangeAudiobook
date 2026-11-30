// 橙子听书 · HarmonyOS 统一设计系统（严格对齐 docs/design-system.md）

export class DSColor {
  static readonly ACCENT: string = '#FF7A1A';
  static readonly ACCENT_SOFT: string = '#29FF7A1A';
  static readonly CANVAS: string = '#0D0E12';
  static readonly SURFACE: string = '#0EFFFFFF';
  static readonly SURFACE_ELEVATED: string = '#16FFFFFF';
  static readonly STROKE: string = '#14FFFFFF';
  static readonly DIVIDER: string = '#14FFFFFF';
  static readonly TEXT_PRIMARY: string = '#F7F8FA';
  static readonly TEXT_SECONDARY: string = '#9A9FA8';
  static readonly SUCCESS: string = '#34C759';
  static readonly SUCCESS_SOFT: string = '#2634C759';
  static readonly DANGER: string = '#FF453A';
}

export class DSSpace {
  static readonly XS: number = 4;
  static readonly SM: number = 8;
  static readonly MD: number = 12;
  static readonly PAGE: number = 16;
  static readonly PLAYER_PAGE: number = 24;
  static readonly GRID: number = 14;
  static readonly SECTION: number = 24;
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
  @Prop loading: boolean = false;
  @Prop isDisabled: boolean = false;
  onTap: () => void = () => {};

  build() {
    Row({ space: 8 }) {
      if (this.loading) {
        LoadingProgress()
          .width(18)
          .height(18)
          .color('#FFFFFF')
      }
      Text(this.title)
        .fontSize(16)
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
  onTap: () => void = () => {};

  build() {
    Row() {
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
    Row({ space: 6 }) {
      Text('🔍')
        .fontSize(14)
        .opacity(0.6)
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
        Text('✕')
          .fontSize(14)
          .fontColor(DSColor.TEXT_SECONDARY)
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
      .type(this.isPassword ? InputType.Password : (this.isNumber ? InputType.Number : InputType.Normal))
      .placeholderColor(DSColor.TEXT_SECONDARY)
      .fontColor(DSColor.TEXT_PRIMARY)
      .fontSize(16)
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
