import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import {
  DSChip,
  DSColor,
  DSPrimaryButton,
  DSRadius,
  DSSecondaryButton,
  DSSpace,
  DSTag,
  HairlineDivider,
  OrangeSegmentedControl
} from '../core/DesignSystem';
import { PlayerManager } from '../core/PlayerManager';
import { CoverView } from '../components/CommonViews';
import { AddToPlaylistSheet } from './PlaylistsView';
import {
  Book,
  BookmarkItem,
  Chapter,
  PageResponse,
  RecentItem,
  bookDisplayTitle,
  bookIsFavorite,
  chapterDisplayTitle,
  creditDedup,
  formatTime
} from '../model/Models';

@Component
export struct BookDetailView {
  @Prop bookId: string = '';
  onBack: () => void = () => {};

  @StorageLink('pl_book_id') playingBookId: string = '';
  @StorageLink('pl_index') playingIndex: number = 0;
  @StorageLink('pl_playing') isPlaying: boolean = false;

  @State private book: Book | null = null;
  @State private chapters: Chapter[] = [];
  @State private progress: RecentItem | null = null;
  @State private bookmarks: BookmarkItem[] = [];
  @State private loading: boolean = true;
  @State private expanded: boolean = false;
  @State private tab: number = 0; // 0 正文 / 1 番外
  @State private group: number = 0;
  @State private ascending: boolean = true;
  @State private isFav: boolean = false;
  @State private showAddPlaylist: boolean = false;

