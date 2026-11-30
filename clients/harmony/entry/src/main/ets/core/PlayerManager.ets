import { media } from '@kit.MediaKit';
import { avSession } from '@kit.AVSessionKit';
import { backgroundTaskManager } from '@kit.BackgroundTasksKit';
import { common, wantAgent } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { APIClient } from './APIClient';
import {
  Book,
  BookmarkItem,
  Chapter,
  PageResponse,
  bookDisplayTitle,
  bookIsFavorite,
  chapterDisplayTitle
} from '../model/Models';

export class PlayerManager {
  private static instance: PlayerManager;
  private context: common.UIAbilityContext | null = null;
  private avPlayer: media.AVPlayer | null = null;
  private session: avSession.AVSession | null = null;

  book: Book | null = null;
  chapters: Chapter[] = [];
  index: number = 0;
  bookmarks: BookmarkItem[] = [];

  private pendingSeekMs: number = 0;
  private lastSyncMs: number = 0;
  private preloadedChapterId: string = '';
  private sleepEndMs: number = 0;
  private sleepEpisodes: number = 0;
  private sleepTimerId: number = -1;
  private bgRunning: boolean = false;

  static getInstance(): PlayerManager {
    if (!PlayerManager.instance) {
      PlayerManager.instance = new PlayerManager();
      AppStorage.setOrCreate('pl_has_book', false);
      AppStorage.setOrCreate('pl_book_id', '');
      AppStorage.setOrCreate('pl_book_title', '');
      AppStorage.setOrCreate('pl_book_author', '');
      AppStorage.setOrCreate('pl_book_narrator', '');
      AppStorage.setOrCreate('pl_book_cover', '');
      AppStorage.setOrCreate('pl_book_fav', false);
      AppStorage.setOrCreate('pl_chapter_title', '');
      AppStorage.setOrCreate('pl_index', 0);
      AppStorage.setOrCreate('pl_playing', false);
      AppStorage.setOrCreate('pl_buffering', false);
      AppStorage.setOrCreate('pl_time', 0);
      AppStorage.setOrCreate('pl_buffered', 0);
      AppStorage.setOrCreate('pl_duration', 0);
      AppStorage.setOrCreate('pl_rate', 1.0);
      AppStorage.setOrCreate('pl_sleep_label', '定时');
      AppStorage.setOrCreate('pl_sleep_active', false);
      AppStorage.setOrCreate('pl_error', '');
      AppStorage.setOrCreate('pl_show_full', false);
      AppStorage.setOrCreate('pl_bookmark_count', 0);
      AppStorage.setOrCreate('pl_chapter_bookmarks', [] as number[]);
    }
    return PlayerManager.instance;
  }

  init(ctx: common.UIAbilityContext): void {
    this.context = ctx;
    this.setupAVSession().catch(() => {});
  }

  private async ensurePlayer(): Promise<media.AVPlayer> {
    if (this.avPlayer) {
      return this.avPlayer;
    }
    const p = await media.createAVPlayer();
    p.on('stateChange', (state: string) => {
      this.handleStateChange(state);
    });
    p.on('timeUpdate', (timeMs: number) => {
      this.handleTimeUpdate(timeMs);
    });
    p.on('durationUpdate', (durMs: number) => {
      if (durMs > 0) {
        AppStorage.setOrCreate('pl_duration', durMs / 1000);
        this.syncAVSessionMetadata();
      }
    });
    p.on('bufferingUpdate', (infoType: media.BufferingInfoType, value: number) => {
      if (infoType === media.BufferingInfoType.BUFFERING_START) {
        AppStorage.setOrCreate('pl_buffering', true);
      } else if (infoType === media.BufferingInfoType.BUFFERING_END) {
        AppStorage.setOrCreate('pl_buffering', false);
      } else if (infoType === media.BufferingInfoType.CACHED_DURATION) {
        const cur = AppStorage.get<number>('pl_time') ?? 0;
        AppStorage.setOrCreate('pl_buffered', cur + value / 1000);
      }
    });
    p.on('error', (err) => {
      AppStorage.setOrCreate('pl_buffering', false);
      AppStorage.setOrCreate('pl_playing', false);
      AppStorage.setOrCreate('pl_error', err.message || '播放失败');
    });
    this.avPlayer = p;
    return p;
  }

