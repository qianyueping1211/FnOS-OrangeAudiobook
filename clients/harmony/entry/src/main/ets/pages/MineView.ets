import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import { AuthStore } from '../core/AuthStore';
import { DSChip, DSColor, DSIcon, DSRadius, DSSpace, HairlineDivider } from '../core/DesignSystem';
import { PlayerManager } from '../core/PlayerManager';
import { SettingsStore } from '../core/SettingsStore';
import { BookRow, CoverView } from '../components/CommonViews';
import {
  ActivityBook,
  Book,
  BookmarkItem,
  HistorySummary,
  PageResponse,
  RecentItem,
  formatTime,
  historySummaryText
} from '../model/Models';

interface DeleteAllHistoryBody {
  all: boolean;
}

interface DeleteBookHistoryBody {
  book_ids: string[];
}

@Component
export struct MineView {
  onOpenSubPage: (page: string) => void = () => {};

  @StorageLink('auth_username') username: string = '';
  @StorageLink('auth_server') server: string = '';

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

  private displayServerHost(): string {
    const raw = this.server.trim();
    const m = raw.match(/^(https?:\/\/[^\/]+)/i);
    if (m && m[1]) {
      return m[1];
    }
    return raw;
  }

  build() {
    Scroll() {
      Column({ space: 18 }) {
        Text('设置')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
          .width('100%')
          .padding({ top: DSSpace.STATUS_BAR + 6 })

        // 账号卡片
        Row({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
            Circle().width(58).height(58).fill(DSColor.ACCENT_SOFT).stroke('#73FF7A1A').strokeWidth(1)
            Text(this.username.length > 0 ? this.username.substring(0, 1).toUpperCase() : '橙')
              .fontSize(22)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.ACCENT)
          }
          Column({ space: 4 }) {
            Text(this.username.length > 0 ? this.username : '听书用户')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
            Text(this.displayServerHost())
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

        // 我的内容（1:1 对齐 iOS 紫/橙/红三色矢量图标底块）
        Column({ space: 8 }) {
          Text('我的内容')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_SECONDARY)
            .width('100%')
            .padding({ left: 6 })
          Column() {
            this.menuRow($r('app.media.ic_history'), DSColor.PURPLE, DSColor.PURPLE_SOFT, '我的历史', historySummaryText(this.summary), () => this.onOpenSubPage('history'))
            HairlineDivider({ leading: 60 })
            this.menuRow($r('app.media.ic_bookmark_fill'), DSColor.ACCENT, DSColor.ACCENT_SOFT, '我的书签', '按书籍查看保存的位置和备注', () => this.onOpenSubPage('bookmarks'))
            HairlineDivider({ leading: 60 })
            this.menuRow($r('app.media.ic_heart_fill'), DSColor.RED, DSColor.RED_SOFT, '我的收藏', `收藏夹里有 ${this.favCount} 部作品`, () => this.onOpenSubPage('favorites'))
          }
          .backgroundColor(DSColor.SURFACE)
          .borderRadius(DSRadius.CARD)
          .border({ width: 0.75, color: DSColor.STROKE })
        }

        // 偏好设置（1:1 对齐 iOS 蓝色矢量图标底块）
        Column({ space: 8 }) {
          Text('偏好设置')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_SECONDARY)
            .width('100%')
            .padding({ left: 6 })
          Column() {
            this.menuRow($r('app.media.ic_sliders'), DSColor.BLUE, DSColor.BLUE_SOFT, '个性化设置', '书架视图、默认倍速、快进快退、黑胶样式', () => this.onOpenSubPage('personalization'))
          }
          .backgroundColor(DSColor.SURFACE)
          .borderRadius(DSRadius.CARD)
          .border({ width: 0.75, color: DSColor.STROKE })
        }

        // 关于
        Column({ space: 8 }) {
          Text('关于')
            .fontSize(12)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_SECONDARY)
            .width('100%')
            .padding({ left: 6 })
          Column() {
            Row({ space: 12 }) {
              Text('服务器').fontSize(15).fontColor(DSColor.TEXT_PRIMARY)
              Blank()
              Text(this.displayServerHost()).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1).layoutWeight(1).textAlign(TextAlign.End)
            }
            .padding({ left: 16, right: 16, top: 13, bottom: 13 })
            HairlineDivider({ leading: 16 })
            Row() {
              Text('App 版本').fontSize(15).fontColor(DSColor.TEXT_PRIMARY)
              Blank()
              Text('1.2.3 (HarmonyOS 5.0+)').fontSize(13).fontColor(DSColor.TEXT_SECONDARY)
            }
            .padding({ left: 16, right: 16, top: 13, bottom: 13 })
          }
          .backgroundColor(DSColor.SURFACE)
          .borderRadius(DSRadius.CARD)
          .border({ width: 0.75, color: DSColor.STROKE })
        }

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
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, bottom: 150 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
    .scrollBar(BarState.Off)
  }

  @Builder
  menuRow(icon: Resource, tint: string, bg: string, title: string, sub: string, action: () => void) {
    Row({ space: 12 }) {
      Row() {
        DSIcon({ icon: icon, iconSize: 17, tint: tint })
      }
      .width(34)
      .height(34)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(bg)
      .borderRadius(10)
      Column({ space: 2 }) {
        Text(title).fontSize(15).fontWeight(FontWeight.Medium).fontColor(DSColor.TEXT_PRIMARY)
        Text(sub).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 14, tint: '#66FFFFFF' })
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .onClick(() => action())
  }
}

