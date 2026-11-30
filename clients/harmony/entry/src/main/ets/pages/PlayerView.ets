import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import {
  DSChip,
  DSColor,
  DSPrimaryButton,
  DSRadius,
  DSSpace,
  DSTextField,
  HairlineDivider,
  OrangeSegmentedControl
} from '../core/DesignSystem';
import { PlayerManager } from '../core/PlayerManager';
import { CoverView } from '../components/CommonViews';
import { VinylCover } from '../components/VinylCover';
import { BookmarkItem, Chapter, chapterDisplayTitle, creditDedup, formatTime } from '../model/Models';

@Component
export struct PlayerView {
  @StorageLink('pl_book_id') bookId: string = '';
  @StorageLink('pl_book_title') bookTitle: string = '';
  @StorageLink('pl_book_author') bookAuthor: string = '';
  @StorageLink('pl_book_narrator') bookNarrator: string = '';
  @StorageLink('pl_book_cover') bookCover: string = '';
  @StorageLink('pl_book_fav') isFav: boolean = false;
  @StorageLink('pl_chapter_title') chapterTitle: string = '';
  @StorageLink('pl_index') currentIndex: number = 0;
  @StorageLink('pl_playing') isPlaying: boolean = false;
  @StorageLink('pl_buffering') isBuffering: boolean = false;
  @StorageLink('pl_time') currentTime: number = 0;
  @StorageLink('pl_buffered') bufferedTime: number = 0;
  @StorageLink('pl_duration') duration: number = 0;
  @StorageLink('pl_rate') rate: number = 1.0;
  @StorageLink('pl_sleep_label') sleepLabel: string = '定时';
  @StorageLink('pl_sleep_active') sleepActive: boolean = false;
  @StorageLink('pl_error') errorText: string = '';
  @StorageLink('pl_show_full') showFull: boolean = false;
  @StorageLink('pl_bookmark_count') bookmarkCount: number = 0;
  @StorageLink('pl_chapter_bookmarks') chapterBookmarks: number[] = [];
  @StorageLink('set_player_visual') visual: string = 'vinyl';
  @StorageLink('set_skip_back') skipBack: number = 15;
  @StorageLink('set_skip_forward') skipForward: number = 30;

  @State private activeSheet: string = ''; // '', 'rate', 'sleep', 'bookmarks', 'chapters'
  @State private sleepMode: number = 0;
  @State private customSleep: string = '20';
  @State private newBookmarkNote: string = '';
  @State private chapterGroup: number = 0;

  private readonly rates: number[] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
  private readonly groupSize: number = 50;

  private safeDuration(): number {
    return Math.max(this.duration, 1);
  }

  private rateText(r: number): string {
    return `${r}x`;
  }

  private subtitle(): string {
    const c = creditDedup(this.bookAuthor, this.bookNarrator);
    return c.length > 0 ? c : this.bookTitle;
  }

