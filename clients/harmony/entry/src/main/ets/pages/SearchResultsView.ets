import { APIClient } from '../core/APIClient';
import {
  DSChip,
  DSColor,
  DSRadius,
  DSSpace,
  DSSearchField,
  DSTag,
  HairlineDivider,
  OrangeSegmentedControl
} from '../core/DesignSystem';
import { BookRow, CoverView } from '../components/CommonViews';
import { Book, LibraryInfo, OnlineBookItem, creditDedup } from '../model/Models';

interface BookSource {
  id: string;
  book_source?: boolean;
}

interface SourcesResp {
  sources?: BookSource[];
}

interface OnlineSearchResp {
  items?: OnlineBookItem[];
}

interface ImportResp {
  book_id?: string;
}

interface OnlineSearchReq {
  source: string;
  query: string;
  page: number;
  page_size: number;
}

interface ImportBookIdObj {
  id: string;
}

interface ImportBookReq {
  source: string;
  book: ImportBookIdObj;
}

@Component
export struct SearchResultsView {
  onBack: () => void = () => {};
  onOpenBook: (bookId: string) => void = () => {};
  @Prop initialQuery: string = '';

  @StorageLink('set_online_books') onlineEnabled: boolean = true;
  @State @Watch('scheduleSearch') query: string = '';
  @State @Watch('triggerNow') mode: number = 0; // 0 全部 / 1 书架 / 2 在线
  @State @Watch('triggerNow') selectedLibId: string = '';
  @State private libs: LibraryInfo[] = [];
  @State private local: Book[] = [];
  @State private online: OnlineBookItem[] = [];
  @State private busy: boolean = false;
  @State private searched: boolean = false;
  @State private openingId: string = '';
  @State private onlineError: string = '';
  private timerId: number = -1;

  aboutToAppear(): void {
    this.loadFilters();
    if (this.initialQuery.trim().length > 0) {
      this.query = this.initialQuery.trim();
      this.triggerNow();
    }
  }

  private async loadFilters(): Promise<void> {
    const res = await APIClient.getInstance().fetch<LibraryInfo[]>('/api/libraries');
    if (res) {
      this.libs = res.filter((l: LibraryInfo) => l.library_type !== 'source');
    }
  }

