import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import {
  AmbientGlowBackdrop,
  DSChip,
  DSColor,
  DSIcon,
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

  private bookCoverUrl(width: number): string {
    if (!this.book) {
      return '';
    }
    return APIClient.getInstance().coverURL(this.book.cover_url, this.book.library_id, this.book.id, width);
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

  private playBookmark(bm: BookmarkItem): void {
    const idx = this.chapters.findIndex((c: Chapter) => c.id === bm.chapter_id);
    if (idx >= 0) {
      this.playAt(idx, bm.position);
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      // 1:1 对齐 iOS AmbientGlowBackdrop 沉浸式封面模糊光晕
      AmbientGlowBackdrop({ url: this.bookCoverUrl(400), glowHeight: 380 })

      Column() {
        // 透明悬浮导航栏（左侧返回 + 右侧加入书单/收藏双矢量按钮）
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

          Row({ space: 10 }) {
            Row() {
              DSIcon({ icon: $r('app.media.ic_plus'), iconSize: 18, tint: DSColor.TEXT_PRIMARY })
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#1EFFFFFF')
            .borderRadius(18)
            .onClick(() => { this.showAddPlaylist = true; })

            Row() {
              DSIcon({
                icon: this.isFav ? $r('app.media.ic_heart_fill') : $r('app.media.ic_heart'),
                iconSize: 18,
                tint: this.isFav ? DSColor.ACCENT : DSColor.TEXT_PRIMARY
              })
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .backgroundColor('#1EFFFFFF')
            .borderRadius(18)
            .onClick(() => this.toggleFavorite())
          }
          .padding({ right: 8 })
        }
        .width('100%')
        .padding({ left: 6, right: 8, top: DSSpace.STATUS_BAR })

        if (this.loading) {
          Column() {
            LoadingProgress().width(32).height(32).color(DSColor.ACCENT)
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.book) {
          Scroll(this.scroller) {
            Column({ space: 18 }) {
              // 悬浮无框大封面头部（184vp + 深邃阴影）
              Column({ space: 12 }) {
                CoverView({
                  url: this.bookCoverUrl(600),
                  corner: DSRadius.COVER_LG,
                  coverSize: 184
                })
                  .shadow({ radius: 26, color: '#99000000', offsetY: 14 })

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
                  Scroll() {
                    Row({ space: 6 }) {
                      ForEach(this.book.tags.split(/[,，]/).map((s: string) => s.trim()).filter((s: string) => s.length > 0).slice(0, 6), (t: string) => {
                        DSTag({ title: t })
                      }, (t: string) => t)
                    }
                  }
                  .scrollable(ScrollDirection.Horizontal)
                  .scrollBar(BarState.Off)
                }

                // 48vp 等高双操作栏（带矢量图标）
                Row({ space: DSSpace.MD }) {
                  Column() {
                    DSPrimaryButton({
                      title: this.playingBookId === this.book.id && this.isPlaying ? '正在播放' : `继续播放 · 第 ${this.resumeIndex() + 1} 章`,
                      icon: this.playingBookId === this.book.id && this.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play'),
                      isDisabled: this.chapters.length === 0,
                      onTap: () => {
                        const idx = this.resumeIndex();
                        const pos = (this.progress?.chapter_id === this.chapters[idx]?.id) ? this.progress?.position : 0;
                        this.playAt(idx, pos);
                      }
                    })
                  }.layoutWeight(1)

                  DSSecondaryButton({
                    title: '书单',
                    icon: $r('app.media.ic_plus'),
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
                    .lineHeight(21)
                    .fontColor(DSColor.TEXT_SECONDARY)
                    .maxLines(this.expanded ? 30 : 3)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(this.expanded ? '收起简介' : '展开全部')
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

              // 本书书签卡（1:1 对齐 iOS bookmarksCard）
              if (this.bookmarks.length > 0) {
                Column({ space: 8 }) {
                  Row({ space: 6 }) {
                    DSIcon({ icon: $r('app.media.ic_bookmark_fill'), iconSize: 15, tint: DSColor.ACCENT })
                    Text(`本书书签 (${this.bookmarks.length})`)
                      .fontSize(15)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(DSColor.TEXT_PRIMARY)
                  }
                  .width('100%')
                  .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

                  Column() {
                    ForEach(this.bookmarks.slice(0, 5), (bm: BookmarkItem, idx: number) => {
                      Column() {
                        Row({ space: 10 }) {
                          Column({ space: 2 }) {
                            Text(bm.chapter_title ?? '章节')
                              .fontSize(14)
                              .fontWeight(FontWeight.Medium)
                              .fontColor(DSColor.TEXT_PRIMARY)
                              .maxLines(1)
                              .textOverflow({ overflow: TextOverflow.Ellipsis })
                            Text(`${formatTime(bm.position)}${bm.note && bm.note.length > 0 ? ' · ' + bm.note : ''}`)
                              .fontSize(12)
                              .fontColor(DSColor.ACCENT)
                              .maxLines(1)
                          }
                          .alignItems(HorizontalAlign.Start)
                          .layoutWeight(1)

                          DSIcon({ icon: $r('app.media.ic_play'), iconSize: 14, tint: DSColor.ACCENT })
                        }
                        .padding({ left: 14, right: 14, top: 11, bottom: 11 })
                        .onClick(() => this.playBookmark(bm))

                        if (idx < Math.min(5, this.bookmarks.length) - 1) {
                          HairlineDivider({ leading: 14 })
                        }
                      }
                    }, (bm: BookmarkItem) => bm.id)
                  }
                  .backgroundColor(DSColor.SURFACE)
                  .borderRadius(DSRadius.CARD)
                  .border({ width: 0.75, color: DSColor.STROKE })
                  .margin({ left: DSSpace.PAGE, right: DSSpace.PAGE })
                }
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
                    Text(`章节 (${this.chapters.length})`)
                      .fontSize(18)
                      .fontWeight(FontWeight.Bold)
                      .fontColor(DSColor.TEXT_PRIMARY)
                  }
                  Blank()
                  if (this.chapters.length > 0) {
                    DSChip({
                      title: '定位当前',
                      active: false,
                      onTap: () => {
                        const target = this.resumeIndex();
                        const groups = this.currentGroups();
                        for (let gi = 0; gi < groups.length; gi++) {
                          if (groups[gi].indexOf(target) >= 0) {
                            this.group = gi;
                            break;
                          }
                        }
                      }
                    })
                  }
                  DSChip({
                    title: this.ascending ? '正序' : '倒序',
                    active: false,
                    onTap: () => { this.ascending = !this.ascending; }
                  })
                }
                .width('100%')
                .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

                if (this.currentGroups().length > 1) {
                  Scroll() {
                    Row({ space: 8 }) {
                      ForEach(this.currentGroups(), (grp: number[], gIdx: number) => {
                        DSChip({
                          title: `${gIdx * this.groupSize + 1}-${gIdx * this.groupSize + grp.length}`,
                          active: this.group === gIdx,
                          onTap: () => { this.group = gIdx; }
                        })
                      }, (_grp: number[], gIdx: number) => `grp_${gIdx}`)
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
                  }
                  .scrollable(ScrollDirection.Horizontal)
                  .scrollBar(BarState.Off)
                  .width('100%')
                }

                // 章节通透列表（无框 + 细腻左缩进分割线）
                Column() {
                  ForEach(this.visibleIndices(), (idx: number, pos: number) => {
                    Column() {
                      Row({ space: 10 }) {
                        if (this.playingBookId === this.bookId && this.playingIndex === idx) {
                          DSIcon({ icon: $r('app.media.ic_waveform'), iconSize: 14, tint: DSColor.ACCENT })
                        } else {
                          Text(`${idx + 1}`)
                            .fontSize(12)
                            .fontColor(DSColor.TEXT_SECONDARY)
                            .width(26)
                            .textAlign(TextAlign.Center)
                        }

                        Text(chapterDisplayTitle(this.chapters[idx], idx))
                          .fontSize(15)
                          .fontWeight(this.playingBookId === this.bookId && this.playingIndex === idx ? FontWeight.Bold : FontWeight.Normal)
                          .fontColor(this.playingBookId === this.bookId && this.playingIndex === idx ? DSColor.ACCENT : DSColor.TEXT_PRIMARY)
                          .maxLines(1)
                          .textOverflow({ overflow: TextOverflow.Ellipsis })
                          .layoutWeight(1)

                        if ((this.chapters[idx].duration ?? 0) > 0) {
                          Text(formatTime(this.chapters[idx].duration ?? 0))
                            .fontSize(12)
                            .fontColor(DSColor.TEXT_SECONDARY)
                        }
                      }
                      .width('100%')
                      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 13, bottom: 13 })
                      .onClick(() => this.playAt(idx))

                      if (pos < this.visibleIndices().length - 1) {
                        HairlineDivider({ leading: 52 })
                      }
                    }
                  }, (idx: number) => `ch_${idx}`)
                }
                .width('100%')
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

      if (this.showAddPlaylist && this.book) {
        AddToPlaylistSheet({
          bookId: this.book.id,
          onClose: () => { this.showAddPlaylist = false; }
        })
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
