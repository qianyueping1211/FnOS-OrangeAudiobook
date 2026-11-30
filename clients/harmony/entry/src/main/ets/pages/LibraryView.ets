import { APIClient } from '../core/APIClient';
import { DSChip, DSColor, DSIcon, DSRadius, DSSpace, DSTag, HairlineDivider } from '../core/DesignSystem';
import { SettingsStore } from '../core/SettingsStore';
import { BookRow, CoverView } from '../components/CommonViews';
import { Book, LibraryInfo, PageResponse, Series, bookDisplayTitle, bookProgressBadge } from '../model/Models';

@Component
export struct LibraryView {
  onOpenBook: (bookId: string) => void = () => {};
  onOpenSeries: (seriesId: string) => void = () => {};
  onOpenSearch: () => void = () => {};

  @StorageLink('set_library_id') @Watch('onFilterChanged') libraryId: string = '';
  @StorageLink('set_sort_by') @Watch('reload') sortBy: string = 'createdAt';
  @StorageLink('set_view_mode') viewMode: string = 'grid';
  @StorageLink('set_progress') showProgress: boolean = true;
  @StorageLink('set_cover_shape') coverShape: string = 'square';

  @State private items: Book[] = [];
  @State private libs: LibraryInfo[] = [];
  @State private series: Series[] = [];
  @State private loading: boolean = false;
  @State private refreshing: boolean = false;
  private page: number = 1;
  private total: number = 0;

  aboutToAppear(): void {
    this.loadLibraries();
    this.loadSeries();
    this.reload();
  }

  onFilterChanged(): void {
    this.loadSeries();
    this.reload();
  }

  private async loadLibraries(): Promise<void> {
    const res = await APIClient.getInstance().fetch<LibraryInfo[]>('/api/libraries');
    if (res) {
      this.libs = res.filter((l: LibraryInfo) => l.library_type !== 'source');
    }
  }

  private async loadSeries(): Promise<void> {
    const q: Record<string, string> = {};
    if (this.libraryId.length > 0) {
      q['library_id'] = this.libraryId;
    }
    const res = await APIClient.getInstance().fetch<Series[]>('/api/v1/series', q);
    if (res) {
      this.series = res;
    }
  }

  async reload(): Promise<void> {
    this.loading = this.items.length === 0;
    this.page = 1;
    const q: Record<string, string> = {
      'page': '1',
      'page_size': '30',
      'sort': this.sortBy === 'createdAt' ? 'created' : this.sortBy
    };
    if (this.libraryId.length > 0) {
      q['library_id'] = this.libraryId;
    }
    const res = await APIClient.getInstance().fetch<PageResponse<Book>>('/api/books/page', q);
    if (res) {
      this.items = res.items.filter((b: Book) => b.library_type !== 'source');
      this.total = res.total ?? res.items.length;
    }
    this.loading = false;
    this.refreshing = false;
  }

  private async loadMore(): Promise<void> {
    if (this.loading || this.items.length >= this.total) {
      return;
    }
    this.page += 1;
    const q: Record<string, string> = {
      'page': `${this.page}`,
      'page_size': '30',
      'sort': this.sortBy === 'createdAt' ? 'created' : this.sortBy
    };
    if (this.libraryId.length > 0) {
      q['library_id'] = this.libraryId;
    }
    const res = await APIClient.getInstance().fetch<PageResponse<Book>>('/api/books/page', q);
    if (res) {
      const more = res.items.filter((b: Book) => b.library_type !== 'source');
      this.items = this.items.concat(more);
    }
  }

  private sortLabel(): string {
    if (this.sortBy === 'title') {
      return '按书名';
    }
    if (this.sortBy === 'author') {
      return '按作者';
    }
    if (this.sortBy === 'year') {
      return '按年份';
    }
    return '最近添加';
  }

  private cycleSort(): void {
    const order = ['createdAt', 'title', 'author', 'year'];
    const idx = order.indexOf(this.sortBy);
    const next = order[(idx + 1) % order.length];
    SettingsStore.getInstance().setSort(next);
  }

  private seriesCover(s: Series): string {
    const api = APIClient.getInstance();
    if (s.cover_url && s.cover_url.length > 0) {
      return api.coverURL(s.cover_url, s.library_id, s.id, 300);
    }
    if (s.books && s.books.length > 0) {
      const b = s.books[0];
      return api.coverURL(b.cover_url, b.library_id, b.id, 300);
    }
    return '';
  }

