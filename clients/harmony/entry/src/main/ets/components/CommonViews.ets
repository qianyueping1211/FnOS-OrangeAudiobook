import { DSColor, DSIcon, DSRadius, DSSpace } from '../core/DesignSystem';
import { PlayerManager } from '../core/PlayerManager';
import { Book, bookDisplayTitle, creditDedup } from '../model/Models';
import { APIClient } from '../core/APIClient';

@Component
export struct CoverView {
  @Prop url: string = '';
  @Prop corner: number = DSRadius.COVER_MD;
  @Prop badge: string = '';
  @Prop coverSize: number = 120; // <= 0 表示自适应父容器宽度 100% + aspectRatio
  @Prop aspect: number = 1; // 1 = 方形，0.75 = 竖版 3:4

  build() {
    Stack({ alignContent: Alignment.BottomStart }) {
      if (this.url.length > 0) {
        Image(this.url)
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Cover)
          .alt($r('app.media.icon'))
      } else {
        Column() {
          DSIcon({ icon: $r('app.media.ic_headphones'), iconSize: 28, tint: '#66FFFFFF' })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#1A1C24')
      }

      if (this.badge.length > 0) {
        Text(this.badge)
          .fontSize(10)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .backgroundColor('#A6000000')
          .borderRadius(DSRadius.PILL)
          .margin({ left: 7, bottom: 7 })
      }
    }
    .width(this.coverSize > 0 ? this.coverSize : '100%')
    .height(this.coverSize > 0 ? Math.round(this.coverSize / this.aspect) : undefined)
    .aspectRatio(this.coverSize > 0 ? undefined : this.aspect)
    .clip(true)
    .borderRadius(this.corner)
    .border({ width: 0.75, color: '#1EFFFFFF' })
  }
}

@Component
export struct PlaylistCollageCover {
  @Prop urls: string[] = [];
  @Prop coverSize: number = 156; // <= 0 表示自适应父容器 100% 方形
  @Prop corner: number = DSRadius.COVER_MD;

  build() {
    if (this.urls.length >= 4) {
      Column({ space: 1.5 }) {
        Row({ space: 1.5 }) {
          Image(this.urls[0]).layoutWeight(1).height('100%').objectFit(ImageFit.Cover)
          Image(this.urls[1]).layoutWeight(1).height('100%').objectFit(ImageFit.Cover)
        }.layoutWeight(1).width('100%')

        Row({ space: 1.5 }) {
          Image(this.urls[2]).layoutWeight(1).height('100%').objectFit(ImageFit.Cover)
          Image(this.urls[3]).layoutWeight(1).height('100%').objectFit(ImageFit.Cover)
        }.layoutWeight(1).width('100%')
      }
      .width(this.coverSize > 0 ? this.coverSize : '100%')
      .height(this.coverSize > 0 ? this.coverSize : undefined)
      .aspectRatio(this.coverSize > 0 ? undefined : 1)
      .clip(true)
      .borderRadius(this.corner)
      .border({ width: 0.75, color: '#1EFFFFFF' })
    } else {
      CoverView({
        url: this.urls.length > 0 ? this.urls[0] : '',
        coverSize: this.coverSize,
        corner: this.corner,
        aspect: 1
      })
    }
  }
}

@Component
export struct BookRow {
  @Prop book: Book = { id: '' };

  build() {
    Row({ space: DSSpace.MD }) {
      CoverView({
        url: APIClient.getInstance().coverURL(this.book.cover_url, this.book.library_id, this.book.id, 200),
        corner: DSRadius.COVER_SM,
        coverSize: 56
      })
      Column({ space: 4 }) {
        Text(bookDisplayTitle(this.book))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor(DSColor.TEXT_PRIMARY)
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (creditDedup(this.book.author, this.book.narrator).length > 0) {
          Text(creditDedup(this.book.author, this.book.narrator))
            .fontSize(12)
            .fontColor(DSColor.TEXT_SECONDARY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
  }
}

@Component
export struct MiniPlayerBar {
  @StorageLink('pl_has_book') hasBook: boolean = false;
  @StorageLink('pl_book_title') bookTitle: string = '';
  @StorageLink('pl_book_cover') bookCover: string = '';
  @StorageLink('pl_chapter_title') chapterTitle: string = '';
  @StorageLink('pl_playing') isPlaying: boolean = false;
  @StorageLink('pl_buffering') isBuffering: boolean = false;
  @StorageLink('pl_time') currentTime: number = 0;
  @StorageLink('pl_duration') duration: number = 0;
  @StorageLink('pl_show_full') showFull: boolean = false;

  private ratio(): number {
    if (this.duration <= 0) {
      return 0;
    }
    return Math.min(1, Math.max(0, this.currentTime / this.duration));
  }

  build() {
    if (this.hasBook) {
      Column({ space: 6 }) {
        Row({ space: 10 }) {
          CoverView({ url: this.bookCover, corner: DSRadius.COVER_SM, coverSize: 42 })
          Column({ space: 2 }) {
            Text(this.chapterTitle)
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
              .fontColor(DSColor.TEXT_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.MARQUEE })
              .width('100%')
            Text(this.bookTitle)
              .fontSize(12)
              .fontColor(DSColor.TEXT_SECONDARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          if (this.isBuffering) {
            Row() {
              LoadingProgress().width(22).height(22).color(DSColor.ACCENT)
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
          } else {
            Row() {
              DSIcon({
                icon: this.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play'),
                iconSize: 18,
                tint: DSColor.ACCENT
              })
            }
            .width(36)
            .height(36)
            .justifyContent(FlexAlign.Center)
            .onClick(() => {
              PlayerManager.getInstance().togglePlay();
            })
          }

          Row() {
            DSIcon({ icon: $r('app.media.ic_next'), iconSize: 18, tint: DSColor.TEXT_PRIMARY })
          }
          .width(34)
          .height(36)
          .justifyContent(FlexAlign.Center)
          .onClick(() => {
            PlayerManager.getInstance().next();
          })
        }
        .width('100%')

        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(2.5)
            .backgroundColor('#24FFFFFF')
            .borderRadius(2)
          Row()
            .width(`${Math.round(this.ratio() * 100)}%`)
            .height(2.5)
            .backgroundColor(DSColor.ACCENT)
            .borderRadius(2)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 8, bottom: 7 })
      .backgroundColor('#CC1B1C22')
      .backgroundBlurStyle(BlurStyle.COMPONENT_THICK)
      .borderRadius(DSRadius.FLOATING)
      .border({ width: 0.75, color: '#24FFFFFF' })
      .shadow({ radius: 22, color: '#80000000', offsetY: 8 })
      .onClick(() => {
        this.showFull = true;
      })
      .gesture(
        SwipeGesture({ direction: SwipeDirection.Horizontal })
          .onAction((event: GestureEvent) => {
            if (event.angle > -45 && event.angle < 45) {
              PlayerManager.getInstance().previous();
            } else {
              PlayerManager.getInstance().next();
            }
          })
      )
    }
  }
}
