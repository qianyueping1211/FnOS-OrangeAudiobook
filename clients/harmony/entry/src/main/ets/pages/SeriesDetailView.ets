import { APIClient } from '../core/APIClient';
import { AmbientGlowBackdrop, DSColor, DSIcon, DSRadius, DSSpace, HairlineDivider } from '../core/DesignSystem';
import { BookRow, CoverView } from '../components/CommonViews';
import { Book, Series } from '../model/Models';

@Component
export struct SeriesDetailView {
  @Prop seriesId: string = '';
  onBack: () => void = () => {};
  onOpenBook: (bookId: string) => void = () => {};

  @State private series: Series | null = null;
  @State private loading: boolean = true;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    this.loading = true;
    this.series = await APIClient.getInstance().fetch<Series>(`/api/v1/series/${this.seriesId}`);
    this.loading = false;
  }

  private coverUrl(): string {
    if (!this.series) {
      return '';
    }
    const api = APIClient.getInstance();
    if (this.series.cover_url && this.series.cover_url.length > 0) {
      return api.coverURL(this.series.cover_url, this.series.library_id, this.series.id, 600);
    }
    if (this.series.books && this.series.books.length > 0) {
      const b = this.series.books[0];
      return api.coverURL(b.cover_url, b.library_id, b.id, 600);
    }
    return '';
  }

  build() {
    Stack({ alignContent: Alignment.Top }) {
      AmbientGlowBackdrop({ url: this.coverUrl(), glowHeight: 360 })

      Column() {
        Row() {
          Row({ space: 4 }) {
            DSIcon({ icon: $r('app.media.ic_chevron_left'), iconSize: 18, tint: DSColor.ACCENT })
            Text('返回')
              .fontSize(16)
              .fontColor(DSColor.ACCENT)
          }
          .padding({ left: 8, right: 12, top: 8, bottom: 8 })
          .onClick(() => this.onBack())
          Blank()
        }
        .width('100%')
        .padding({ left: 6, right: 12, top: DSSpace.STATUS_BAR })

        if (this.loading) {
          Column() {
            LoadingProgress().width(32).height(32).color(DSColor.ACCENT)
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.series) {
          Scroll() {
            Column({ space: 20 }) {
              Column({ space: 12 }) {
                CoverView({
                  url: this.coverUrl(),
                  corner: DSRadius.COVER_LG,
                  coverSize: 180
                })
                  .shadow({ radius: 24, color: '#88000000', offsetY: 12 })

                Text(this.series.title ?? this.series.name ?? '未命名系列')
                  .fontSize(22)
                  .fontWeight(FontWeight.Bold)
                  .fontColor(DSColor.TEXT_PRIMARY)
                  .textAlign(TextAlign.Center)

                Text(`${this.series.author ? this.series.author + ' · ' : ''}共 ${this.series.books ? this.series.books.length : 0} 部`)
                  .fontSize(12)
                  .fontColor(DSColor.TEXT_SECONDARY)
              }
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 6 })
              .width('100%')

              if (this.series.books && this.series.books.length > 0) {
                Column() {
                  ForEach(this.series.books, (b: Book, idx: number) => {
                    Column() {
                      Row({ space: 10 }) {
                        BookRow({ book: b }).layoutWeight(1)
                        DSIcon({ icon: $r('app.media.ic_chevron_right'), iconSize: 14, tint: '#66FFFFFF' })
                      }
                      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                      .onClick(() => this.onOpenBook(b.id))

                      if (idx < (this.series?.books?.length ?? 1) - 1) {
                        HairlineDivider({ leading: 84 })
                      }
                    }
                  }, (b: Book) => b.id)
                }
                .width('100%')
              } else {
                Text('该系列下暂无书籍')
                  .fontSize(14)
                  .fontColor(DSColor.TEXT_SECONDARY)
                  .padding({ top: 32 })
              }
            }
            .padding({ bottom: 120 })
            .width('100%')
          }
          .scrollBar(BarState.Off)
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
