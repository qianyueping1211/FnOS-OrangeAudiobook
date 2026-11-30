import { APIClient } from '../core/APIClient';
import { DSChip, DSColor, DSRadius, DSSpace, DSTag, HairlineDivider } from '../core/DesignSystem';
import { SettingsStore } from '../core/SettingsStore';
import { BookRow, CoverView } from '../components/CommonViews';
import { Book, LibraryInfo, PageResponse, bookDisplayTitle, bookProgressBadge } from '../model/Models';

@Component
export struct LibraryView {
  onOpenBook: (bookId: string) => void = () => {};
  onOpenSearch: () => void = () => {};

  @StorageLink('set_library_id') @Watch('reload') libraryId: string = '';
  @StorageLink('set_sort_by') @Watch('reload') sortBy: string = 'createdAt';
  @StorageLink('set_view_mode') viewMode: string = 'grid';
  @StorageLink('set_progress') showProgress: boolean = true;
  @StorageLink('set_cover_shape') coverShape: string = 'square';

  @State private items: Book[] = [];
  @State private libs: LibraryInfo[] = [];
  @State private loading: boolean = false;
  @State private refreshing: boolean = false;
  private page: number = 1;
  private total: number = 0;

  aboutToAppear(): void {
    this.loadLibraries();
    this.reload();
  }

  private async loadLibraries(): Promise<void> {
    const res = await APIClient.getInstance().fetch<LibraryInfo[]>('/api/libraries');
    if (res) {
      this.libs = res.filter((l: LibraryInfo) => l.library_type !== 'source');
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

  build() {
    Column() {
      // 顶部标题与排序 / 视图切换
      Row() {
        Text('书架')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor(DSColor.TEXT_PRIMARY)
        Blank()
        Row({ space: 8 }) {
          DSChip({
            title: this.sortLabel(),
            active: false,
            onTap: () => this.cycleSort()
          })
          Text(this.viewMode === 'list' ? '⊞' : '☰')
            .fontSize(20)
            .fontColor(DSColor.ACCENT)
            .padding(8)
            .onClick(() => {
              SettingsStore.getInstance().setViewMode(this.viewMode === 'list' ? 'grid' : 'list');
            })
        }
      }
      .width('100%')
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 8 })

      // 书架顶部搜索入口（与首页完全一致，点开直接搜书架+在线）
      Row({ space: 8 }) {
        Text('🔍').fontSize(14).opacity(0.6)
        Text('在书架和在线书源中搜索')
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
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, bottom: 10 })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      Refresh({ refreshing: $$this.refreshing }) {
        if (this.loading) {
          Column() {
            LoadingProgress().width(32).height(32).color(DSColor.ACCENT)
          }
          .width('100%')
          .height('100%')
          .justifyContent(FlexAlign.Center)
        } else if (this.viewMode === 'list') {
          List() {
            ForEach(this.items, (b: Book, idx: number) => {
              ListItem() {
                Column() {
                  Row({ space: 10 }) {
                    BookRow({ book: b }).layoutWeight(1)
                    if (this.showProgress && bookProgressBadge(b).length > 0) {
                      DSTag({
                        title: bookProgressBadge(b),
                        tint: bookProgressBadge(b) === '已读' ? DSColor.SUCCESS : DSColor.ACCENT
                      })
                    }
                  }
                  .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                  .onClick(() => this.onOpenBook(b.id))

                  if (idx < this.items.length - 1) {
                    HairlineDivider({ leading: 84 })
                  }
                }
              }
            }, (b: Book) => b.id)
          }
          .padding({ bottom: 110 })
          .width('100%')
          .height('100%')
          .onReachEnd(() => this.loadMore())
        } else {
          Grid() {
            ForEach(this.items, (b: Book) => {
              GridItem() {
                Column({ space: 6 }) {
                  CoverView({
                    url: APIClient.getInstance().coverURL(b.cover_url, b.library_id, b.id, 300),
                    corner: DSRadius.COVER_MD,
                    badge: this.showProgress ? bookProgressBadge(b) : '',
                    coverSize: 108,
                    aspect: this.coverShape === 'rect' ? 0.75 : 1
                  })
                  Text(bookDisplayTitle(b))
                    .fontSize(13)
                    .fontWeight(FontWeight.Medium)
                    .fontColor(DSColor.TEXT_PRIMARY)
                    .maxLines(2)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .width(108)
                  if (b.author && b.author.length > 0) {
                    Text(b.author)
                      .fontSize(11)
                      .fontColor(DSColor.TEXT_SECONDARY)
                      .maxLines(1)
                      .width(108)
                  }
                }
                .alignItems(HorizontalAlign.Start)
                .onClick(() => this.onOpenBook(b.id))
              }
            }, (b: Book) => b.id)
          }
          .columnsTemplate('1fr 1fr 1fr')
          .columnsGap(12)
          .rowsGap(18)
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 6, bottom: 110 })
          .width('100%')
          .height('100%')
          .onReachEnd(() => this.loadMore())
        }
      }
      .onRefreshing(() => this.reload())
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