/// 个性化设置页（1:1 对齐 iOS PersonalizationView）
@Component
export struct PersonalizationPage {
  onBack: () => void = () => {};

  @StorageLink('set_progress') showProgress: boolean = true;
  @StorageLink('set_cover_shape') coverShape: string = 'square';
  @StorageLink('set_view_mode') viewMode: string = 'grid';
  @StorageLink('set_speed') defaultSpeed: number = 1.0;
  @StorageLink('set_auto_preload') autoPreload: boolean = false;
  @StorageLink('set_player_visual') playerVisual: string = 'vinyl';
  @StorageLink('set_skip_back') skipBack: number = 15;
  @StorageLink('set_skip_forward') skipForward: number = 30;
  @StorageLink('set_online_books') onlineBooks: boolean = true;

  private readonly speeds: number[] = [0.75, 1.0, 1.25, 1.5, 1.75, 2.0];
  private readonly backOptions: number[] = [10, 15, 30];
  private readonly fwdOptions: number[] = [15, 30, 45, 60];

  build() {
    Column() {
      Row() {
        Row({ space: 4 }) {
          DSIcon({ icon: $r('app.media.ic_chevron_left'), iconSize: 18, tint: DSColor.ACCENT })
          Text('设置').fontSize(16).fontColor(DSColor.ACCENT)
        }.padding({ left: 8, right: 12, top: 8, bottom: 8 }).onClick(() => this.onBack())
        Text('个性化设置').fontSize(17).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
        Text('   ').width(56)
      }.width('100%').padding({ top: DSSpace.STATUS_BAR })

      Scroll() {
        Column({ space: 18 }) {
          // 书架设置（与网页端/iOS同步）
          Column({ space: 8 }) {
            Text('书架（同步到账号）').fontSize(12).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_SECONDARY).width('100%').padding({ left: 6 })
            Column() {
              this.toggleRow('封面显示阅读进度', this.showProgress, (v: boolean) => SettingsStore.getInstance().setProgress(v))
              HairlineDivider({ leading: 16 })
              this.chipRow('封面形状', ['方形', '竖版 3:4'], this.coverShape === 'rect' ? 1 : 0, (i: number) => {
                SettingsStore.getInstance().setCoverShape(i === 1 ? 'rect' : 'square');
              })
              HairlineDivider({ leading: 16 })
              this.chipRow('默认视图', ['网格', '列表'], this.viewMode === 'list' ? 1 : 0, (i: number) => {
                SettingsStore.getInstance().setViewMode(i === 1 ? 'list' : 'grid');
              })
            }
            .backgroundColor(DSColor.SURFACE)
            .borderRadius(DSRadius.CARD)
            .border({ width: 0.75, color: DSColor.STROKE })
          }

          // 播放偏好
          Column({ space: 8 }) {
            Text('播放偏好').fontSize(12).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_SECONDARY).width('100%').padding({ left: 6 })
            Column() {
              Column({ space: 10 }) {
                Row() {
                  Text('默认倍速').fontSize(15).fontColor(DSColor.TEXT_PRIMARY)
                  Blank()
                  Text(`${this.defaultSpeed}x`).fontSize(13).fontWeight(FontWeight.Bold).fontColor(DSColor.ACCENT)
                }.width('100%')
                Scroll() {
                  Row({ space: 8 }) {
                    ForEach(this.speeds, (r: number) => {
                      DSChip({
                        title: `${r}x`,
                        active: Math.abs(this.defaultSpeed - r) < 0.01,
                        onTap: () => {
                          SettingsStore.getInstance().setSpeed(r);
                          PlayerManager.getInstance().setRate(r);
                        }
                      })
                    }, (r: number) => `sp_${r}`)
                  }
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
              }
              .padding({ left: 16, right: 16, top: 12, bottom: 12 })

              HairlineDivider({ leading: 16 })
              this.toggleRow('预加载下一集', this.autoPreload, (v: boolean) => SettingsStore.getInstance().setAutoPreload(v))
              HairlineDivider({ leading: 16 })
              this.chipRow('播放页样式', ['大封面', '黑胶唱片'], this.playerVisual === 'vinyl' ? 1 : 0, (i: number) => {
                this.playerVisual = i === 1 ? 'vinyl' : 'classic';
              })
              HairlineDivider({ leading: 16 })
              this.chipRow('快退秒数', ['10s', '15s', '30s'], Math.max(0, this.backOptions.indexOf(this.skipBack)), (i: number) => {
                this.skipBack = this.backOptions[i];
              })
              HairlineDivider({ leading: 16 })
              this.chipRow('快进秒数', ['15s', '30s', '45s', '60s'], Math.max(0, this.fwdOptions.indexOf(this.skipForward)), (i: number) => {
                this.skipForward = this.fwdOptions[i];
              })
            }
            .backgroundColor(DSColor.SURFACE)
            .borderRadius(DSRadius.CARD)
            .border({ width: 0.75, color: DSColor.STROKE })
          }

          // 在线书籍
          Column({ space: 8 }) {
            Text('在线书籍').fontSize(12).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_SECONDARY).width('100%').padding({ left: 6 })
            Column() {
              this.toggleRow('启用在线书籍', this.onlineBooks, (v: boolean) => SettingsStore.getInstance().setOnlineBooks(v))
            }
            .backgroundColor(DSColor.SURFACE)
            .borderRadius(DSRadius.CARD)
            .border({ width: 0.75, color: DSColor.STROKE })
          }
        }
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 110 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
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

  @Builder
  chipRow(title: string, options: string[], selectedIdx: number, onSelect: (i: number) => void) {
    Row({ space: 8 }) {
      Text(title).fontSize(15).fontColor(DSColor.TEXT_PRIMARY)
      Blank()
      Row({ space: 6 }) {
        ForEach(options, (opt: string, idx: number) => {
          DSChip({
            title: opt,
            active: selectedIdx === idx,
            onTap: () => onSelect(idx)
          })
        }, (opt: string, idx: number) => `${title}_${idx}_${opt}`)
      }
    }
    .padding({ left: 16, right: 14, top: 10, bottom: 10 })
  }
}

/// 我的书签（按书籍分组 + 点击进入查看并跳转播放）
@Component
export struct BookmarkBooksPage {
  onBack: () => void = () => {};