  @Builder
  filterMenuBuilder() {
    Column({ space: 2 }) {
      this.sortMenuRow('createdAt', '最近添加')
      this.sortMenuRow('title', '书名')
      this.sortMenuRow('author', '作者')
      this.sortMenuRow('year', '年份')

      Row()
        .width('100%')
        .height(0.5)
        .backgroundColor(DSColor.DIVIDER)
        .margin({ top: 4, bottom: 4 })

      Row({ space: 10 }) {
        if (this.viewMode !== 'list') {
          DSIcon({ icon: $r('app.media.ic_check'), iconSize: 15, tint: DSColor.TEXT_PRIMARY })
        } else {
          Row().width(15).height(15)
        }
        DSIcon({ icon: $r('app.media.ic_grid'), iconSize: 16, tint: DSColor.ACCENT })
        Text('网格显示')
          .fontSize(15)
          .fontColor(DSColor.TEXT_PRIMARY)
          .layoutWeight(1)
      }
      .width(180)
      .padding({ left: 12, right: 12, top: 11, bottom: 11 })
      .onClick(() => {
        SettingsStore.getInstance().setViewMode(this.viewMode === 'list' ? 'grid' : 'list');
      })
    }
    .padding({ top: 6, bottom: 6 })
    .backgroundColor('#1C1D24')
    .borderRadius(14)
  }

  @Builder
  sortMenuRow(key: string, label: string) {
    Row({ space: 10 }) {
      if (this.sortBy === key) {
        DSIcon({ icon: $r('app.media.ic_check'), iconSize: 15, tint: DSColor.TEXT_PRIMARY })
      } else {
        Row().width(15).height(15)
      }
      Text(label)
        .fontSize(15)
        .fontWeight(this.sortBy === key ? FontWeight.Medium : FontWeight.Normal)
        .fontColor(DSColor.TEXT_PRIMARY)
        .layoutWeight(1)
    }
    .width(180)
    .padding({ left: 12, right: 12, top: 10, bottom: 10 })
    .onClick(() => {
      SettingsStore.getInstance().setSort(key);
    })
  }

  build() {
    Column() {
      // 顶部大标题 + 右上角单一筛选菜单钮（1:1 对齐 iOS：排序 + 网格显示）
      Row() {
        Text('书架')
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
        Blank()
        Row() {
          DSIcon({ icon: $r('app.media.ic_filter'), iconSize: 22, tint: DSColor.ACCENT })
        }
        .width(38)
        .height(38)
        .justifyContent(FlexAlign.Center)
        .bindMenu(this.filterMenuBuilder)
      }
      .width('100%')
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: DSSpace.STATUS_BAR + 6, bottom: 10 })

