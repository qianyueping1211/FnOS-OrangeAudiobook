import { APIClient } from '../core/APIClient';
import { AuthStore } from '../core/AuthStore';
import { DSColor, DSRadius, DSSpace, HairlineDivider } from '../core/DesignSystem';
import { PlayerManager } from '../core/PlayerManager';
import { SettingsStore } from '../core/SettingsStore';
import { BookRow, CoverView } from '../components/CommonViews';
import { Book, HistorySummary, RecentItem, formatTime, historySummaryText } from '../model/Models';

@Component
export struct MineView {
  onOpenSubPage: (page: string) => void = () => {};

  @StorageLink('auth_username') username: string = '';
  @StorageLink('auth_server') server: string = '';
  @StorageLink('set_online_books') onlineBooks: boolean = true;
  @StorageLink('set_auto_preload') autoPreload: boolean = false;
  @StorageLink('set_progress') showProgress: boolean = true;
  @StorageLink('set_cover_shape') coverShape: string = 'square';

  @State private summary: HistorySummary | undefined = undefined;
  @State private favCount: number = 0;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const api = APIClient.getInstance();
    const s = await api.fetch<HistorySummary>('/api/history/summary');
    if (s) {
      this.summary = s;
    }
    const f = await api.fetch<Book[]>('/api/favorites');
    if (f) {
      this.favCount = f.length;
    }
  }

  build() {
    Scroll() {
      Column({ space: 18 }) {
        Text('设置')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
          .width('100%')
          .padding({ top: 8 })

        // 账号卡片
        Row({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            Circle().width(56).height(56).fill(DSColor.ACCENT_SOFT).stroke(DSColor.ACCENT).strokeWidth(1)
            Text(this.username.length > 0 ? this.username.substring(0, 1).toUpperCase() : '橙')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.ACCENT)
          }
          Column({ space: 4 }) {
            Text(this.username.length > 0 ? this.username : '听书用户')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
            Text(this.server)
              .fontSize(12)
              .fontColor(DSColor.TEXT_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .padding(16)
        .backgroundColor(DSColor.SURFACE)
        .borderRadius(DSRadius.CARD)
        .border({ width: 0.75, color: DSColor.STROKE })

        // 我的内容
        Column() {
          this.menuRow('🕒', '我的历史', historySummaryText(this.summary), () => this.onOpenSubPage('history'))
          HairlineDivider({ leading: 56 })
          this.menuRow('♥', '我的收藏', `收藏夹里有 ${this.favCount} 部作品`, () => this.onOpenSubPage('favorites'))
        }
        .backgroundColor(DSColor.SURFACE)
        .borderRadius(DSRadius.CARD)
        .border({ width: 0.75, color: DSColor.STROKE })

        // 个性化偏好（与网页端 / iOS 共用 /api/settings）
        Column() {
          this.toggleRow('启用在线书籍', this.onlineBooks, (v: boolean) => SettingsStore.getInstance().setOnlineBooks(v))
          HairlineDivider({ leading: 16 })
          this.toggleRow('封面显示进度', this.showProgress, (v: boolean) => SettingsStore.getInstance().setProgress(v))
          HairlineDivider({ leading: 16 })
          this.toggleRow('预加载下一集', this.autoPreload, (v: boolean) => SettingsStore.getInstance().setAutoPreload(v))
          HairlineDivider({ leading: 16 })
          this.toggleRow('竖版 3:4 书封', this.coverShape === 'rect', (v: boolean) => SettingsStore.getInstance().setCoverShape(v ? 'rect' : 'square'))
        }
        .backgroundColor(DSColor.SURFACE)
        .borderRadius(DSRadius.CARD)
        .border({ width: 0.75, color: DSColor.STROKE })

        // 关于与退出
        Column() {
          Row() {
            Text('App 版本').fontSize(15).fontColor(DSColor.TEXT_PRIMARY)
            Blank()
            Text('1.0.0 (HarmonyOS 5.0+)').fontSize(13).fontColor(DSColor.TEXT_SECONDARY)
          }
          .padding({ left: 16, right: 16, top: 14, bottom: 14 })
        }
        .backgroundColor(DSColor.SURFACE)
        .borderRadius(DSRadius.CARD)
        .border({ width: 0.75, color: DSColor.STROKE })

        Text('退出登录')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.DANGER)
          .width('100%')
          .height(48)
          .textAlign(TextAlign.Center)
          .backgroundColor(DSColor.SURFACE)
          .borderRadius(DSRadius.CARD)
          .border({ width: 0.75, color: DSColor.STROKE })
          .onClick(() => {
            PlayerManager.getInstance().stop();
            AuthStore.getInstance().logout();
          })
      }
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, bottom: 110 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
    .scrollBar(BarState.Off)
  }

  @Builder
  menuRow(icon: string, title: string, sub: string, action: () => void) {
    Row({ space: 12 }) {
      Text(icon)
        .fontSize(16)
        .fontColor(DSColor.ACCENT)
        .width(32)
        .height(32)
        .textAlign(TextAlign.Center)
        .backgroundColor(DSColor.ACCENT_SOFT)
        .borderRadius(DSRadius.COVER_SM)
      Column({ space: 2 }) {
        Text(title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(DSColor.TEXT_PRIMARY)
        Text(sub).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1)
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .onClick(() => action())
  }

  @Builder
  toggleRow(title: string, isOn: boolean, onChange: (v: boolean) => void) {
    Row() {
      Text(title).fontSize(15).fontColor(DSColor.TEXT_PRIMARY)
      Blank()
      Toggle({ type: ToggleType.Switch, isOn: isOn })
        .selectedColor(DSColor.ACCENT)
        .onChange((val: boolean) => onChange(val))
    }
    .padding({ left: 16, right: 14, top: 10, bottom: 10 })
  }
}

@Component
export struct FavoritesListView {
  onBack: () => void = () => {};
  onOpenBook: (bookId: string) => void = () => {};

  @State private books: Book[] = [];

  aboutToAppear(): void {
    APIClient.getInstance().fetch<Book[]>('/api/favorites').then((res) => {
      if (res) {
        this.books = res.filter((b: Book) => !SettingsStore.getInstance().isHiddenBook(b));
      }
    });
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回').fontSize(16).fontColor(DSColor.ACCENT).padding(12).onClick(() => this.onBack())
        Text('我的收藏').fontSize(17).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
        Text('   ').width(56)
      }.width('100%')

      List() {
        ForEach(this.books, (b: Book, idx: number) => {
          ListItem() {
            Column() {
              Row() {
                BookRow({ book: b }).layoutWeight(1)
                Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
              }
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
              .onClick(() => this.onOpenBook(b.id))
              if (idx < this.books.length - 1) {
                HairlineDivider({ leading: 84 })
              }
            }
          }
        }, (b: Book) => b.id)
      }
      .padding({ bottom: 110 })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}

@Component
export struct HistoryListView {
  onBack: () => void = () => {};
  onOpenBook: (bookId: string) => void = () => {};

  @State private items: RecentItem[] = [];

  aboutToAppear(): void {
    APIClient.getInstance().fetch<RecentItem[]>('/api/progress/recent').then((res) => {
      if (res) {
        const seen = new Set<string>();
        const out: RecentItem[] = [];
        for (let i = 0; i < res.length; i++) {
          if (!SettingsStore.getInstance().isHiddenRecent(res[i]) && !seen.has(res[i].book_id)) {
            seen.add(res[i].book_id);
            out.push(res[i]);
          }
        }
        this.items = out;
      }
    });
  }

  build() {
    Column() {
      Row() {
        Text('‹ 返回').fontSize(16).fontColor(DSColor.ACCENT).padding(12).onClick(() => this.onBack())
        Text('收听历史').fontSize(17).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
        Text('   ').width(56)
      }.width('100%')

      List() {
        ForEach(this.items, (it: RecentItem, idx: number) => {
          ListItem() {
            Column() {
              Row({ space: 12 }) {
                CoverView({
                  url: APIClient.getInstance().coverURL(it.cover_url, it.library_id, it.book_id, 200),
                  corner: DSRadius.COVER_SM,
                  coverSize: 56
                })
                Column({ space: 4 }) {
                  Text(it.book_title ?? '未命名').fontSize(15).fontWeight(FontWeight.Medium).fontColor(DSColor.TEXT_PRIMARY).maxLines(2)
                  Text(`${it.chapter_title ?? ''} · ${formatTime(it.position ?? 0)}`).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1)
                }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
              }
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
              .onClick(() => this.onOpenBook(it.book_id))
              if (idx < this.items.length - 1) {
                HairlineDivider({ leading: 84 })
              }
            }
          }
        }, (it: RecentItem) => it.book_id)
      }
      .padding({ bottom: 110 })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