  private async setupAVSession(): Promise<void> {
    if (!this.context || this.session) {
      return;
    }
    try {
      const s = await avSession.createAVSession(this.context, 'OrangeAudiobook', 'audio');
      s.on('play', () => { this.resume(); });
      s.on('pause', () => { this.pause(); });
      s.on('playNext', () => { this.next(); });
      s.on('playPrevious', () => { this.previous(); });
      s.on('seek', (timeMs: number) => { this.seek(timeMs / 1000); });
      s.on('fastForward', (sec?: number) => {
        const fwd = sec ?? (AppStorage.get<number>('set_skip_forward') ?? 30);
        this.skip(fwd);
      });
      s.on('rewind', (sec?: number) => {
        const back = sec ?? (AppStorage.get<number>('set_skip_back') ?? 15);
        this.skip(-back);
      });
      await s.activate();
      this.session = s;
    } catch (_) {
    }
  }

  private async startBackgroundTask(): Promise<void> {
    if (!this.context || this.bgRunning) {
      return;
    }
    try {
      const info: wantAgent.WantAgentInfo = {
        wants: [{
          bundleName: this.context.abilityInfo.bundleName,
          abilityName: this.context.abilityInfo.name
        }],
        actionType: wantAgent.OperationType.START_ABILITY,
        requestCode: 0,
        wantAgentFlags: [wantAgent.WantAgentFlags.UPDATE_PRESENT_FLAG]
      };
      const agent = await wantAgent.getWantAgent(info);
      await backgroundTaskManager.startBackgroundRunning(
        this.context,
        backgroundTaskManager.BackgroundMode.AUDIO_PLAYBACK,
        agent
      );
      this.bgRunning = true;
    } catch (_) {
    }
  }

  private async stopBackgroundTask(): Promise<void> {
    if (!this.context || !this.bgRunning) {
      return;
    }
    try {
      await backgroundTaskManager.stopBackgroundRunning(this.context);
      this.bgRunning = false;
    } catch (_) {
    }
  }

  async playBook(bookId: string, chapterId?: string, position?: number): Promise<boolean> {
    const api = APIClient.getInstance();
    const b = await api.fetch<Book>(`/api/books/${bookId}`);
    const chs = await api.fetch<Chapter[]>(`/api/books/${bookId}/chapters`);
    if (!b || !chs || chs.length === 0) {
      return false;
    }
    chs.sort((a: Chapter, c: Chapter) => (a.chapter_index ?? 0) - (c.chapter_index ?? 0));
    let idx = 0;
    if (chapterId) {
      const found = chs.findIndex((c: Chapter) => c.id === chapterId);
      if (found >= 0) {
        idx = found;
      }
    }
    const startPos = position !== undefined ? position : (chs[idx].progress_position ?? 0);
    await this.start(b, chs, idx, startPos);
    return true;
  }

  async start(book: Book, chapters: Chapter[], index: number, position?: number): Promise<void> {
    if (index < 0 || index >= chapters.length) {
      return;
    }
    const isNewBook = this.book?.id !== book.id;
    this.book = book;
    this.chapters = chapters;
    if (isNewBook) {
      this.bookmarks = [];
      const defaultRate = AppStorage.get<number>('set_speed') ?? 1.0;
      AppStorage.setOrCreate('pl_rate', defaultRate);
    }

    const cover = APIClient.getInstance().coverURL(book.cover_url, book.library_id, book.id, 600);
    AppStorage.setOrCreate('pl_has_book', true);
    AppStorage.setOrCreate('pl_book_id', book.id);
    AppStorage.setOrCreate('pl_book_title', bookDisplayTitle(book));
    AppStorage.setOrCreate('pl_book_author', book.author ?? '');
    AppStorage.setOrCreate('pl_book_narrator', book.narrator ?? '');
    AppStorage.setOrCreate('pl_book_cover', cover);
    AppStorage.setOrCreate('pl_book_fav', bookIsFavorite(book));

    const startPos = position !== undefined ? position : (chapters[index].progress_position ?? 0);
    await this.load(index, startPos);
    this.refreshBookmarks();
  }