  private readonly groupSize: number = 50;
  private scroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const api = APIClient.getInstance();
    const res = await Promise.all([
      api.fetch<Book>(`/api/books/${this.bookId}`),
      api.fetch<Chapter[]>(`/api/books/${this.bookId}/chapters`),
      api.fetch<RecentItem>(`/api/progress/${this.bookId}`),
      api.fetch<PageResponse<BookmarkItem>>(`/api/bookmarks/books/${this.bookId}`, { 'page_size': '100' })
    ]);
    this.book = res[0];
    this.isFav = res[0] ? bookIsFavorite(res[0]) : false;
    if (res[1]) {
      res[1].sort((a: Chapter, b: Chapter) => (a.chapter_index ?? 0) - (b.chapter_index ?? 0));
      this.chapters = res[1];
    }
    this.progress = res[2];
    this.bookmarks = res[3] ? res[3].items : [];
    this.loading = false;
  }

  private mainIndices(): number[] {
    const arr: number[] = [];
    for (let i = 0; i < this.chapters.length; i++) {
      if (this.chapters[i].is_extra !== 1) {
        arr.push(i);
      }
    }
    return arr;
  }

  private extraIndices(): number[] {
    const arr: number[] = [];
    for (let i = 0; i < this.chapters.length; i++) {
      if (this.chapters[i].is_extra === 1) {
        arr.push(i);
      }
    }
    return arr;
  }

  private currentGroups(): number[][] {
    const extras = this.extraIndices();
    const base = (this.tab === 1 && extras.length > 0) ? extras : this.mainIndices();
    const groups: number[][] = [];
    for (let i = 0; i < base.length; i += this.groupSize) {
      groups.push(base.slice(i, i + this.groupSize));
    }
    return groups;
  }

  private visibleIndices(): number[] {
    const g = this.currentGroups();
    if (this.group < 0 || this.group >= g.length) {
      return [];
    }
    const list = g[this.group].slice();
    return this.ascending ? list : list.reverse();
  }

  private resumeIndex(): number {
    if (this.playingBookId === this.bookId) {
      return this.playingIndex;
    }
    if (this.progress?.chapter_id) {
      const i = this.chapters.findIndex((c: Chapter) => c.id === this.progress?.chapter_id);
      if (i >= 0) {
        return i;
      }
    }
    return 0;
  }

  private toggleFavorite(): void {
    if (!this.book) {
      return;
    }
    this.isFav = !this.isFav;
    const method = this.isFav ? http.RequestMethod.POST : http.RequestMethod.DELETE;
    APIClient.getInstance().raw(method, `/api/favorites/${this.book.id}`).catch(() => {});
  }

  private playAt(idx: number, pos?: number): void {
    if (!this.book) {
      return;
    }
    PlayerManager.getInstance().start(this.book, this.chapters, idx, pos).catch(() => {});
    AppStorage.setOrCreate('pl_show_full', true);
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
      // 顶部导航栏
      Row() {
        Text('‹ 返回')
          .fontSize(16)
          .fontColor(DSColor.ACCENT)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .onClick(() => this.onBack())
        Blank()
        Text(this.isFav ? '♥' : '♡')
          .fontSize(22)
          .fontColor(this.isFav ? DSColor.ACCENT : DSColor.TEXT_PRIMARY)
          .padding(10)
          .onClick(() => this.toggleFavorite())
      }
      .width('100%')
      .padding({ left: 6, right: 8, top: 4 })

      if (this.loading) {
        Column() {
          LoadingProgress().width(32).height(32).color(DSColor.ACCENT)
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.book) {
        Scroll(this.scroller) {
          Column({ space: 18 }) {
            // 悬浮无框大封面头部
            Column({ space: 12 }) {
              CoverView({
                url: APIClient.getInstance().coverURL(this.book.cover_url, this.book.library_id, this.book.id, 600),
                corner: DSRadius.COVER_LG,
                coverSize: 180
              })
                .shadow({ radius: 24, color: '#88000000', offsetY: 12 })

              Text(bookDisplayTitle(this.book))
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor(DSColor.TEXT_PRIMARY)
                .textAlign(TextAlign.Center)

              Text(`${creditDedup(this.book.author, this.book.narrator)} · ${this.chapters.length} 章`)
                .fontSize(12)
                .fontColor(DSColor.TEXT_SECONDARY)

              // 标签
              if (this.book.tags && this.book.tags.length > 0) {
                Row({ space: 6 }) {
                  ForEach(this.book.tags.split(/[,，]/).map((s: string) => s.trim()).filter((s: string) => s.length > 0).slice(0, 4), (t: string) => {
                    DSTag({ title: t })
                  }, (t: string) => t)
                }
              }

              // 48vp 等高双操作栏
              Row({ space: DSSpace.MD }) {
                Column() {
                  DSPrimaryButton({
                    title: this.playingBookId === this.book.id && this.isPlaying ? '正在播放' : `继续播放 · 第 ${this.resumeIndex() + 1} 章`,
                    isDisabled: this.chapters.length === 0,
                    onTap: () => {
                      const idx = this.resumeIndex();
                      const pos = (this.progress?.chapter_id === this.chapters[idx]?.id) ? this.progress?.position : 0;
                      this.playAt(idx, pos);
                    }
                  })
                }.layoutWeight(1)

                DSSecondaryButton({
                  title: '＋ 书单',
                  onTap: () => { this.showAddPlaylist = true; }
                })
              }
              .width('100%')
              .margin({ top: 4 })
            }
            .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8 })
            .width('100%')

            // 简介卡
            if (this.book.description && this.book.description.length > 0) {
              Column({ space: 6 }) {
                Text(this.book.description)
                  .fontSize(14)
                  .fontColor(DSColor.TEXT_SECONDARY)
                  .maxLines(this.expanded ? 30 : 3)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                Text(this.expanded ? '收起简介' : '展开全部 ›')
                  .fontSize(12)
                  .fontWeight(FontWeight.Medium)
                  .fontColor(DSColor.ACCENT)
                  .onClick(() => { this.expanded = !this.expanded; })
              }
              .alignItems(HorizontalAlign.Start)
              .width('100%')
              .padding(14)
              .backgroundColor(DSColor.SURFACE)
              .borderRadius(DSRadius.CARD)
              .border({ width: 0.75, color: DSColor.STROKE })
              .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
            }

            // 章节控制区（正文/番外 + 50 章分组 + 定位当前）
            Column({ space: 12 }) {
              Row({ space: 8 }) {
                if (this.extraIndices().length > 0) {
                  Column() {
                    OrangeSegmentedControl({
                      titles: [`正文 (${this.mainIndices().length})`, `番外 (${this.extraIndices().length})`],
                      selection: $tab
                    })
                  }.width(190)
                } else {
                  Text(`章节列表（${this.chapters.length}）`)
                    .fontSize(16)
                    .fontWeight(FontWeight.Bold)
                    .fontColor(DSColor.TEXT_PRIMARY)
                }
                Blank()
                DSChip({
                  title: '定位当前',
                  active: false,
                  onTap: () => {
                    const target = this.resumeIndex();
                    const grps = this.currentGroups();
                    for (let gi = 0; gi < grps.length; gi++) {
                      if (grps[gi].includes(target)) {
                        this.group = gi;
                        break;
                      }
                    }
                  }
                })
                DSChip({
                  title: this.ascending ? '正序 ↓' : '倒序 ↑',
                  active: false,
                  onTap: () => { this.ascending = !this.ascending; }
                })
              }
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

              if (this.currentGroups().length > 1) {
                Scroll() {
                  Row({ space: DSSpace.SM }) {
                    ForEach(this.currentGroups(), (grp: number[], gi: number) => {
                      DSChip({
                        title: `${gi * this.groupSize + 1}-${gi * this.groupSize + grp.length}`,
                        active: this.group === gi,
                        onTap: () => { this.group = gi; }
                      })
                    }, (_grp: number[], gi: number) => `grp_${gi}`)
                  }
                  .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
                }
                .scrollable(ScrollDirection.Horizontal)
                .scrollBar(BarState.Off)
                .width('100%')
              }

              // 无框通透章节列表
              Column() {
                ForEach(this.visibleIndices(), (idx: number, pos: number) => {
                  Column() {
                    Row({ space: 10 }) {
                      Column({ space: 4 }) {
                        Text(chapterDisplayTitle(this.chapters[idx], idx + 1))
                          .fontSize(15)
                          .fontWeight(this.playingBookId === this.bookId && this.playingIndex === idx ? FontWeight.Bold : FontWeight.Normal)
                          .fontColor(this.playingBookId === this.bookId && this.playingIndex === idx ? DSColor.ACCENT : DSColor.TEXT_PRIMARY)
                          .maxLines(2)
                        Row({ space: 8 }) {
                          if ((this.chapters[idx].duration ?? 0) > 0) {
                            Text(formatTime(this.chapters[idx].duration ?? 0))
                              .fontSize(12)
                              .fontColor(DSColor.TEXT_SECONDARY)
                          }
                          if ((this.chapters[idx].progress_position ?? 0) > 5 && (this.chapters[idx].duration ?? 0) > 0) {
                            Text(`已听 ${Math.min(100, Math.floor(((this.chapters[idx].progress_position ?? 0) / (this.chapters[idx].duration ?? 1)) * 100))}%`)
                              .fontSize(11)
                              .fontColor(DSColor.ACCENT)
                          }
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      if (this.playingBookId === this.bookId && this.playingIndex === idx) {
                        Text('ılıl')
                          .fontSize(13)
                          .fontColor(DSColor.ACCENT)
                      }
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 12, bottom: 12 })
                    .backgroundColor(this.playingBookId === this.bookId && this.playingIndex === idx ? DSColor.ACCENT_SOFT : Color.Transparent)
                    .onClick(() => this.playAt(idx, 0))

                    if (pos < this.visibleIndices().length - 1) {
                      HairlineDivider({ leading: DSSpace.PAGE })
                    }
                  }
                }, (idx: number) => `ch_${idx}`)
              }
              .width('100%')
            }
          }
          .padding({ bottom: 110 })
        }
        .layoutWeight(1)
        .scrollBar(BarState.Off)
      }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(DSColor.CANVAS)

      if (this.showAddPlaylist) {
        AddToPlaylistSheet({
          bookId: this.bookId,
          onClose: () => { this.showAddPlaylist = false; }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