  scheduleSearch(): void {
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
    }
    const q = this.query.trim();
    if (q.length === 0) {
      this.local = [];
      this.online = [];
      this.searched = false;
      return;
    }
    this.timerId = setTimeout(() => {
      this.executeSearch(q);
    }, 350);
  }

  triggerNow(): void {
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
    }
    const q = this.query.trim();
    if (q.length > 0) {
      this.executeSearch(q);
    }
  }

  private async executeSearch(q: string): Promise<void> {
    this.busy = true;
    this.onlineError = '';
    const api = APIClient.getInstance();

    if (!this.onlineEnabled || this.mode !== 2) {
      const qs: Record<string, string> = { 'search': q };
      if (this.selectedLibId.length > 0) {
        qs['library_id'] = this.selectedLibId;
      }
      const books = await api.fetch<Book[]>('/api/books', qs);
      if (books) {
        const kw = q.toLowerCase();
        this.local = books.filter((b: Book) =>
          b.library_type !== 'source' &&
          ((b.title ?? '').toLowerCase().includes(kw) ||
            (b.author ?? '').toLowerCase().includes(kw) ||
            (b.narrator ?? '').toLowerCase().includes(kw))
        );
      } else {
        this.local = [];
      }
    }

    if (this.onlineEnabled && this.mode !== 1) {
      const src = await api.fetch<SourcesResp>('/api/scraper/sources');
      const ids = (src?.sources ?? []).filter((s: BookSource) => s.book_source === true).map((s: BookSource) => s.id);
      const found: OnlineBookItem[] = [];
      const seen = new Set<string>();
      for (let i = 0; i < ids.length; i++) {
        try {
          const searchReq: OnlineSearchReq = {
            source: ids[i],
            query: q,
            page: 1,
            page_size: 20
          };
          const r = await api.post<OnlineSearchResp>('/api/v1/scraper/search', searchReq);
          const items = r.items ?? [];
          for (let j = 0; j < items.length; j++) {
            const it = items[j];
            const key = `${ids[i]}_${it.id}`;
            if ((it.title ?? '').toLowerCase().includes(q.toLowerCase()) && !seen.has(key)) {
              seen.add(key);
              it.source_id = ids[i];
              found.push(it);
            }
          }
        } catch (_) {
          this.onlineError = '部分在线书源检索失败';
        }
      }
      this.online = found;
    }

    this.searched = true;
    this.busy = false;
  }

  private async openOnline(item: OnlineBookItem): Promise<void> {
    if (!item.source_id || this.openingId.length > 0) {
      return;
    }
    this.openingId = item.id;
    try {
      const bookObj: ImportBookIdObj = { id: item.id };
      const req: ImportBookReq = {
        source: item.source_id,
        book: bookObj
      };
      const r = await APIClient.getInstance().post<ImportResp>('/api/v1/scraper/books', req);
      if (r.book_id) {
        this.onOpenBook(r.book_id);
      }
    } catch (_) {
      this.onlineError = '打开在线书籍失败';
    } finally {
      this.openingId = '';
    }
  }

  build() {
    Column({ space: 12 }) {
      // 顶部搜索条（带明确的「搜索」按钮 + 键盘搜索键触发）
      Row({ space: 8 }) {
        Column() {
          DSSearchField({
            placeholder: '搜索书名、作者、演播者',
            text: $query,
            showSearchButton: true,
            onSubmit: () => this.triggerNow()
          })
        }.layoutWeight(1)
        Text('取消')
          .fontSize(15)
          .fontColor(DSColor.TEXT_SECONDARY)
          .padding({ left: 6, right: 4 })
          .onClick(() => this.onBack())
      }
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: DSSpace.STATUS_BAR + 6 })

      if (this.onlineEnabled) {
        Column() {
          OrangeSegmentedControl({
            titles: [
              '全部',
              this.local.length > 0 ? `书架 (${this.local.length})` : '书架',
              this.online.length > 0 ? `在线 (${this.online.length})` : '在线'
            ],
            selection: $mode
          })
        }
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
      }

      // 媒体库筛选胶囊
      if ((!this.onlineEnabled || this.mode !== 2) && this.libs.length > 0) {
        Scroll() {
          Row({ space: DSSpace.SM }) {
            DSChip({
              title: '全部书库',
              active: this.selectedLibId.length === 0,
              onTap: () => { this.selectedLibId = ''; }
            })
            ForEach(this.libs, (l: LibraryInfo) => {
              DSChip({
                title: l.name,
                active: this.selectedLibId === l.id,
                onTap: () => { this.selectedLibId = l.id; }
              })
            }, (l: LibraryInfo) => l.id)
          }
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
        }
        .scrollable(ScrollDirection.Horizontal)
        .scrollBar(BarState.Off)
        .width('100%')
      }

      Scroll() {
        Column({ space: 12 }) {
          if (this.query.trim().length === 0) {
            Text('输入书名、作者或演播者后，点击「搜索」或键盘搜索键')
              .fontSize(13)
              .fontColor(DSColor.TEXT_SECONDARY)
              .margin({ top: 48 })
          }

          if (this.busy) {
            Row({ space: 8 }) {
              LoadingProgress().width(24).height(24).color(DSColor.ACCENT)
              Text('正在搜索…').fontSize(13).fontColor(DSColor.TEXT_SECONDARY)
            }
            .margin({ top: 18 })
          }

          if (this.searched && !this.busy && (!this.onlineEnabled || this.mode !== 2)) {
            Text(`本地书架 · ${this.local.length}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

            if (this.local.length === 0) {
              Text('本地书架没有匹配结果')
                .fontSize(13)
                .fontColor(DSColor.TEXT_SECONDARY)
                .padding({ top: 8, bottom: 8 })
            } else {
              Column() {
                ForEach(this.local, (b: Book, idx: number) => {
                  Column() {
                    Row() {
                      BookRow({ book: b }).layoutWeight(1)
                      Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                    .onClick(() => this.onOpenBook(b.id))
                    if (idx < this.local.length - 1) {
                      HairlineDivider({ leading: 84 })
                    }
                  }
                }, (b: Book) => b.id)
              }
            }
          }

          if (this.searched && !this.busy && this.onlineEnabled && this.mode !== 1) {
            Text(`在线书源 · ${this.online.length}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 6 })

            if (this.online.length === 0) {
              Text(this.onlineError.length > 0 ? this.onlineError : '没有找到在线书源结果')
                .fontSize(13)
                .fontColor(DSColor.TEXT_SECONDARY)
                .padding({ top: 8, bottom: 8 })
            } else {
              Column() {
                ForEach(this.online, (item: OnlineBookItem, idx: number) => {
                  Column() {
                    Row({ space: 12 }) {
                      CoverView({ url: item.cover_url ?? '', corner: DSRadius.COVER_SM, coverSize: 56 })
                      Column({ space: 4 }) {
                        Text(item.title ?? '未命名')
                          .fontSize(15)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(DSColor.TEXT_PRIMARY)
                          .maxLines(2)
                        Row({ space: 6 }) {
                          DSTag({ title: '在线' })
                          if (creditDedup(item.author, item.narrator).length > 0) {
                            Text(creditDedup(item.author, item.narrator))
                              .fontSize(12)
                              .fontColor(DSColor.TEXT_SECONDARY)
                              .maxLines(1)
                              .layoutWeight(1)
                          }
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)
                      if (this.openingId === item.id) {
                        LoadingProgress().width(20).height(20).color(DSColor.ACCENT)
                      } else {
                        Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
                      }
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                    .onClick(() => this.openOnline(item))
                    if (idx < this.online.length - 1) {
                      HairlineDivider({ leading: 84 })
                    }
                  }
                }, (item: OnlineBookItem) => `${item.source_id}_${item.id}`)
              }
            }
          }
        }
        .padding({ bottom: 110 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