  async load(newIndex: number, startSec: number): Promise<void> {
    if (!this.book || newIndex < 0 || newIndex >= this.chapters.length) {
      return;
    }
    const prevTime = AppStorage.get<number>('pl_time') ?? 0;
    if (this.avPlayer && prevTime > 0) {
      this.reportProgress(prevTime);
    }

    this.index = newIndex;
    const ch = this.chapters[newIndex];
    this.pendingSeekMs = startSec > 1 ? Math.floor(startSec * 1000) : 0;
    this.preloadedChapterId = '';

    AppStorage.setOrCreate('pl_index', newIndex);
    AppStorage.setOrCreate('pl_chapter_title', chapterDisplayTitle(ch, newIndex + 1));
    AppStorage.setOrCreate('pl_time', startSec);
    AppStorage.setOrCreate('pl_buffered', startSec);
    AppStorage.setOrCreate('pl_duration', ch.duration ?? 0);
    AppStorage.setOrCreate('pl_error', '');
    AppStorage.setOrCreate('pl_buffering', true);
    this.updateChapterBookmarkDots();

    if (this.book.library_type === 'source') {
      await this.prepareOnlineChapter(ch.id);
    }

    const url = APIClient.getInstance().streamURL(ch.id);
    const player = await this.ensurePlayer();
    await player.reset();

    const cookie = APIClient.getInstance().gatewayCookie;
    if (cookie.length > 0) {
      const headers: Record<string, string> = { 'Cookie': cookie };
      const src: media.MediaSource = media.createMediaSourceWithUrl(url, headers);
      await player.setMediaSource(src, { preferredBufferDuration: 15 });
    } else {
      player.url = url;
    }
    this.reportProgress(startSec, startSec);
    this.syncAVSessionMetadata();
  }

  private async prepareOnlineChapter(chapterId: string): Promise<void> {
    for (let i = 0; i < 60; i++) {
      try {
        await APIClient.getInstance().raw(http.RequestMethod.GET, `/api/stream/${chapterId}`, { 'prepare': 'true' });
        return;
      } catch (_) {
        return;
      }
    }
  }

  private handleStateChange(state: string): void {
    if (!this.avPlayer) {
      return;
    }
    if (state === 'initialized') {
      this.avPlayer.prepare().catch(() => {});
    } else if (state === 'prepared') {
      this.applyPlaybackRate(AppStorage.get<number>('pl_rate') ?? 1.0);
      this.avPlayer.setVolume(1.0);
      if (this.pendingSeekMs > 0) {
        const target = this.pendingSeekMs;
        this.pendingSeekMs = 0;
        this.avPlayer.seek(target);
      }
      this.avPlayer.play().catch(() => {});
    } else if (state === 'playing') {
      AppStorage.setOrCreate('pl_playing', true);
      AppStorage.setOrCreate('pl_buffering', false);
      this.startBackgroundTask().catch(() => {});
      this.syncAVSessionState(true);
    } else if (state === 'paused') {
      AppStorage.setOrCreate('pl_playing', false);
      this.syncAVSessionState(false);
    } else if (state === 'completed') {
      const dur = AppStorage.get<number>('pl_duration') ?? 0;
      this.reportProgress(dur);
      if (this.sleepEpisodes > 0) {
        this.sleepEpisodes -= 1;
        if (this.sleepEpisodes === 0) {
          this.cancelSleep();
          this.pause();
          return;
        }
        AppStorage.setOrCreate('pl_sleep_label', `${this.sleepEpisodes} 集后`);
      }
      if (this.index + 1 < this.chapters.length) {
        this.load(this.index + 1, 0).catch(() => {});
      } else {
        AppStorage.setOrCreate('pl_playing', false);
        this.stopBackgroundTask().catch(() => {});
      }
    }
  }

  private handleTimeUpdate(timeMs: number): void {
    const secs = timeMs / 1000;
    AppStorage.setOrCreate('pl_time', secs);
    const dur = AppStorage.get<number>('pl_duration') ?? 0;

    // 定时关闭：最后 5 秒音量渐弱
    if (this.sleepEndMs > 0) {
      const remainSec = (this.sleepEndMs - Date.now()) / 1000;
      if (remainSec <= 0) {
        this.cancelSleep();
        this.pause();
        return;
      } else if (remainSec <= 5 && this.avPlayer) {
        this.avPlayer.setVolume(Math.max(0.05, remainSec / 5.0));
      } else {
        const mins = Math.max(1, Math.ceil(remainSec / 60));
        AppStorage.setOrCreate('pl_sleep_label', `${mins} 分钟`);
      }
    }

    // 预加载下一集（在线书源）
    const autoPreload = AppStorage.get<boolean>('set_auto_preload') ?? false;
    if (autoPreload && this.book?.library_type === 'source' && dur > 30 && dur - secs <= 45 && this.index + 1 < this.chapters.length) {
      const nextId = this.chapters[this.index + 1].id;
      if (this.preloadedChapterId !== nextId) {
        this.preloadedChapterId = nextId;
        this.prepareOnlineChapter(nextId).catch(() => {});
      }
    }

    const now = Date.now();
    if (now - this.lastSyncMs > 15000) {
      this.reportProgress(secs);
      this.syncAVSessionState(true);
    }
  }

