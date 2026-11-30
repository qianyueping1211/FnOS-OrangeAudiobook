import { APIClient } from '../core/APIClient';
import { DSChip, DSColor, DSIcon, DSRadius, DSSpace, HairlineDivider } from '../core/DesignSystem';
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
  onOpenSeries: (seriesId: string) => void = () => {};
  onSwitchTab: (tabIndex: number) => void = () => {};
  onOpenSubPage: (page: string) => void = () => {};

  @StorageLink('set_library_id') selectedLibId: string = '';
  @StorageLink('set_progress') showProgress: boolean = true;
  @StorageLink('set_cover_shape') coverShape: string = 'square';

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
    Stack({ alignContent: Alignment.TopStart }) {
      // 方案 B 首页左上角橙色径向氛围光晕（穿透状态栏，1:1 对齐 iOS homeBackdrop）
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor(DSColor.CANVAS)
      Column()
        .width('100%')
        .height(380)
        .radialGradient({
          center: ['0%', '0%'],
          radius: 340,
          colors: [['#3DFF7A1A', 0.0], ['#000D0E12', 1.0]]
        })

      Refresh({ refreshing: $$this.refreshing }) {
        Scroll() {
          Column({ space: 22 }) {
            Text('现在收听')
              .fontSize(30)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: DSSpace.STATUS_BAR + 6 })

            // 点击直达搜索页的原生质感搜索栏
            Row({ space: 8 }) {
              DSIcon({ icon: $r('app.media.ic_search'), iconSize: 16, tint: DSColor.TEXT_SECONDARY })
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

            // Hero 继续收听卡片（模糊封面氛围底 + 声波图标 + 剩余分钟 + 橙色发光播放钮）
            if (this.recent.length > 0) {
              this.heroCard(this.recent[0])
            }

            // 为你推荐
            if (this.recommended().length > 0) {
              this.bookSection('为你推荐', this.recommended(), () => this.onSwitchTab(1))
            }

            // 快捷入口（收藏 / 历史 / 书单：单行紧凑胶囊）
            Row({ space: 10 }) {
              this.quickPill($r('app.media.ic_heart_fill'), '收藏', `${this.favorites.length}`, () => this.onOpenSubPage('favorites'))
              this.quickPill($r('app.media.ic_history'), '历史', `${this.recent.length}`, () => this.onOpenSubPage('history'))
              this.quickPill($r('app.media.ic_playlist'), '书单', `${this.playlists.length}`, () => this.onSwitchTab(2))
            }
            .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
            .width('100%')

            // 最近上新
            if (this.latest.length > 0) {
              this.bookSection('最近上新', this.latest, () => this.onSwitchTab(1))
            }

            // 最近收听（1:1 对齐 iOS 首页最近收听横向卡片栏）
            if (this.recent.length > 0) {
              this.recentSection()
            }

            // 书单与系列（1:1 对齐 iOS：包含书单 + 系列）
            if (this.playlists.length > 0 || this.series.length > 0) {
              Column({ space: 10 }) {
                Row() {
                  Text('书单与系列')
                    .fontSize(20)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(DSColor.TEXT_PRIMARY)
                  Blank()
                  Row({ space: 2 }) {
                    Text('查看全部')
                      .fontSize(13)
                      .fontColor(DSColor.ACCENT)
                    DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 13, tint: DSColor.ACCENT })
                  }
                  .onClick(() => this.onSwitchTab(2))
                }
                .width('100%')
                .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

                Column() {
                  ForEach(this.playlists.slice(0, 4), (p: Playlist, idx: number) => {
                    Column() {
                      this.collectionRow($r('app.media.ic_playlist'), p.title, `${playlistCount(p)} 本`, () => this.onOpenPlaylist(p.id))
                      if (idx < Math.min(4, this.playlists.length) - 1 || this.series.length > 0) {
                        HairlineDivider({ leading: 56 })
                      }
                    }
                  }, (p: Playlist) => p.id)

                  ForEach(this.series.slice(0, 2), (s: Series, idx: number) => {
                    Column() {
                      this.collectionRow($r('app.media.ic_library'), s.title ?? s.name ?? '未命名系列', s.author ?? '', () => this.onOpenSeries(s.id))
                      if (idx < Math.min(2, this.series.length) - 1) {
                        HairlineDivider({ leading: 56 })
                      }
                    }
                  }, (s: Series) => s.id)
                }
                .backgroundColor(DSColor.SURFACE)
                .borderRadius(DSRadius.CARD)
                .border({ width: 0.75, color: DSColor.STROKE })
                .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
              }
            }
          }
          .padding({ bottom: 150 })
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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }

  @Builder
  collectionRow(icon: Resource, title: string, sub: string, action: () => void) {
    Row({ space: 12 }) {
      Row() {
        DSIcon({ icon: icon, iconSize: 16, tint: DSColor.ACCENT })
      }
      .width(32)
      .height(32)
      .justifyContent(FlexAlign.Center)
      .backgroundColor(DSColor.ACCENT_SOFT)
      .borderRadius(9)

      Column({ space: 2 }) {
        Text(title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(DSColor.TEXT_PRIMARY)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (sub.length > 0) {
          Text(sub)
            .fontSize(12)
            .fontColor(DSColor.TEXT_SECONDARY)
            .maxLines(1)
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 14, tint: '#66FFFFFF' })
    }
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .onClick(() => action())
  }

  @Builder
  heroCard(item: RecentItem) {
    Stack() {
      // 底层：当前书籍模糊封面氛围 + 暖暗渐变
      if (APIClient.getInstance().coverURL(item.cover_url, item.library_id, item.book_id, 300).length > 0) {
        Image(APIClient.getInstance().coverURL(item.cover_url, item.library_id, item.book_id, 300))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .blur(40)
          .opacity(0.35)
      }
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 135,
          colors: [['#D84D2414', 0.0], ['#EB1D1A24', 1.0]]
        })

      Row({ space: 14 }) {
        CoverView({
          url: APIClient.getInstance().coverURL(item.cover_url, item.library_id, item.book_id, 400),
          corner: DSRadius.COVER_MD,
          coverSize: 96
        })
          .shadow({ radius: 14, color: '#66000000', offsetY: 6 })
          .onClick(() => this.onOpenBook(item.book_id))

        Column({ space: 6 }) {
          Row({ space: 5 }) {
            DSIcon({ icon: $r('app.media.ic_waveform'), iconSize: 12, tint: DSColor.ACCENT })
            Text(this.heroRemainText(item))
              .fontSize(11)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.ACCENT)
              .maxLines(1)
          }

          Text(item.book_title ?? '未命名')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_PRIMARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.MARQUEE })
            .width('100%')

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
          Circle()
            .width(42)
            .height(42)
            .fill(DSColor.ACCENT)
            .shadow({ radius: 12, color: '#66FF7A1A', offsetY: 4 })
          if (this.starting) {
            LoadingProgress().width(20).height(20).color('#FFFFFF')
          } else {
            DSIcon({ icon: $r('app.media.ic_play'), iconSize: 16, tint: '#FFFFFF' })
              .margin({ left: 2 })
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
      .width('100%')
    }
    .height(124)
    .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
    .clip(true)
    .borderRadius(22)
    .border({ width: 1, color: '#24FFFFFF' })
  }

  private heroRemainText(item: RecentItem): string {
    const remain = Math.max(0, (item.duration ?? 0) - (item.position ?? 0));
    if (remain > 60) {
      return `继续收听 · 剩 ${Math.floor(remain / 60)} 分钟`;
    }
    return '继续收听';
  }

  @Builder
  quickPill(icon: Resource, title: string, count: string, action: () => void) {
    Row({ space: 6 }) {
      DSIcon({ icon: icon, iconSize: 15, tint: DSColor.ACCENT })
      Text(title)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor(DSColor.TEXT_PRIMARY)
        .maxLines(1)
      if (count.length > 0) {
        Text(count)
          .fontSize(12)
          .fontColor(DSColor.TEXT_SECONDARY)
          .maxLines(1)
      }
    }
    .layoutWeight(1)
    .height(40)
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
    .backgroundColor(DSColor.SURFACE)
    .borderRadius(14)
    .border({ width: 0.75, color: DSColor.STROKE })
    .onClick(() => action())
  }

  @Builder
  recentSection() {
    Column({ space: 12 }) {
      Row() {
        Text('最近收听')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
        Blank()
        Row({ space: 2 }) {
          Text('查看全部')
            .fontSize(13)
            .fontColor(DSColor.ACCENT)
          DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 13, tint: DSColor.ACCENT })
        }
        .onClick(() => this.onOpenSubPage('history'))
      }
      .width('100%')
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

      Scroll() {
        Row({ space: DSSpace.GRID }) {
          ForEach(this.recent.slice(0, 6), (item: RecentItem) => {
            Column({ space: 6 }) {
              CoverView({
                url: APIClient.getInstance().coverURL(item.cover_url, item.library_id, item.book_id, 300),
                corner: DSRadius.COVER_MD,
                coverSize: 132,
                aspect: this.aspect()
              })
                .shadow({ radius: 10, color: '#44000000', offsetY: 4 })
              Text(item.book_title ?? '未命名')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(DSColor.TEXT_PRIMARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.MARQUEE })
                .width(132)
              if (item.chapter_title && item.chapter_title.length > 0) {
                Text(item.chapter_title)
                  .fontSize(12)
                  .fontColor(DSColor.TEXT_SECONDARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width(132)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .onClick(() => this.onOpenBook(item.book_id))
          }, (item: RecentItem) => item.book_id)
        }
        .alignItems(VerticalAlign.Top)
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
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
        Row({ space: 2 }) {
          Text('查看全部')
            .fontSize(13)
            .fontColor(DSColor.ACCENT)
          DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 13, tint: DSColor.ACCENT })
        }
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
                coverSize: 132,
                aspect: this.aspect()
              })
                .shadow({ radius: 10, color: '#44000000', offsetY: 4 })
              Text(bookDisplayTitle(b))
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor(DSColor.TEXT_PRIMARY)
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.MARQUEE })
                .width(132)
              if (b.author && b.author.length > 0) {
                Text(b.author)
                  .fontSize(12)
                  .fontColor(DSColor.TEXT_SECONDARY)
                  .maxLines(1)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .width(132)
              }
            }
            .alignItems(HorizontalAlign.Start)
            .onClick(() => this.onOpenBook(b.id))
          }, (b: Book) => b.id)
        }
        .alignItems(VerticalAlign.Top)
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
      }
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)
      .width('100%')
    }
    .width('100%')
  }
}