  @State private books: ActivityBook[] = [];
  @State private selectedBookId: string = '';
  @State private selectedTitle: string = '';
  @State private bookmarks: BookmarkItem[] = [];

  aboutToAppear(): void {
    this.loadBooks();
  }

  private async loadBooks(): Promise<void> {
    const p = await APIClient.getInstance().fetch<PageResponse<ActivityBook>>('/api/bookmarks/books', { 'page_size': '100' });
    if (p) {
      this.books = p.items;
    }
  }

  private async openBookBookmarks(bookId: string, title: string): Promise<void> {
    this.selectedBookId = bookId;
    this.selectedTitle = title;
    const p = await APIClient.getInstance().fetch<PageResponse<BookmarkItem>>(`/api/bookmarks/books/${bookId}`, { 'page_size': '100' });
    this.bookmarks = p ? p.items : [];
  }

  private async deleteBookmark(b: BookmarkItem): Promise<void> {
    this.bookmarks = this.bookmarks.filter((x: BookmarkItem) => x.id !== b.id);
    APIClient.getInstance().raw(http.RequestMethod.DELETE, `/api/bookmarks/${b.id}`).catch(() => {});
  }

  build() {
    Column() {
      Row() {
        Row({ space: 4 }) {
          DSIcon({ icon: $r('app.media.ic_chevron_left'), iconSize: 18, tint: DSColor.ACCENT })
          Text(this.selectedBookId.length > 0 ? '书签' : '返回')
            .fontSize(16)
            .fontColor(DSColor.ACCENT)
        }
        .padding({ left: 8, right: 12, top: 8, bottom: 8 })
        .onClick(() => {
          if (this.selectedBookId.length > 0) {
            this.selectedBookId = '';
          } else {
            this.onBack();
          }
        })
        Text(this.selectedBookId.length > 0 ? this.selectedTitle : '我的书签')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
          .maxLines(1)
          .layoutWeight(1)
          .textAlign(TextAlign.Center)
        Text('   ').width(56)
      }.width('100%').padding({ top: DSSpace.STATUS_BAR })

      if (this.selectedBookId.length === 0) {
        if (this.books.length === 0) {
          Text('还没有书签，在播放页点「书签」即可记录位置')
            .fontSize(13)
            .fontColor(DSColor.TEXT_SECONDARY)
            .margin({ top: 48 })
        } else {
          List() {
            ForEach(this.books, (it: ActivityBook, idx: number) => {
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
                      if (it.latest_chapter_title) {
                        Text(it.latest_chapter_title).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1)
                      }
                    }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                    Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
                  }
                  .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                  .onClick(() => this.openBookBookmarks(it.book_id, it.book_title ?? '未命名'))
                  if (idx < this.books.length - 1) {
                    HairlineDivider({ leading: 84 })
                  }
                }
              }
            }, (it: ActivityBook) => it.book_id)
          }
          .padding({ bottom: 110 })
          .layoutWeight(1)
        }
      } else {
        List() {
          ForEach(this.bookmarks, (b: BookmarkItem, idx: number) => {
            ListItem() {
              Column() {
                Row({ space: 12 }) {
                  Row() {
                    DSIcon({ icon: $r('app.media.ic_bookmark_fill'), iconSize: 16, tint: DSColor.ACCENT })
                  }.width(34).height(34).justifyContent(FlexAlign.Center).backgroundColor(DSColor.ACCENT_SOFT).borderRadius(9)
                  Column({ space: 3 }) {
                    Text(b.chapter_title ?? '章节').fontSize(15).fontWeight(FontWeight.Medium).fontColor(DSColor.TEXT_PRIMARY).maxLines(1)
                    Text(`${formatTime(b.position)}${b.note ? ' · ' + b.note : ''}`).fontSize(12).fontColor(DSColor.ACCENT).maxLines(2)
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                  Text('删').fontSize(12).fontColor(DSColor.DANGER).padding(8).onClick(() => this.deleteBookmark(b))
                }
                .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 11, bottom: 11 })
                .onClick(() => {
                  PlayerManager.getInstance().playBook(this.selectedBookId, b.chapter_id, b.position).then((ok: boolean) => {
                    if (ok) {
                      AppStorage.setOrCreate('pl_show_full', true);
                    }
                  });
                })
                if (idx < this.bookmarks.length - 1) {
                  HairlineDivider({ leading: 60 })
                }
              }
            }
          }, (b: BookmarkItem) => b.id)
        }
        .padding({ bottom: 110 })
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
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
        Row({ space: 4 }) {
          DSIcon({ icon: $r('app.media.ic_chevron_left'), iconSize: 18, tint: DSColor.ACCENT })
          Text('返回').fontSize(16).fontColor(DSColor.ACCENT)
        }.padding({ left: 8, right: 12, top: 8, bottom: 8 }).onClick(() => this.onBack())
        Text('我的收藏').fontSize(17).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
        Text('   ').width(56)
      }.width('100%').padding({ top: DSSpace.STATUS_BAR })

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
    this.load();
  }

  private load(): void {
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

  private clearAll(): void {
    this.items = [];
    const body: DeleteAllHistoryBody = { all: true };
    APIClient.getInstance().raw(http.RequestMethod.POST, '/api/progress/recent/delete', undefined, body).catch(() => {});
  }

  private removeOne(bookId: string): void {
    this.items = this.items.filter((x: RecentItem) => x.book_id !== bookId);
    const body: DeleteBookHistoryBody = { book_ids: [bookId] };
    APIClient.getInstance().raw(http.RequestMethod.POST, '/api/progress/recent/delete', undefined, body).catch(() => {});
  }

  build() {
    Column() {
      Row() {
        Row({ space: 4 }) {
          DSIcon({ icon: $r('app.media.ic_chevron_left'), iconSize: 18, tint: DSColor.ACCENT })
          Text('返回').fontSize(16).fontColor(DSColor.ACCENT)
        }.padding({ left: 8, right: 12, top: 8, bottom: 8 }).onClick(() => this.onBack())
        Text('收听历史').fontSize(17).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
        Text(this.items.length > 0 ? '清空' : '   ')
          .fontSize(14)
          .fontColor(DSColor.ACCENT)
          .padding(12)
          .onClick(() => {
            if (this.items.length > 0) {
              this.clearAll();
            }
          })
      }.width('100%').padding({ top: DSSpace.STATUS_BAR })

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
                Text('删').fontSize(12).fontColor(DSColor.DANGER).padding(8).onClick(() => this.removeOne(it.book_id))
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
