import { AuthStore } from '../core/AuthStore';
import { DSColor, DSIcon } from '../core/DesignSystem';
import { SettingsStore } from '../core/SettingsStore';
import { MiniPlayerBar } from '../components/CommonViews';
import { LoginView } from './LoginView';
import { HomeView } from './HomeView';
import { LibraryView } from './LibraryView';
import { BookDetailView } from './BookDetailView';
import { PlaylistsView, PlaylistDetailView } from './PlaylistsView';
import { SeriesDetailView } from './SeriesDetailView';
import { SearchResultsView } from './SearchResultsView';
import { BookmarkBooksPage, FavoritesListView, HistoryListView, MineView, PersonalizationPage } from './MineView';
import { PlayerView } from './PlayerView';

@Entry
@Component
struct Index {
  @StorageLink('auth_logged_in') isLoggedIn: boolean = false;
  @StorageLink('pl_show_full') showFullPlayer: boolean = false;

  @State private currentTab: number = 0;
  @State private detailBookId: string = '';
  @State private detailPlaylistId: string = '';
  @State private detailSeriesId: string = '';
  @State private subPage: string = ''; // '', 'search', 'favorites', 'history', 'bookmarks', 'personalization'

  aboutToAppear(): void {
    if (this.isLoggedIn) {
      AuthStore.getInstance().validate();
      SettingsStore.getInstance().load();
    }
  }

  onBackPress(): boolean {
    if (this.showFullPlayer) {
      this.showFullPlayer = false;
      return true;
    }
    if (this.detailBookId.length > 0) {
      this.detailBookId = '';
      return true;
    }
    if (this.detailPlaylistId.length > 0) {
      this.detailPlaylistId = '';
      return true;
    }
    if (this.detailSeriesId.length > 0) {
      this.detailSeriesId = '';
      return true;
    }
    if (this.subPage.length > 0) {
      this.subPage = '';
      return true;
    }
    return false;
  }

  private isRootTab(): boolean {
    return this.detailBookId.length === 0
      && this.detailPlaylistId.length === 0
      && this.detailSeriesId.length === 0
      && this.subPage.length === 0;
  }

  build() {
    Stack() {
      if (!this.isLoggedIn) {
        LoginView()
      } else {
        Stack({ alignContent: Alignment.Bottom }) {
          // 主页面区：全屏通透至状态栏，各页面自行预留顶部安全区
          Stack() {
            if (this.detailBookId.length > 0) {
              BookDetailView({
                bookId: this.detailBookId,
                onBack: () => { this.detailBookId = ''; }
              })
            } else if (this.detailPlaylistId.length > 0) {
              PlaylistDetailView({
                playlistId: this.detailPlaylistId,
                onBack: () => { this.detailPlaylistId = ''; },
                onOpenBook: (id: string) => { this.detailBookId = id; },
                onOpenSeries: (id: string) => { this.detailSeriesId = id; }
              })
            } else if (this.detailSeriesId.length > 0) {
              SeriesDetailView({
                seriesId: this.detailSeriesId,
                onBack: () => { this.detailSeriesId = ''; },
                onOpenBook: (id: string) => { this.detailBookId = id; }
              })
            } else if (this.subPage === 'search') {
              SearchResultsView({
                onBack: () => { this.subPage = ''; },
                onOpenBook: (id: string) => { this.detailBookId = id; }
              })
            } else if (this.subPage === 'favorites') {
              FavoritesListView({
                onBack: () => { this.subPage = ''; },
                onOpenBook: (id: string) => { this.detailBookId = id; }
              })
            } else if (this.subPage === 'history') {
              HistoryListView({
                onBack: () => { this.subPage = ''; },
                onOpenBook: (id: string) => { this.detailBookId = id; }
              })
            } else if (this.subPage === 'bookmarks') {
              BookmarkBooksPage({
                onBack: () => { this.subPage = ''; }
              })
            } else if (this.subPage === 'personalization') {
              PersonalizationPage({
                onBack: () => { this.subPage = ''; }
              })
            } else if (this.currentTab === 0) {
              HomeView({
                onOpenBook: (id: string) => { this.detailBookId = id; },
                onOpenPlaylist: (id: string) => { this.detailPlaylistId = id; },
                onOpenSeries: (id: string) => { this.detailSeriesId = id; },
                onSwitchTab: (idx: number) => { this.currentTab = idx; },
                onOpenSubPage: (p: string) => { this.subPage = p; }
              })
            } else if (this.currentTab === 1) {
              LibraryView({
                onOpenBook: (id: string) => { this.detailBookId = id; },
                onOpenSeries: (id: string) => { this.detailSeriesId = id; },
                onOpenSearch: () => { this.subPage = 'search'; }
              })
            } else if (this.currentTab === 2) {
              PlaylistsView({
                onOpenPlaylist: (id: string) => { this.detailPlaylistId = id; }
              })
            } else {
              MineView({
                onOpenSubPage: (p: string) => { this.subPage = p; }
              })
            }
          }
          .width('100%')
          .height('100%')

          // 底部毛玻璃 Tab 栏 + 悬浮迷你播放条
          Column({ space: 8 }) {
            Column() {
              MiniPlayerBar()
            }
            .padding({ left: 12, right: 12 })
            .margin({ bottom: this.isRootTab() ? 0 : 18 })

            if (this.isRootTab()) {
              Row() {
                this.tabBtn(0, $r('app.media.ic_home'), $r('app.media.ic_home_fill'), '首页')
                this.tabBtn(1, $r('app.media.ic_library'), $r('app.media.ic_library_fill'), '书架')
                this.tabBtn(2, $r('app.media.ic_playlist'), $r('app.media.ic_playlist'), '书单')
                this.tabBtn(3, $r('app.media.ic_settings'), $r('app.media.ic_settings'), '设置')
              }
              .width('100%')
              .height(66)
              .padding({ top: 6, bottom: 14 })
              .backgroundColor('#CC101116')
              .backgroundBlurStyle(BlurStyle.COMPONENT_ULTRA_THICK)
              .border({ width: { top: 0.5 }, color: '#1AFFFFFF' })
            }
          }
          .width('100%')
        }
        .width('100%')
        .height('100%')

        // 全屏沉浸播放页
        if (this.showFullPlayer) {
          PlayerView()
            .transition(TransitionEffect.move(TransitionEdge.BOTTOM).animation({ duration: 280, curve: Curve.EaseOut }))
        }
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor(DSColor.CANVAS)
  }

  @Builder
  tabBtn(idx: number, normalIcon: Resource, activeIcon: Resource, title: string) {
    Column({ space: 3 }) {
      DSIcon({
        icon: this.currentTab === idx ? activeIcon : normalIcon,
        iconSize: 22,
        tint: this.currentTab === idx ? DSColor.ACCENT : DSColor.TEXT_SECONDARY
      })
      Text(title)
        .fontSize(10)
        .fontWeight(this.currentTab === idx ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.currentTab === idx ? DSColor.ACCENT : DSColor.TEXT_SECONDARY)
    }
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
    .onClick(() => { this.currentTab = idx; })
  }
}
