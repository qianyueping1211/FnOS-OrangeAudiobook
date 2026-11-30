import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import { DSColor, DSPrimaryButton, DSRadius, DSSpace, DSTextField, HairlineDivider } from '../core/DesignSystem';
import { BookRow, PlaylistCollageCover } from '../components/CommonViews';
import { Playlist, PlaylistItem, playlistCount, playlistEntries } from '../model/Models';

interface CreatePlaylistBody {
  title: string;
  book_ids: string[];
}

@Component
export struct PlaylistsView {
  onOpenPlaylist: (playlistId: string) => void = () => {};

  @State private lists: Playlist[] = [];
  @State private showCreate: boolean = false;
  @State private newTitle: string = '';
  @State private refreshing: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const res = await APIClient.getInstance().fetch<Playlist[]>('/api/playlists');
    if (res) {
      this.lists = res;
    }
    this.refreshing = false;
  }

  private async createPlaylist(): Promise<void> {
    const t = this.newTitle.trim();
    if (t.length === 0) {
      return;
    }
    try {
      const payload: CreatePlaylistBody = {
        title: t,
        book_ids: []
      };
      await APIClient.getInstance().raw(http.RequestMethod.POST, '/api/playlists', undefined, payload);
      this.newTitle = '';
      this.showCreate = false;
      await this.load();
    } catch (_) {
    }
  }

  private coverUrls(p: Playlist): string[] {
    const api = APIClient.getInstance();
    const books = p.books ?? [];
    const urls: string[] = [];
    for (let i = 0; i < Math.min(4, books.length); i++) {
      const u = api.coverURL(books[i].cover_url, books[i].library_id, books[i].id, 300);
      if (u.length > 0) {
        urls.push(u);
      }
    }
    return urls;
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      Column() {
        Row() {
          Text('书单')
            .fontSize(28)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_PRIMARY)
          Blank()
          Text('＋')
            .fontSize(22)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.ACCENT)
            .width(40)
            .height(40)
            .textAlign(TextAlign.Center)
            .onClick(() => { this.showCreate = true; })
        }
        .width('100%')
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 8 })

        Refresh({ refreshing: $$this.refreshing }) {
          Grid() {
            ForEach(this.lists, (p: Playlist) => {
              GridItem() {
                Column({ space: 8 }) {
                  PlaylistCollageCover({
                    urls: this.coverUrls(p),
                    coverSize: 162,
                    corner: DSRadius.COVER_MD
                  })
                  Column({ space: 2 }) {
                    Text(p.title)
                      .fontSize(15)
                      .fontWeight(FontWeight.Medium)
                      .fontColor(DSColor.TEXT_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(p.description && p.description.length > 0 ? p.description : `${playlistCount(p)} 部有声书`)
                      .fontSize(12)
                      .fontColor(DSColor.TEXT_SECONDARY)
                      .maxLines(1)
                  }
                  .alignItems(HorizontalAlign.Start)
                  .width(162)
                }
                .alignItems(HorizontalAlign.Start)
                .onClick(() => this.onOpenPlaylist(p.id))
              }
            }, (p: Playlist) => p.id)
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(14)
          .rowsGap(22)
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 110 })
          .width('100%')
          .height('100%')
        }
        .onRefreshing(() => this.load())
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(DSColor.CANVAS)

      if (this.showCreate) {
        Column() {
          Column().layoutWeight(1).width('100%').backgroundColor('#80000000').onClick(() => { this.showCreate = false; })
          Column({ space: 14 }) {
            Row() {
              Text('取消').fontSize(15).fontColor(DSColor.TEXT_SECONDARY).onClick(() => { this.showCreate = false; })
              Text('新建书单').fontSize(16).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
              Text('创建').fontSize(15).fontWeight(FontWeight.Bold).fontColor(DSColor.ACCENT).onClick(() => { this.createPlaylist(); })
            }.width('100%')
            DSTextField({ placeholder: '输入书单名称', text: $newTitle })
            DSPrimaryButton({ title: '创建书单', isDisabled: this.newTitle.trim().length === 0, onTap: () => { this.createPlaylist(); } })
          }
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 18, bottom: 32 })
          .backgroundColor(DSColor.CANVAS)
          .borderRadius({ topLeft: 20, topRight: 20 })
        }
        .width('100%')
        .height('100%')
      }
    }
    .width('100%')
    .height('100%')
  }
}

@Component
export struct PlaylistDetailView {
  @Prop playlistId: string = '';
  onBack: () => void = () => {};
  onOpenBook: (bookId: string) => void = () => {};

  @State private playlist: Playlist | null = null;
  @State private entries: PlaylistItem[] = [];

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const p = await APIClient.getInstance().fetch<Playlist>(`/api/playlists/${this.playlistId}`);
    if (p) {
      this.playlist = p;
      this.entries = playlistEntries(p);
    }
  }

  private collageUrls(): string[] {
    const api = APIClient.getInstance();
    const urls: string[] = [];
    for (let i = 0; i < Math.min(4, this.entries.length); i++) {
      const b = this.entries[i].book;
      if (b) {
        const u = api.coverURL(b.cover_url, b.library_id, b.id, 300);
        if (u.length > 0) {
          urls.push(u);
        }
      }
    }
    return urls;
  }

  build() {
    Column() {
      Row() {
        Text('‹ 书单')
          .fontSize(16)
          .fontColor(DSColor.ACCENT)
          .padding({ left: 12, right: 12, top: 8, bottom: 8 })
          .onClick(() => this.onBack())
        Blank()
      }
      .width('100%')
      .padding({ top: 4 })

      if (this.playlist) {
        Scroll() {
          Column({ space: 20 }) {
            Column({ space: 12 }) {
              PlaylistCollageCover({
                urls: this.collageUrls(),
                coverSize: 176,
                corner: DSRadius.COVER_LG
              })
                .shadow({ radius: 22, color: '#88000000', offsetY: 12 })

              Text(this.playlist.title)
                .fontSize(22)
                .fontWeight(FontWeight.Bold)
                .fontColor(DSColor.TEXT_PRIMARY)

              Text(`共 ${this.entries.length} 项${this.playlist.description ? ' · ' + this.playlist.description : ''}`)
                .fontSize(12)
                .fontColor(DSColor.TEXT_SECONDARY)
            }
            .width('100%')
            .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

            Column() {
              ForEach(this.entries, (it: PlaylistItem, idx: number) => {
                if (it.book) {
                  Column() {
                    Row() {
                      BookRow({ book: it.book }).layoutWeight(1)
                      Text('›').fontSize(18).fontColor(DSColor.TEXT_SECONDARY)
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 10, bottom: 10 })
                    .onClick(() => {
                      if (it.book) {
                        this.onOpenBook(it.book.id);
                      }
                    })
                    if (idx < this.entries.length - 1) {
                      HairlineDivider({ leading: 84 })
                    }
                  }
                }
              }, (it: PlaylistItem) => `${it.item_type}_${it.item_id}`)
            }
            .width('100%')
          }
          .padding({ bottom: 110 })
        }
        .layoutWeight(1)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }
}
