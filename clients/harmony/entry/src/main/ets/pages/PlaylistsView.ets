import { http } from '@kit.NetworkKit';
import { APIClient } from '../core/APIClient';
import {
  AmbientGlowBackdrop,
  DSColor,
  DSIcon,
  DSPrimaryButton,
  DSRadius,
  DSSecondaryButton,
  DSSpace,
  DSSearchField,
  DSTextField,
  HairlineDivider,
  OrangeSegmentedControl
} from '../core/DesignSystem';
import { BookRow, CoverView, PlaylistCollageCover } from '../components/CommonViews';
import {
  Book,
  PageResponse,
  Playlist,
  PlaylistItem,
  bookDisplayTitle,
  playlistCount,
  playlistEntries
} from '../model/Models';

interface CreatePlaylistBody {
  title: string;
  description?: string;
  book_ids: string[];
}

interface UpdatePlaylistInfoBody {
  title: string;
  description: string;
}

interface PlaylistItemPayload {
  item_type: string;
  item_id: string;
}

interface UpdatePlaylistItemsBody {
  items: PlaylistItemPayload[];
}

@Component
export struct PlaylistsView {
  onOpenPlaylist: (playlistId: string) => void = () => {};

  @State private lists: Playlist[] = [];
  @State private showCreate: boolean = false;
  @State private newTitle: string = '';
  @State private newDesc: string = '';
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
      const desc = this.newDesc.trim();
      const payload: CreatePlaylistBody = desc.length > 0
        ? { title: t, description: desc, book_ids: [] }
        : { title: t, book_ids: [] };
      await APIClient.getInstance().raw(http.RequestMethod.POST, '/api/playlists', undefined, payload);
      this.newTitle = '';
      this.newDesc = '';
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
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor(DSColor.TEXT_PRIMARY)
          Blank()
          Row() {
            DSIcon({ icon: $r('app.media.ic_plus'), iconSize: 18, tint: '#FFFFFF' })
          }
          .width(34)
          .height(34)
          .justifyContent(FlexAlign.Center)
          .backgroundColor(DSColor.ACCENT)
          .borderRadius(17)
          .shadow({ radius: 10, color: '#55FF7A1A', offsetY: 3 })
          .onClick(() => { this.showCreate = true; })
        }
        .width('100%')
        .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: DSSpace.STATUS_BAR + 6, bottom: 10 })

        Refresh({ refreshing: $$this.refreshing }) {
          if (this.lists.length === 0) {
            Column() {
              Text('还没有书单，点右上角 ＋ 新建一个')
                .fontSize(13)
                .fontColor(DSColor.TEXT_SECONDARY)
                .margin({ top: 48 })
            }
            .width('100%')
            .height('100%')
          } else {
            Grid() {
              ForEach(this.lists, (p: Playlist) => {
                GridItem() {
                  Column({ space: 8 }) {
                    PlaylistCollageCover({
                      urls: this.coverUrls(p),
                      coverSize: 0,
                      corner: DSRadius.COVER_MD
                    })
                      .shadow({ radius: 12, color: '#44000000', offsetY: 5 })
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
                    .width('100%')
                  }
                  .width('100%')
                  .alignItems(HorizontalAlign.Start)
                  .onClick(() => this.onOpenPlaylist(p.id))
                }
              }, (p: Playlist) => p.id)
            }
            .columnsTemplate('1fr 1fr')
            .columnsGap(16)
            .rowsGap(22)
            .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 150 })
            .width('100%')
            .height('100%')
          }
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
            DSTextField({ placeholder: '书单名称', text: $newTitle })
            DSTextField({ placeholder: '简介（可选）', text: $newDesc })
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
  onOpenSeries: (seriesId: string) => void = () => {};

  @State private playlist: Playlist | null = null;
  @State private entries: PlaylistItem[] = [];
  @State private filterQuery: string = '';
  @State private showManage: boolean = false;
  @State private showEdit: boolean = false;
  @State private editTitle: string = '';
  @State private editDesc: string = '';

  // 管理内容弹窗状态
  @State private manageTab: number = 1; // 0 已选 / 1 搜索添加
  @State private draftSelected: PlaylistItem[] = [];
  @State @Watch('searchManageBooks') private manageQuery: string = '';
  @State private suggestedBooks: Book[] = [];
  @State private searchBooks: Book[] = [];
  @State private savingManage: boolean = false;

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

  private filteredEntries(): PlaylistItem[] {
    const q = this.filterQuery.trim().toLowerCase();
    if (q.length === 0) {
      return this.entries;
    }
    return this.entries.filter((it: PlaylistItem) => {
      const t = it.book ? bookDisplayTitle(it.book) : (it.series?.title ?? '');
      return t.toLowerCase().includes(q);
    });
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

  private async openManage(): Promise<void> {
    this.draftSelected = this.entries.slice();
    this.manageQuery = '';
    this.manageTab = 1;
    this.showManage = true;
    const res = await APIClient.getInstance().fetch<PageResponse<Book>>('/api/books/page', {
      'page_size': '24',
      'sort': 'created'
    });
    if (res) {
      this.suggestedBooks = res.items.filter((b: Book) => b.library_type !== 'source');
    }
  }

  searchManageBooks(): void {
    const q = this.manageQuery.trim();
    if (q.length === 0) {
      this.searchBooks = [];
      return;
    }
    APIClient.getInstance().fetch<PageResponse<Book>>('/api/books/page', {
      'search': q,
      'page_size': '30'
    }).then((res) => {
      if (res) {
        this.searchBooks = res.items.filter((b: Book) => b.library_type !== 'source');
      }
    });
  }

  private hasDraftBook(bookId: string): boolean {
    return this.draftSelected.some((it: PlaylistItem) => it.item_type === 'book' && it.item_id === bookId);
  }

  private toggleDraftBook(b: Book): void {
    const idx = this.draftSelected.findIndex((it: PlaylistItem) => it.item_type === 'book' && it.item_id === b.id);
    const next = this.draftSelected.slice();
    if (idx >= 0) {
      next.splice(idx, 1);
    } else {
      next.push({ item_type: 'book', item_id: b.id, book: b });
    }
    this.draftSelected = next;
  }

  private removeDraftAt(idx: number): void {
    const next = this.draftSelected.slice();
    next.splice(idx, 1);
    this.draftSelected = next;
  }

  private async saveManage(): Promise<void> {
    this.savingManage = true;
    try {
      const items: PlaylistItemPayload[] = [];
      for (let i = 0; i < this.draftSelected.length; i++) {
        items.push({ item_type: this.draftSelected[i].item_type, item_id: this.draftSelected[i].item_id });
      }
      const body: UpdatePlaylistItemsBody = { items: items };
      await APIClient.getInstance().raw(http.RequestMethod.PUT, `/api/playlists/${this.playlistId}`, undefined, body);
      this.showManage = false;
      await this.load();
    } catch (_) {
    } finally {
      this.savingManage = false;
    }
  }

  private async saveEditInfo(): Promise<void> {
    const t = this.editTitle.trim();
    if (t.length === 0) {
      return;
    }
    try {
      const body: UpdatePlaylistInfoBody = { title: t, description: this.editDesc.trim() };
      await APIClient.getInstance().raw(http.RequestMethod.PUT, `/api/playlists/${this.playlistId}`, undefined, body);
      this.showEdit = false;
      await this.load();
    } catch (_) {
    }
  }

  private async deletePlaylist(): Promise<void> {
    try {
      await APIClient.getInstance().raw(http.RequestMethod.DELETE, `/api/playlists/${this.playlistId}`);
      this.onBack();
    } catch (_) {
    }
  }

  build() {
    Stack({ alignContent: Alignment.Bottom }) {
      AmbientGlowBackdrop({ url: this.collageUrls().length > 0 ? this.collageUrls()[0] : '', glowHeight: 360 })

      Column() {
        Row() {
          Row({ space: 4 }) {
            DSIcon({ icon: $r('app.media.ic_chevron_left'), iconSize: 18, tint: DSColor.ACCENT })
            Text('书单')
              .fontSize(16)
              .fontColor(DSColor.ACCENT)
          }
          .padding({ left: 8, right: 12, top: 8, bottom: 8 })
          .onClick(() => this.onBack())
          Blank()
          Text('删除')
            .fontSize(14)
            .fontColor(DSColor.DANGER)
            .padding({ left: 12, right: 16, top: 8, bottom: 8 })
            .onClick(() => this.deletePlaylist())
        }
        .width('100%')
        .padding({ top: DSSpace.STATUS_BAR })
        .padding({ top: 4 })

        if (this.playlist) {
          Scroll() {
            Column({ space: 18 }) {
              // 悬浮无框头部 + 48vp 等高双操作栏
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

                Row({ space: DSSpace.MD }) {
                  Column() {
                    DSPrimaryButton({ title: '＋ 管理内容', onTap: () => { this.openManage(); } })
                  }.layoutWeight(1)
                  DSSecondaryButton({
                    title: '编辑',
                    onTap: () => {
                      this.editTitle = this.playlist?.title ?? '';
                      this.editDesc = this.playlist?.description ?? '';
                      this.showEdit = true;
                    }
                  })
                }
                .width('100%')
                .margin({ top: 4 })
              }
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

              if (this.entries.length > 0) {
                Column() {
                  DSSearchField({ placeholder: '在书单中搜索', text: $filterQuery })
                }
                .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })
              }

              if (this.filteredEntries().length === 0) {
                Text(this.entries.length === 0 ? '书单还是空的，点上方「＋ 管理内容」添加书籍' : '没有匹配的书籍')
                  .fontSize(13)
                  .fontColor(DSColor.TEXT_SECONDARY)
                  .margin({ top: 20 })
              } else {
                Column() {
                  ForEach(this.filteredEntries(), (it: PlaylistItem, idx: number) => {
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
                        if (idx < this.filteredEntries().length - 1) {
                          HairlineDivider({ leading: 84 })
                        }
                      }
                    }
                  }, (it: PlaylistItem) => `${it.item_type}_${it.item_id}`)
                }
                .width('100%')
              }
            }
            .padding({ bottom: 110 })
          }
          .layoutWeight(1)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor(DSColor.CANVAS)

      // 书单「管理内容」弹窗（纯色 SheetBackdrop + 34vp 胶囊分段 + 默认展示书架一键勾选）
      if (this.showManage) {
        Column({ space: 12 }) {
          Row() {
            Text('取消').fontSize(15).fontColor(DSColor.TEXT_SECONDARY).padding(10).onClick(() => { this.showManage = false; })
            Text('管理内容').fontSize(16).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
            Text(this.savingManage ? '保存中…' : '保存')
              .fontSize(15)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.ACCENT)
              .padding(10)
              .onClick(() => {
                if (!this.savingManage) {
                  this.saveManage();
                }
              })
          }
          .width('100%')
          .padding({ top: 12, left: 6, right: 6 })

          Column() {
            OrangeSegmentedControl({
              titles: [`已选 (${this.draftSelected.length})`, '搜索添加'],
              selection: $manageTab
            })
          }
          .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

          if (this.manageTab === 0) {
            List() {
              ForEach(this.draftSelected, (it: PlaylistItem, idx: number) => {
                ListItem() {
                  Column() {
                    Row({ space: 12 }) {
                      CoverView({
                        url: it.book ? APIClient.getInstance().coverURL(it.book.cover_url, it.book.library_id, it.book.id, 150) : '',
                        corner: DSRadius.COVER_SM,
                        coverSize: 48
                      })
                      Text(it.book ? bookDisplayTitle(it.book) : (it.series?.title ?? '未命名'))
                        .fontSize(15)
                        .fontColor(DSColor.TEXT_PRIMARY)
                        .maxLines(1)
                        .layoutWeight(1)
                      Text('移除')
                        .fontSize(13)
                        .fontColor(DSColor.DANGER)
                        .padding(8)
                        .onClick(() => this.removeDraftAt(idx))
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 8 })
                    HairlineDivider({ leading: 76 })
                  }
                }
              }, (it: PlaylistItem) => `d_${it.item_type}_${it.item_id}`)
            }
            .layoutWeight(1)
          } else {
            Column() {
              DSSearchField({
                placeholder: '搜索书名、作者或演播者',
                text: $manageQuery,
                showSearchButton: true,
                onSubmit: () => this.searchManageBooks()
              })
            }
            .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

            Text(this.manageQuery.trim().length === 0 ? '从书架快速添加' : '搜索结果')
              .fontSize(12)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_SECONDARY)
              .width('100%')
              .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE })

            List() {
              ForEach(this.manageQuery.trim().length === 0 ? this.suggestedBooks : this.searchBooks, (b: Book) => {
                ListItem() {
                  Column() {
                    Row({ space: 12 }) {
                      CoverView({
                        url: APIClient.getInstance().coverURL(b.cover_url, b.library_id, b.id, 150),
                        corner: DSRadius.COVER_SM,
                        coverSize: 48
                      })
                      Column({ space: 2 }) {
                        Text(bookDisplayTitle(b))
                          .fontSize(14)
                          .fontWeight(FontWeight.Medium)
                          .fontColor(DSColor.TEXT_PRIMARY)
                          .maxLines(1)
                        if (b.author && b.author.length > 0) {
                          Text(b.author).fontSize(12).fontColor(DSColor.TEXT_SECONDARY).maxLines(1)
                        }
                      }
                      .alignItems(HorizontalAlign.Start)
                      .layoutWeight(1)

                      Text(this.hasDraftBook(b.id) ? '✓' : '＋')
                        .fontSize(18)
                        .fontWeight(FontWeight.Bold)
                        .fontColor(this.hasDraftBook(b.id) ? DSColor.ACCENT : DSColor.TEXT_SECONDARY)
                        .width(36)
                        .height(36)
                        .textAlign(TextAlign.Center)
                    }
                    .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 8, bottom: 8 })
                    .onClick(() => this.toggleDraftBook(b))
                    HairlineDivider({ leading: 76 })
                  }
                }
              }, (b: Book) => `m_${b.id}`)
            }
            .layoutWeight(1)
          }
        }
        .width('100%')
        .height('92%')
        .backgroundColor(DSColor.CANVAS)
        .borderRadius({ topLeft: 20, topRight: 20 })
      }

      // 编辑书单信息弹窗
      if (this.showEdit) {
        Column() {
          Column().layoutWeight(1).width('100%').backgroundColor('#80000000').onClick(() => { this.showEdit = false; })
          Column({ space: 14 }) {
            Row() {
              Text('取消').fontSize(15).fontColor(DSColor.TEXT_SECONDARY).onClick(() => { this.showEdit = false; })
              Text('编辑书单').fontSize(16).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY).layoutWeight(1).textAlign(TextAlign.Center)
              Text('保存').fontSize(15).fontWeight(FontWeight.Bold).fontColor(DSColor.ACCENT).onClick(() => { this.saveEditInfo(); })
            }.width('100%')
            DSTextField({ placeholder: '书单名称', text: $editTitle })
            DSTextField({ placeholder: '描述（可选）', text: $editDesc })
            DSPrimaryButton({ title: '保存修改', isDisabled: this.editTitle.trim().length === 0, onTap: () => { this.saveEditInfo(); } })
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

/// 在书籍详情页把书加入书单弹窗
@Component
export struct AddToPlaylistSheet {
  @Prop bookId: string = '';
  onClose: () => void = () => {};

  @State private lists: Playlist[] = [];
  @State private newTitle: string = '';
  @State private message: string = '';
  @State private busy: boolean = false;

  aboutToAppear(): void {
    this.load();
  }

  private async load(): Promise<void> {
    const res = await APIClient.getInstance().fetch<Playlist[]>('/api/playlists');
    if (res) {
      this.lists = res;
    }
  }

  private async addTo(p: Playlist): Promise<void> {
    this.busy = true;
    try {
      const full = await APIClient.getInstance().fetch<Playlist>(`/api/playlists/${p.id}`);
      if (!full) {
        this.message = '读取书单失败';
        return;
      }
      const existing = playlistEntries(full);
      if (existing.some((it: PlaylistItem) => it.item_type === 'book' && it.item_id === this.bookId)) {
        this.message = `「${p.title}」里已经有这本书了`;
        return;
      }
      const items: PlaylistItemPayload[] = [];
      for (let i = 0; i < existing.length; i++) {
        items.push({ item_type: existing[i].item_type, item_id: existing[i].item_id });
      }
      items.push({ item_type: 'book', item_id: this.bookId });
      const body: UpdatePlaylistItemsBody = { items: items };
      await APIClient.getInstance().raw(http.RequestMethod.PUT, `/api/playlists/${p.id}`, undefined, body);
      this.message = `已加入「${p.title}」`;
      await this.load();
    } catch (_) {
      this.message = '加入失败';
    } finally {
      this.busy = false;
    }
  }

  private async createAndAdd(): Promise<void> {
    const t = this.newTitle.trim();
    if (t.length === 0) {
      return;
    }
    this.busy = true;
    try {
      const body: CreatePlaylistBody = { title: t, book_ids: [this.bookId] };
      await APIClient.getInstance().raw(http.RequestMethod.POST, '/api/playlists', undefined, body);
      this.message = `已创建「${t}」并加入`;
      this.newTitle = '';
      await this.load();
    } catch (_) {
      this.message = '创建失败';
    } finally {
      this.busy = false;
    }
  }

  build() {
    Column() {
      Column().layoutWeight(1).width('100%').backgroundColor('#80000000').onClick(() => this.onClose())
      Column({ space: 14 }) {
        Row() {
          Text('加入书单').fontSize(16).fontWeight(FontWeight.Bold).fontColor(DSColor.TEXT_PRIMARY)
          Blank()
          Text('完成').fontSize(15).fontWeight(FontWeight.Bold).fontColor(DSColor.ACCENT).onClick(() => this.onClose())
        }.width('100%')

        Row({ space: 8 }) {
          Column() {
            DSTextField({ placeholder: '新建书单名称', text: $newTitle })
          }.layoutWeight(1)
          Column() {
            DSPrimaryButton({
              title: '创建',
              loading: this.busy,
              isDisabled: this.newTitle.trim().length === 0,
              onTap: () => { this.createAndAdd(); }
            })
          }.width(84)
        }

        if (this.message.length > 0) {
          Text(this.message).fontSize(12).fontColor(DSColor.ACCENT).width('100%')
        }

        List() {
          ForEach(this.lists, (p: Playlist, idx: number) => {
            ListItem() {
              Column() {
                Row({ space: 12 }) {
                  Text('☰').fontSize(15).fontColor(DSColor.ACCENT).width(30).height(30).textAlign(TextAlign.Center).backgroundColor(DSColor.ACCENT_SOFT).borderRadius(8)
                  Column({ space: 2 }) {
                    Text(p.title).fontSize(15).fontColor(DSColor.TEXT_PRIMARY).maxLines(1)
                    Text(`${playlistCount(p)} 本`).fontSize(12).fontColor(DSColor.TEXT_SECONDARY)
                  }.alignItems(HorizontalAlign.Start).layoutWeight(1)
                  Text('＋').fontSize(18).fontColor(DSColor.ACCENT)
                }
                .padding({ top: 10, bottom: 10 })
                .onClick(() => {
                  if (!this.busy) {
                    this.addTo(p);
                  }
                })
                if (idx < this.lists.length - 1) {
                  HairlineDivider({ leading: 42 })
                }
              }
            }
          }, (p: Playlist) => `add_${p.id}`)
        }
        .height(240)
      }
      .padding({ left: DSSpace.PAGE, right: DSSpace.PAGE, top: 18, bottom: 32 })
      .backgroundColor(DSColor.CANVAS)
      .borderRadius({ topLeft: 20, topRight: 20 })
    }
    .width('100%')
    .height('100%')
  }
}