  togglePlay(): void {
    const playing = AppStorage.get<boolean>('pl_playing') ?? false;
    if (playing) {
      this.pause();
    } else {
      this.resume();
    }
  }

  resume(): void {
    if (!this.avPlayer) {
      return;
    }
    this.avPlayer.setVolume(1.0);
    this.avPlayer.play().catch(() => {});
  }

  pause(): void {
    if (!this.avPlayer) {
      return;
    }
    this.avPlayer.pause().catch(() => {});
    const secs = AppStorage.get<number>('pl_time') ?? 0;
    this.reportProgress(secs);
  }

  next(): void {
    if (this.index + 1 < this.chapters.length) {
      this.load(this.index + 1, 0).catch(() => {});
    }
  }

  previous(): void {
    const cur = AppStorage.get<number>('pl_time') ?? 0;
    if (cur > 5 || this.index === 0) {
      this.seek(0);
    } else {
      this.load(this.index - 1, 0).catch(() => {});
    }
  }

  skip(deltaSec: number): void {
    const cur = AppStorage.get<number>('pl_time') ?? 0;
    const dur = AppStorage.get<number>('pl_duration') ?? 0;
    const target = Math.max(0, dur > 0 ? Math.min(dur, cur + deltaSec) : cur + deltaSec);
    this.seek(target);
  }

  seek(seconds: number): void {
    AppStorage.setOrCreate('pl_time', seconds);
    if (this.avPlayer) {
      this.avPlayer.seek(Math.floor(seconds * 1000));
    }
    this.reportProgress(seconds);
    this.syncAVSessionState(AppStorage.get<boolean>('pl_playing') ?? false);
  }

  setRate(rate: number): void {
    AppStorage.setOrCreate('pl_rate', rate);
    this.applyPlaybackRate(rate);
  }

  private applyPlaybackRate(rate: number): void {
    if (!this.avPlayer) {
      return;
    }
    let speed = media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
    if (rate <= 0.75) {
      speed = media.PlaybackSpeed.SPEED_FORWARD_0_75_X;
    } else if (rate <= 1.0) {
      speed = media.PlaybackSpeed.SPEED_FORWARD_1_00_X;
    } else if (rate <= 1.25) {
      speed = media.PlaybackSpeed.SPEED_FORWARD_1_25_X;
    } else if (rate <= 1.5) {
      speed = media.PlaybackSpeed.SPEED_FORWARD_1_50_X;
    } else if (rate <= 1.75) {
      speed = media.PlaybackSpeed.SPEED_FORWARD_1_75_X;
    } else {
      speed = media.PlaybackSpeed.SPEED_FORWARD_2_00_X;
    }
    try {
      this.avPlayer.setSpeed(speed);
    } catch (_) {
    }
  }

  setSleepMinutes(minutes: number): void {
    this.cancelSleep();
    this.sleepEndMs = Date.now() + minutes * 60 * 1000;
    AppStorage.setOrCreate('pl_sleep_active', true);
    AppStorage.setOrCreate('pl_sleep_label', `${minutes} 分钟`);
    this.sleepTimerId = setTimeout(() => {
      this.cancelSleep();
      this.pause();
    }, minutes * 60 * 1000);
  }

  setSleepEpisodes(episodes: number): void {
    this.cancelSleep();
    this.sleepEpisodes = Math.max(1, episodes);
    AppStorage.setOrCreate('pl_sleep_active', true);
    AppStorage.setOrCreate('pl_sleep_label', this.sleepEpisodes === 1 ? '本章结束' : `${this.sleepEpisodes} 集后`);
  }

  cancelSleep(): void {
    if (this.sleepTimerId >= 0) {
      clearTimeout(this.sleepTimerId);
      this.sleepTimerId = -1;
    }
    this.sleepEndMs = 0;
    this.sleepEpisodes = 0;
    if (this.avPlayer) {
      this.avPlayer.setVolume(1.0);
    }
    AppStorage.setOrCreate('pl_sleep_active', false);
    AppStorage.setOrCreate('pl_sleep_label', '定时');
  }