  private async addBookmark(): Promise<void> {
    const pm = PlayerManager.getInstance();
    if (!pm.book || pm.index < 0 || pm.index >= pm.chapters.length) {
      return;
    }
    const body: Record<string, Object> = {
      'book_id': pm.book.id,
      'chapter_id': pm.chapters[pm.index].id,
      'position': this.currentTime,
      'note': this.newBookmarkNote.trim()
    };
    try {
      await APIClient.getInstance().raw(http.RequestMethod.POST, '/api/bookmarks', undefined, body);
      this.newBookmarkNote = '';
      await pm.refreshBookmarks();
    } catch (_) {
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 全幅深邃封面氛围背景
      Stack() {
        Column().width('100%').height('100%').backgroundColor(DSColor.CANVAS)
        if (this.bookCover.length > 0) {
          Image(this.bookCover)
            .width('100%')
            .height('100%')
            .objectFit(ImageFit.Cover)
            .blur(85)
            .opacity(0.28)
        }
        Column()
          .width('100%')
          .height('100%')
          .linearGradient({
            angle: 180,
            colors: [['#330D0E12', 0.0], ['#C80D0E12', 0.48], ['#FF0D0E12', 0.78]]
          })
      }
      .width('100%')
      .height('100%')

      // 主播放界面
      Column({ space: 14 }) {
        // 顶部栏：下拉关闭 + 书名居中 + 大封面/黑胶切换
        Stack({ alignContent: Alignment.Center }) {
          Text(this.bookTitle)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#B3FFFFFF')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .padding({ left: 100, right: 100 })

          Row() {
            Text('⌄')
              .fontSize(26)
              .fontColor('#CCFFFFFF')
              .width(44)
              .height(44)
              .textAlign(TextAlign.Center)
              .onClick(() => { this.showFull = false; })

            Blank()

            Row({ space: 2 }) {
              Text('大封面')
                .fontSize(11)
                .fontWeight(this.visual !== 'vinyl' ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.visual !== 'vinyl' ? '#FFFFFF' : '#99FFFFFF')
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.visual !== 'vinyl' ? '#2EFFFFFF' : Color.Transparent)
                .borderRadius(DSRadius.PILL)
                .onClick(() => { this.visual = 'classic'; })

              Text('黑胶')
                .fontSize(11)
                .fontWeight(this.visual === 'vinyl' ? FontWeight.Bold : FontWeight.Normal)
                .fontColor(this.visual === 'vinyl' ? '#FFFFFF' : '#99FFFFFF')
                .padding({ left: 9, right: 9, top: 4, bottom: 4 })
                .backgroundColor(this.visual === 'vinyl' ? '#2EFFFFFF' : Color.Transparent)
                .borderRadius(DSRadius.PILL)
                .onClick(() => { this.visual = 'vinyl'; })
            }
            .padding(3)
            .backgroundColor('#1AFFFFFF')
            .borderRadius(DSRadius.PILL)
          }
          .width('100%')
        }
        .width('100%')
        .padding({ left: 14, right: 20, top: 40 })

        Blank()

        // 居中超大封面 / 网易云风黑胶唱盘
        if (this.visual === 'vinyl') {
          VinylCover({ url: this.bookCover, playing: this.isPlaying, discSize: 256 })
        } else {
          CoverView({ url: this.bookCover, corner: DSRadius.COVER_XL, coverSize: 296 })
            .scale({ x: this.isPlaying ? 1.0 : 0.90, y: this.isPlaying ? 1.0 : 0.90 })
            .animation({ duration: 360, curve: Curve.EaseOut })
            .shadow({ radius: 32, color: '#88000000', offsetY: 16 })
        }

        Blank()

        // Apple Music 风格左对齐标题 + 右侧毛玻璃收藏/书签快捷按钮
        Row({ space: 12 }) {
          Column({ space: 4 }) {
            Text(this.chapterTitle)
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .maxLines(2)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.subtitle())
              .fontSize(14)
              .fontColor('#A0FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Row({ space: 10 }) {
            Text(this.isFav ? '♥' : '♡')
              .fontSize(18)
              .fontColor(this.isFav ? DSColor.ACCENT : '#FFFFFF')
              .width(38)
              .height(38)
              .textAlign(TextAlign.Center)
              .backgroundColor('#1CFFFFFF')
              .borderRadius(19)
              .border({ width: 0.75, color: '#24FFFFFF' })
              .onClick(() => PlayerManager.getInstance().toggleCurrentBookFavorite())

            Text('🔖')
              .fontSize(16)
              .width(38)
              .height(38)
              .textAlign(TextAlign.Center)
              .backgroundColor('#1CFFFFFF')
              .borderRadius(19)
              .border({ width: 0.75, color: '#24FFFFFF' })
              .onClick(() => { this.activeSheet = 'bookmarks'; })
          }
        }
        .width('100%')
        .padding({ left: DSSpace.PLAYER_PAGE, right: DSSpace.PLAYER_PAGE })

        if (this.errorText.length > 0) {
          Text(this.errorText)
            .fontSize(12)
            .fontColor(DSColor.DANGER)
            .padding({ left: DSSpace.PLAYER_PAGE, right: DSSpace.PLAYER_PAGE })
        }

        // 进度条 + 时间与状态微标签
        Column({ space: 6 }) {
          Slider({
            value: this.currentTime,
            min: 0,
            max: this.safeDuration(),
            style: SliderStyle.OutSet
          })
            .blockColor('#FFFFFF')
            .trackColor('#30FFFFFF')
            .selectedColor('#EBFFFFFF')
            .trackThickness(6)
            .onChange((val: number, mode: SliderChangeMode) => {
              if (mode === SliderChangeMode.End) {
                PlayerManager.getInstance().seek(val);
              }
            })

          Row() {
            Text(formatTime(this.currentTime))
              .fontSize(12)
              .fontColor('#9EFFFFFF')
            Blank()
            Text(this.sleepActive ? `${this.rateText(this.rate)} · ${this.sleepLabel}` : this.rateText(this.rate))
              .fontSize(11)
              .fontColor('#B8FFFFFF')
              .padding({ left: 10, right: 10, top: 3, bottom: 3 })
              .backgroundColor('#1AFFFFFF')
              .borderRadius(DSRadius.PILL)
            Blank()
            Text('-' + formatTime(Math.max(0, this.duration - this.currentTime)))
              .fontSize(12)
              .fontColor('#9EFFFFFF')
          }
          .width('100%')
        }
        .padding({ left: DSSpace.PLAYER_PAGE, right: DSSpace.PLAYER_PAGE })

        // 主播放控制区
        Row({ space: 22 }) {
          Text('⏮')
            .fontSize(22)
            .fontColor('#FFFFFF')
            .width(44)
            .height(44)
            .textAlign(TextAlign.Center)
            .onClick(() => PlayerManager.getInstance().previous())

          Text(`↺${this.skipBack}`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .width(48)
            .height(44)
            .textAlign(TextAlign.Center)
            .onClick(() => PlayerManager.getInstance().skip(-this.skipBack))

          Stack({ alignContent: Alignment.Center }) {
            Circle()
              .width(72)
              .height(72)
              .fill('#FFFFFF')
              .shadow({ radius: 16, color: '#55000000', offsetY: 6 })
            if (this.isBuffering) {
              LoadingProgress().width(28).height(28).color(DSColor.CANVAS)
            } else {
              Text(this.isPlaying ? '⏸' : '▶')
                .fontSize(26)
                .fontColor(DSColor.CANVAS)
                .margin({ left: this.isPlaying ? 0 : 3 })
            }
          }
          .onClick(() => PlayerManager.getInstance().togglePlay())

          Text(`${this.skipForward}↻`)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#FFFFFF')
            .width(48)
            .height(44)
            .textAlign(TextAlign.Center)
            .onClick(() => PlayerManager.getInstance().skip(this.skipForward))

          Text('⏭')
            .fontSize(22)
            .fontColor('#FFFFFF')
            .width(44)
            .height(44)
            .textAlign(TextAlign.Center)
            .onClick(() => PlayerManager.getInstance().next())
        }
        .justifyContent(FlexAlign.Center)
        .width('100%')
        .padding({ top: 4, bottom: 4 })

        // 底部毛玻璃工具坞
        Row() {
          this.dockBtn('⚡', this.rateText(this.rate), Math.abs(this.rate - 1.0) > 0.01, () => { this.activeSheet = 'rate'; })
          this.dockBtn('🌙', this.sleepLabel, this.sleepActive, () => { this.activeSheet = 'sleep'; })
          this.dockBtn('🔖', this.bookmarkCount > 0 ? `书签 ${this.bookmarkCount}` : '书签', false, () => { this.activeSheet = 'bookmarks'; })
          this.dockBtn('☰', '章节', false, () => { this.activeSheet = 'chapters'; })
        }
        .width('100%')
        .padding({ top: 10, bottom: 10 })
        .backgroundColor('#14FFFFFF')
        .borderRadius(DSRadius.FLOATING)
        .border({ width: 0.75, color: '#1FFFFFFF' })
        .margin({ left: DSSpace.PLAYER_PAGE, right: DSSpace.PLAYER_PAGE, bottom: 32 })
      }
      .width('100%')
      .height('100%')

      // 底部弹出子面板（纯色 SheetBackdrop）
      if (this.activeSheet.length > 0) {
        Column() {
          Column()
            .width('100%')
            .layoutWeight(1)
            .backgroundColor('#80000000')
            .onClick(() => { this.activeSheet = ''; })

          Column({ space: 14 }) {
            Row() {
              Text(this.sheetTitle())
                .fontSize(16)
                .fontWeight(FontWeight.Bold)
                .fontColor(DSColor.TEXT_PRIMARY)
              Blank()
              Text('完成')
                .fontSize(15)
                .fontWeight(FontWeight.Bold)
                .fontColor(DSColor.ACCENT)
                .onClick(() => { this.activeSheet = ''; })
            }
            .width('100%')

            if (this.activeSheet === 'rate') {
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
                ForEach(this.rates, (r: number) => {
                  Text(this.rateText(r))
                    .fontSize(15)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(Math.abs(this.rate - r) < 0.01 ? '#FFFFFF' : DSColor.TEXT_PRIMARY)
                    .width('31%')
                    .height(48)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(Math.abs(this.rate - r) < 0.01 ? DSColor.ACCENT : DSColor.SURFACE)
                    .borderRadius(DSRadius.BUTTON)
                    .margin({ bottom: 10 })
                    .onClick(() => {
                      PlayerManager.getInstance().setRate(r);
                      this.activeSheet = '';
                    })
                }, (r: number) => `r_${r}`)
              }
            } else if (this.activeSheet === 'sleep') {
              OrangeSegmentedControl({ titles: ['按时间', '按集数'], selection: $sleepMode })
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
                ForEach(this.sleepMode === 0 ? [15, 30, 45, 60] : [1, 2, 3, 4], (n: number) => {
                  Text(this.sleepMode === 0 ? `${n} 分钟后` : (n === 1 ? '播完当前一集' : `播完 ${n} 集`))
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(DSColor.TEXT_PRIMARY)
                    .width('48%')
                    .height(48)
                    .textAlign(TextAlign.Center)
                    .backgroundColor(DSColor.SURFACE)
                    .borderRadius(DSRadius.BUTTON)
                    .margin({ bottom: 10 })
                    .onClick(() => {
                      if (this.sleepMode === 0) {
                        PlayerManager.getInstance().setSleepMinutes(n);
                      } else {
                        PlayerManager.getInstance().setSleepEpisodes(n);
                      }
                      this.activeSheet = '';
                    })
                }, (n: number) => `s_${this.sleepMode}_${n}`)
              }
              Row({ space: 10 }) {
                Column() {
                  DSTextField({ placeholder: this.sleepMode === 0 ? '自定义分钟' : '自定义集数', text: $customSleep, isNumber: true })
                }.layoutWeight(1)
                Column() {
                  DSPrimaryButton({
                    title: '开始',
                    onTap: () => {
                      const val = parseInt(this.customSleep);
                      if (!isNaN(val) && val > 0) {
                        if (this.sleepMode === 0) {
                          PlayerManager.getInstance().setSleepMinutes(val);
                        } else {
                          PlayerManager.getInstance().setSleepEpisodes(val);
                        }
                        this.activeSheet = '';
                      }
                    }
                  })
                }.width(92)
              }
              if (this.sleepActive) {
                Text('取消定时关闭')
                  .fontSize(14)
                  .fontColor(DSColor.DANGER)
                  .padding(8)
                  .onClick(() => {
                    PlayerManager.getInstance().cancelSleep();
                    this.activeSheet = '';
                  })
              }
            } else if (this.activeSheet === 'bookmarks') {
              DSTextField({ placeholder: '书签备注（可选）', text: $newBookmarkNote })
              DSPrimaryButton({ title: `在 ${formatTime(this.currentTime)} 添加书签`, onTap: () => { this.addBookmark(); } })
              List() {
                ForEach(PlayerManager.getInstance().bookmarks, (b: BookmarkItem, idx: number) => {
                  ListItem() {
                    Column() {
                      Row() {
                        Column({ space: 2 }) {
                          Text(b.chapter_title ?? '章节').fontSize(14).fontColor(DSColor.TEXT_PRIMARY).maxLines(1)
                          Text(`${formatTime(b.position)}${b.note ? ' · ' + b.note : ''}`).fontSize(12).fontColor(DSColor.ACCENT)
                        }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                        Text('▶').fontColor(DSColor.ACCENT)
                      }
                      .padding({ top: 10, bottom: 10 })
                      .onClick(() => {
                        const pm = PlayerManager.getInstance();
                        const ci = pm.chapters.findIndex((c: Chapter) => c.id === b.chapter_id);
                        if (ci >= 0) {
                          pm.load(ci, b.position);
                          this.activeSheet = '';
                        }
                      })
                      if (idx < PlayerManager.getInstance().bookmarks.length - 1) {
                        HairlineDivider({ leading: 0 })
                      }
                    }
                  }
                }, (b: BookmarkItem) => b.id)
              }.height(220)
            } else if (this.activeSheet === 'chapters') {
              List() {
                ForEach(PlayerManager.getInstance().chapters, (ch: Chapter, idx: number) => {
                  ListItem() {
                    Column() {
                      Row() {
                        Text(chapterDisplayTitle(ch, idx + 1))
                          .fontSize(14)
                          .fontWeight(idx === this.currentIndex ? FontWeight.Bold : FontWeight.Normal)
                          .fontColor(idx === this.currentIndex ? DSColor.ACCENT : DSColor.TEXT_PRIMARY)
                          .maxLines(1)
                          .layoutWeight(1)
                        if (idx === this.currentIndex) {
                          Text('ılıl').fontSize(12).fontColor(DSColor.ACCENT)
                        }
                      }
                      .padding({ top: 12, bottom: 12 })
                      .onClick(() => {
                        PlayerManager.getInstance().load(idx, 0);
                        this.activeSheet = '';
                      })
                      HairlineDivider({ leading: 0 })
                    }
                  }
                }, (ch: Chapter) => ch.id)
              }.height(320)
            }
          }
          .width('100%')
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 18, bottom: 32 })
          .backgroundColor(DSColor.CANVAS)
          .borderRadius({ topLeft: 22, topRight: 22 })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }

  private sheetTitle(): string {
    if (this.activeSheet === 'rate') {
      return '播放倍速';
    }
    if (this.activeSheet === 'sleep') {
      return '定时关闭';
    }
    if (this.activeSheet === 'bookmarks') {
      return '书签管理';
    }
    return '章节列表';
  }

  @Builder
  dockBtn(icon: string, label: string, active: boolean, action: () => void) {
    Column({ space: 4 }) {
      Text(icon).fontSize(16).fontColor(active ? DSColor.ACCENT : '#CCFFFFFF')
      Text(label).fontSize(11).fontColor(active ? DSColor.ACCENT : '#B3FFFFFF')
    }
    .layoutWeight(1)
    .onClick(() => action())
  }
}