      // 书架搜索栏（1:1 对齐 iOS searchable）
      Row({ space: 8 }) {
        DSIcon({ icon: $r('app.media.ic_search'), iconSize: 16, tint: DSColor.TEXT_SECONDARY })
        Text('搜索书名、作者、演播者')
          .fontSize(15)
          .fontColor(DSColor.TEXT_SECONDARY)
          .layoutWeight(1)
      }
      .height(40)
      .padding({ left: 12, right: 12 })
      .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE, bottom: 10 })
      .backgroundColor(DSColor.SURFACE)
      .borderRadius(DSRadius.INPUT)
      .border({ width: 0.75, color: DSColor.STROKE })
      .onClick(() => this.onOpenSearch())

      Refresh({ refreshing: $$this.refreshing }) {
        Scroll() {
          Column({ space: 12 }) {
            // 媒体库胶囊速切
            if (this.libs.length > 0) {
              Scroll() {
                Row({ space: DSSpace.SM }) {
                  DSChip({
                    title: '全部书库',
                    active: this.libraryId.length === 0,
                    onTap: () => SettingsStore.getInstance().setLibrary('')
                  })
                  ForEach(this.libs, (l: LibraryInfo) => {
                    DSChip({
                      title: l.name,
                      active: this.libraryId === l.id,
                      onTap: () => SettingsStore.getInstance().setLibrary(l.id)
                    })
                  }, (l: LibraryInfo) => l.id)
                }
                .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
              }
              .scrollable(ScrollDirection.Horizontal)
              .scrollBar(BarState.Off)
              .width('100%')
            }

            // 系列横向卡片栏（1:1 对齐 iOS LibraryView.seriesRow）
            if (this.series.length > 0) {
              Column({ space: 10 }) {
                Text('系列')
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(DSColor.TEXT_PRIMARY)
                  .width('100%')
                  .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

                Scroll() {
                  Row({ space: DSSpace.GRID }) {
                    ForEach(this.series, (s: Series) => {
                      Column({ space: 6 }) {
                        CoverView({
                          url: this.seriesCover(s),
                          corner: DSRadius.COVER_MD,
                          badge: `${s.books ? s.books.length : 0} 本`,
                          coverSize: 122,
                          aspect: this.coverShape === 'rect' ? 0.75 : 1
                        })
                          .shadow({ radius: 10, color: '#44000000', offsetY: 4 })
                        Text(s.title ?? s.name ?? '未命名系列')
                          .fontSize(13)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(DSColor.TEXT_PRIMARY)
                          .maxLines(2)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .width(122)
                        if (s.author && s.author.length > 0) {
                          Text(s.author)
                            .fontSize(11)
                            .fontColor(DSColor.TEXT_SECONDARY)
                            .maxLines(1)
                            .width(122)
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .onClick(() => this.onOpenSeries(s.id))
                    }, (s: Series) => s.id)
                  }
                  .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
              }
              .padding({ top: 4 })
            }

            if (this.loading) {
              Column() {
                LoadingProgress().width(32).height(32).color(DSColor.ACCENT)
              }
              .width('100%')
              .padding({ top: 60 })
              .justifyContent(FlexAlign.Center)
            } else if (this.items.length === 0) {
              Text('书架还是空的')
                .fontSize(14)
                .fontColor(DSColor.TEXT_SECONDARY)
                .padding({ top: 48 })
            } else if (this.viewMode === 'list') {
              Column() {
                ForEach(this.items, (b: Book, idx: number) => {
                  Column() {
                    Row({ space: 10 }) {
                      BookRow({ book: b }).layoutWeight(1)
                      if (this.showProgress && bookProgressBadge(b).length > 0) {
                        DSTag({
                          title: bookProgressBadge(b),
                          tint: bookProgressBadge(b) === '已读' ? DSColor.SUCCESS : DSColor.ACCENT
                        })
                      }
                      DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 14, tint: '#66FFFFFF' })
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                    .onClick(() => this.onOpenBook(b.id))

                    if (idx < this.items.length - 1) {
                      HairlineDivider({ leading: 84 })
                    }
                  }
                }, (b: Book) => b.id)
              }
              .width('100%')
            } else {
              // 3 列自适应宽屏网格（铺满对齐，不再写死 108vp）
              Grid() {
                ForEach(this.items, (b: Book) => {
                  GridItem() {
                    Column({ space: 6 }) {
                      CoverView({
                        url: APIClient.getInstance().coverURL(b.cover_url, b.library_id, b.id, 300),
                        corner: DSRadius.COVER_MD,
                        badge: this.showProgress ? bookProgressBadge(b) : '',
                        coverSize: 0,
                        aspect: this.coverShape === 'rect' ? 0.75 : 1
                      })
                        .shadow({ radius: 10, color: '#44000000', offsetY: 4 })
                      Text(bookDisplayTitle(b))
                        .fontSize(13)
                        .fontWeight(FontWeight.Medium)
                        .fontColor(DSColor.TEXT_PRIMARY)
                        .maxLines(2)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                      if (b.author && b.author.length > 0) {
                        Text(b.author)
                          .fontSize(11)
                          .fontColor(DSColor.TEXT_SECONDARY)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .width('100%')
                      }
                    }
                    .width('100%')
                    .alignItems(HorizontalAlign.Start)
                    .onClick(() => this.onOpenBook(b.id))
                  }
                }, (b: Book) => b.id)
              }
              .columnsTemplate('1fr 1fr 1fr')
              .columnsGap(14)
              .rowsGap(18)
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 4 })
              .width('100%')
            }

            if (this.items.length < this.total) {
              Text('加载更多')
                .fontSize(13)
                .fontColor(DSColor.ACCENT)
                .padding({ top: 12, bottom: 12 })
                .onClick(() => this.loadMore())
            }
          }
          .padding({ bottom: 150 })
          .width('100%')
        }
        .scrollBar(BarState.Off)
        .onScrollEdge((edge: Edge) => {
          if (edge === Edge.Bottom) {
            this.loadMore();
          }
        })
        .width('100%')
        .height('100%')
      }
      .onRefreshing(() => {
        this.loadSeries();
        this.reload();
      })
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
