import { APIClient } from '../core/APIClient';
import { DSChip, DSColor, DSRadius, DSSpace, DSSearchField, HairlineDivider } from '../core/DesignSystem';
import { PlayerManager } from '../core/PlayerManager';
import { SettingsStore } from '../core/SettingsStore';
import { CoverView } from '../components/CommonViews';
import {
  Book,
  LibraryInfo,
  PageResponse,
  Playlist,
  RecentItem,
  Series,
  bookDisplayTitle,
  bookProgressBadge,
  playlistCount
} from '../model/Models';

@Component
export struct HomeView {
  onOpenBook: (bookId: string) => void = () => {};
  onOpenPlaylist: (playlistId: string) => void = () => {};
  onSwitchTab: (tabIndex: number) => void = () => {};
  onOpenSubPage: (page: string) => void = () => {};

  @StorageLink('set_library_id') selectedLibId: string = '';
  @StorageLink('set_progress') showProgress: boolean = true;
  @StorageLink('set_cover_shape') coverShape: string = 'square';

  @State private query: string = '';
  @State private latest: Book[] = [];
  @State private recent: RecentItem[] = [];
  @State private favorites: Book[] = [];
  @State private playlists: Playlist[] = [];
  @State private series: Series[] = [];
  @State private libs: LibraryInfo[] = [];
  @State private starting: boolean = false;
  @State private refreshing: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const api = APIClient.getInstance();
    const s = SettingsStore.getInstance();
    const results = await Promise.all([
      api.fetch<PageResponse<Book>>('/api/books/page', { 'page_size': '12', 'sort': 'created' }),
      api.fetch<RecentItem[]>('/api/progress/recent'),
      api.fetch<Book[]>('/api/favorites'),
      api.fetch<Playlist[]>('/api/playlists'),
      api.fetch<Series[]>('/api/v1/series'),
      api.fetch<LibraryInfo[]>('/api/libraries')
    ]);
    if (results[0]) {
      this.latest = results[0].items.filter((b: Book) => b.library_type !== 'source' && !s.isHiddenBook(b));
    }
    if (results[1]) {
      const seen = new Set<string>();
      const dedup: RecentItem[] = [];
      for (let i = 0; i < results[1].length; i++) {
        const it = results[1][i];
        if (!s.isHiddenRecent(it) && !seen.has(it.book_id)) {
          seen.add(it.book_id);
          dedup.push(it);
        }
      }
      this.recent = dedup.slice(0, 10);
    }
    if (results[2]) {
      this.favorites = results[2].filter((b: Book) => !s.isHiddenBook(b)).slice(0, 20);
    }
    if (results[3]) {
      this.playlists = results[3];
    }
    if (results[4]) {
      this.series = results[4];
    }
    if (results[5]) {
      this.libs = results[5].filter((l: LibraryInfo) => l.library_type !== 'source');
    }
    this.refreshing = false;
  }

  private recommended(): Book[] {
    const seen = new Set<string>();
    const out: Book[] = [];
    const merged: Book[] = this.favorites.concat(this.latest);
    for (let i = 0; i < merged.length && out.length < 8; i++) {
      if (!seen.has(merged[i].id)) {
        seen.add(merged[i].id);
        out.push(merged[i]);
      }
    }
    return out;
  }

  private aspect(): number {
    return this.coverShape === 'rect' ? 0.75 : 1;
  }

  build() {
    Refresh({ refreshing: $$this.refreshing }) {
      Scroll() {
        Column({ space: 20 }) {
          Text('现在收听')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_PRIMARY)
            .width('100%')
            .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8 })

          // 点击直达搜索页的伪搜索栏（避免在首页输入却不跳搜索的困惑）
          Row({ space: 8 }) {
            Text('🔍').fontSize(14).opacity(0.6)
            Text('搜索书名、作者、演播者')
              .fontSize(15)
              .fontColor(DSColor.TEXT_SECONDARY)
              .layoutWeight(1)
          }
          .height(40)
          .padding({ left: 12, right: 12 })
          .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
          .backgroundColor(DSColor.SURFACE)
          .borderRadius(DSRadius.INPUT)
          .border({ width: 0.75, color: DSColor.STROKE })
          .onClick(() => {
            this.onOpenSubPage('search');
          })

          // 横向媒体库速切胶囊
          if (this.libs.length > 0) {
            Scroll() {
              Row({ space: DSSpace.SM }) {
                DSChip({
                  title: '全部书库',
                  active: this.selectedLibId.length === 0,
                  onTap: () => {
                    SettingsStore.getInstance().setLibrary('');
                    this.onSwitchTab(1);
                  }
                })
                ForEach(this.libs, (lib: LibraryInfo) => {
                  DSChip({
                    title: lib.name,
                    active: this.selectedLibId === lib.id,
                    onTap: () => {
                      SettingsStore.getInstance().setLibrary(lib.id);
                      this.onSwitchTab(1);
                    }
                  })
                }, (lib: LibraryInfo) => lib.id)
              }
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
            }
            .scrollable(ScrollDirection.Horizontal)
            .scrollBar(BarState.Off)
            .width('100%')
          }

          // Hero 继续收听卡片
          if (this.recent.length > 0) {
            this.heroCard(this.recent[0])
          }

          // 为你推荐
          if (this.recommended().length > 0) {
            this.bookSection('为你推荐', this.recommended(), () => this.onSwitchTab(1))
          }

          // 快捷入口（收藏 / 历史 / 书单）
          Row({ space: 10 }) {
            this.quickPill('♥', '收藏', `${this.favorites.length} 本`, () => this.onOpenSubPage('favorites'))
            this.quickPill('🕒', '历史', `${this.recent.length} 项`, () => this.onOpenSubPage('history'))
            this.quickPill('☰', '书单', `${this.playlists.length} 个`, () => this.onSwitchTab(2))
          }
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
          .width('100%')

          // 最近上新
          if (this.latest.length > 0) {
            this.bookSection('最近上新', this.latest, () => this.onSwitchTab(1))
          }

          // 书单与系列（单个 16vp 容器 + HairlineDivider）
          if (this.playlists.length > 0) {
            Column({ space: 10 }) {
              Row() {
                Text('书单与系列')
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(DSColor.TEXT_PRIMARY)
                Blank()
                Text('查看全部 ›')
                  .fontSize(13)
                  .fontColor(DSColor.ACCENT)
                  .onClick(() => this.onSwitchTab(2))
              }
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

              Column() {
                ForEach(this.playlists.slice(0, 4), (p: Playlist, idx: number) => {
                  Column() {
                    Row({ space: 12 }) {
                      Text('☰')
                        .fontSize(15)
                        .fontColor(DSColor.ACCENT)
                        .width(30)
                        .height(30)
                        .textAlign(TextAlign.Center)
                        .backgroundColor(DSColor.ACCENT_SOFT)
                        .borderRadius(8)
                      Column({ space: 2 }) {
                        Text(p.title)
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(DSColor.TEXT_PRIMARY)
                          .maxLines(1)
                        Text(`${playlistCount(p)} 本`)
                          .fontSize(12)
                          .fontColor(DSColor.TEXT_SECONDARY)
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      Text('›')
                        .fontSize(18)
                        .fontColor(DSColor.TEXT_SECONDARY)
                    }
                    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
                    .onClick(() => this.onOpenPlaylist(p.id))

                    if (idx < Math.min(4, this.playlists.length) - 1) {
                      HairlineDivider({ leading: 56 })
                    }
                  }
                }, (p: Playlist) => p.id)
              }
              .backgroundColor(DSColor.SURFACE)
              .borderRadius(DSRadius.CARD)
              .border({ width: 0.75, color: DSColor.STROKE })
              .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
            }
          }
        }
        .padding({ bottom: 110 })
        .width('100%')
      }
      .scrollBar(BarState.Off)
      .width('100%')
      .height('100%')
    }
    .onRefreshing(() => {
      this.load();
    })
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }

  @Builder
  heroCard(item: RecentItem) {
    Row({ space: 14 }) {
      CoverView({
        url: APIClient.getInstance().coverURL(item.cover_url, item.library_id, item.book_id, 400),
        corner: DSRadius.COVER_MD,
        coverSize: 92
      })
        .onClick(() => this.onOpenBook(item.book_id))

      Column({ space: 6 }) {
        Text('继续收听')
          .fontSize(11)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.ACCENT)
        Text(item.book_title ?? '未命名')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (item.chapter_title && item.chapter_title.length > 0) {
          Text(item.chapter_title)
            .fontSize(12)
            .fontColor(DSColor.TEXT_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        Stack({ alignContent: Alignment.Start }) {
          Row().width('100%').height(4).backgroundColor('#28FFFFFF').borderRadius(2)
          Row()
            .width(`${Math.round(Math.min(1, Math.max(0, (item.position ?? 0) / Math.max(item.duration ?? 1, 1))) * 100)}%`)
            .height(4)
            .backgroundColor(DSColor.ACCENT)
            .borderRadius(2)
        }
        .width('100%')
        .margin({ top: 2 })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Stack({ alignContent: Alignment.Center }) {
        Circle().width(42).height(42).fill(DSColor.ACCENT)
        if (this.starting) {
          LoadingProgress().width(20).height(20).color('#FFFFFF')
        } else {
          Text('▶').fontSize(15).fontColor('#FFFFFF').margin({ left: 2 })
        }
      }
      .onClick(() => {
        if (this.starting) {
          return;
        }
        this.starting = true;
        PlayerManager.getInstance().playBook(item.book_id, item.chapter_id, item.position).then(() => {
          this.starting = false;
          AppStorage.setOrCreate('pl_show_full', true);
        });
      })
    }
    .padding(14)
    .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
    .linearGradient({
      angle: 135,
      colors: [['#D84A2112', 0.0], ['#E61D1924', 1.0]]
    })
    .borderRadius(DSRadius.CARD)
    .border({ width: 0.75, color: DSColor.STROKE })
  }

  @Builder
  quickPill(icon: string, title: string, sub: string, action: () => void) {
    Row({ space: 8 }) {
      Text(icon).fontSize(16).fontColor(DSColor.ACCENT)
      Column({ space: 2 }) {
        Text(title).fontSize(13).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY)
        Text(sub).fontSize(11).fontColor(DSColor.TEXT_SECONDARY)
      }
      .alignItems(HorizontalAlign.Start)
    }
    .layoutWeight(1)
    .padding({ left: 12, right: 10, top: 12, bottom: 12 })
    .backgroundColor(DSColor.SURFACE)
    .borderRadius(DSRadius.CARD)
    .border({ width: 0.75, color: DSColor.STROKE })
    .onClick(() => action())
  }

  @Builder
  bookSection(title: string, items: Book[], onMore: () => void) {
    Column({ space: 12 }) {
      Row() {
        Text(title)
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
        Blank()
        Text('查看全部 ›')
          .fontSize(13)
          .fontColor(DSColor.ACCENT)
          .onClick(() => onMore())
      }
      .width('100%')
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

      Scroll() {
        Row({ space: DSSpace.GRID }) {
          ForEach(items, (b: Book) => {
            Column({ space: 6 }) {
              CoverView({
                url: APIClient.getInstance().coverURL(b.cover_url, b.library_id, b.id, 300),
                corner: DSRadius.COVER_MD,
                badge: this.showProgress ? bookProgressBadge(b) : '',
                coverSize: 126,
                aspect: this.aspect()
              })
              Text(bookDisplayTitle(b))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(DSColor.TEXT_PRIMARY)
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
                .width(126)
              if (b.author && b.author.length > 0) {
                Text(b.author)
                  .fontSize(12)
                  .fontColor(DSColor.TEXT_SECONDARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width(126)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .onClick(() => this.onOpenBook(b.id))
          }, (b: Book) => b.id)
        }
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
  }
}