  async refreshBookmarks(): Promise<void> {
    if (!this.book) {
      return;
    }
    const bookId = this.book.id;
    const p = await APIClient.getInstance().fetch<PageResponse<BookmarkItem>>(
      `/api/bookmarks/books/${bookId}`,
      { 'page_size': '100' }
    );
    if (p && this.book?.id === bookId) {
      this.bookmarks = p.items;
      AppStorage.setOrCreate('pl_bookmark_count', p.items.length);
      this.updateChapterBookmarkDots();
    }
  }

  private updateChapterBookmarkDots(): void {
    if (this.index < 0 || this.index >= this.chapters.length) {
      AppStorage.setOrCreate('pl_chapter_bookmarks', [] as number[]);
      return;
    }
    const cid = this.chapters[this.index].id;
    const positions: number[] = [];
    for (let i = 0; i < this.bookmarks.length; i++) {
      if (this.bookmarks[i].chapter_id === cid) {
        positions.push(this.bookmarks[i].position);
      }
    }
    AppStorage.setOrCreate('pl_chapter_bookmarks', positions);
  }

  toggleCurrentBookFavorite(): void {
    if (!this.book) {
      return;
    }
    const now = !(AppStorage.get<boolean>('pl_book_fav') ?? false);
    AppStorage.setOrCreate('pl_book_fav', now);
    this.book.is_favorite = now;
    const method = now ? http.RequestMethod.POST : http.RequestMethod.DELETE;
    APIClient.getInstance().raw(method, `/api/favorites/${this.book.id}`).catch(() => {});
  }

  private reportProgress(position: number, start?: number): void {
    if (!this.book || this.index < 0 || this.index >= this.chapters.length) {
      return;
    }
    this.lastSyncMs = Date.now();
    const dur = AppStorage.get<number>('pl_duration') ?? 0;
    const body: Record<string, Object> = {
      'book_id': this.book.id,
      'chapter_id': this.chapters[this.index].id,
      'position': position,
      'duration': dur
    };
    if (start !== undefined) {
      body['playback_start'] = start;
    }
    APIClient.getInstance().raw(http.RequestMethod.POST, '/api/progress', undefined, body).catch(() => {});
  }

  private syncAVSessionMetadata(): void {
    if (!this.session || !this.book) {
      return;
    }
    const chTitle = AppStorage.get<string>('pl_chapter_title') ?? '';
    const cover = AppStorage.get<string>('pl_book_cover') ?? '';
    const dur = AppStorage.get<number>('pl_duration') ?? 0;
    const meta: avSession.AVMetadata = {
      assetId: this.chapters[this.index]?.id ?? this.book.id,
      title: chTitle,
      artist: this.book.author ?? bookDisplayTitle(this.book),
      album: bookDisplayTitle(this.book),
      mediaImage: cover.length > 0 ? cover : undefined,
      duration: Math.floor(dur * 1000)
    };
    this.session.setAVMetadata(meta).catch(() => {});
  }

  private syncAVSessionState(playing: boolean): void {
    if (!this.session) {
      return;
    }
    const pos = AppStorage.get<number>('pl_time') ?? 0;
    const rate = AppStorage.get<number>('pl_rate') ?? 1.0;
    const st: avSession.AVPlaybackState = {
      state: playing ? avSession.PlaybackState.PLAYBACK_STATE_PLAY : avSession.PlaybackState.PLAYBACK_STATE_PAUSE,
      position: {
        elapsedTime: Math.floor(pos * 1000),
        updateTime: Date.now()
      },
      speed: rate
    };
    this.session.setAVPlaybackState(st).catch(() => {});
  }

  stop(): void {
    this.cancelSleep();
    if (this.avPlayer) {
      this.avPlayer.reset().catch(() => {});
    }
    this.stopBackgroundTask().catch(() => {});
    this.book = null;
    this.chapters = [];
    this.bookmarks = [];
    AppStorage.setOrCreate('pl_has_book', false);
    AppStorage.setOrCreate('pl_playing', false);
    AppStorage.setOrCreate('pl_show_full', false);
  }

  release(): void {
    this.stop();
    if (this.avPlayer) {
      this.avPlayer.release().catch(() => {});
      this.avPlayer = null;
    }
    if (this.session) {
      this.session.destroy().catch(() => {});
      this.session = null;
    }
  }
}
