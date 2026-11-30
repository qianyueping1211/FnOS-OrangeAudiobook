import { APIClient } from '../core/APIClient';
import { DSColor, DSRadius, DSSpace, DSSearchField, DSTag, HairlineDivider, OrangeSegmentedControl } from '../core/DesignSystem';
import { BookRow, CoverView } from '../components/CommonViews';
import { Book, OnlineBookItem, creditDedup } from '../model/Models';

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

  @StorageLink('set_online_books') onlineEnabled: boolean = true;
  @State @Watch('runSearch') query: string = '';
  @State @Watch('runSearch') mode: number = 0; // 0 全部 / 1 书架 / 2 在线
  @State private local: Book[] = [];
  @State private online: OnlineBookItem[] = [];
  @State private busy: boolean = false;
  private timerId: number = -1;

  runSearch(): void {
    if (this.timerId >= 0) {
      clearTimeout(this.timerId);
    }
    const q = this.query.trim();
    if (q.length === 0) {
      this.local = [];
      this.online = [];
      return;
    }
    this.timerId = setTimeout(() => {
      this.executeSearch(q);
    }, 300);
  }

  private async executeSearch(q: string): Promise<void> {
    this.busy = true;
    const api = APIClient.getInstance();
    if (!this.onlineEnabled || this.mode !== 2) {
      const books = await api.fetch<Book[]>('/api/books', { 'search': q });
      if (books) {
        const kw = q.toLowerCase();
        this.local = books.filter((b: Book) => b.library_type !== 'source' && (b.title ?? '').toLowerCase().includes(kw));
      }
    }
    if (this.onlineEnabled && this.mode !== 1) {
      const src = await api.fetch<SourcesResp>('/api/scraper/sources');
      const ids = (src?.sources ?? []).filter((s: BookSource) => s.book_source === true).map((s: BookSource) => s.id);
      const found: OnlineBookItem[] = [];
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
            if ((it.title ?? '').toLowerCase().includes(q.toLowerCase())) {
              it.source_id = ids[i];
              found.push(it);
            }
          }
        } catch (_) {
        }
      }
      this.online = found;
    }
    this.busy = false;
  }

  private async openOnline(item: OnlineBookItem): Promise<void> {
    if (!item.source_id) {
      return;
    }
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
    }
  }

  build() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Column() {
          DSSearchField({ placeholder: '搜索书名、作者、演播者', text: $query })
        }.layoutWeight(1)
        Text('取消')
          .fontSize(15)
          .fontColor(DSColor.TEXT_SECONDARY)
          .padding({ left: 6, right: 6 })
          .onClick(() => this.onBack())
      }
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8 })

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

      Scroll() {
        Column({ space: 12 }) {
          if (this.busy) {
            LoadingProgress().width(28).height(28).color(DSColor.ACCENT).margin({ top: 20 })
          }

          if ((!this.onlineEnabled || this.mode !== 2) && this.local.length > 0) {
            Text(`本地书架 · ${this.local.length}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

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

          if (this.onlineEnabled && this.mode !== 1 && this.online.length > 0) {
            Text(`在线书源 · ${this.online.length}`)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 6 })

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
                    Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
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
        .padding({ bottom: 110 })
      }
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
