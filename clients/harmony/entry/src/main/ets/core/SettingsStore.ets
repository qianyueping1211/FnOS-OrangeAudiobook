import { http } from '@kit.NetworkKit';
import { APIClient } from './APIClient';
import { Book, LibraryInfo, RecentItem } from '../model/Models';

export class SettingsStore {
  private static instance: SettingsStore;
  sourceLibraryIds: Set<string> = new Set();

  static getInstance(): SettingsStore {
    if (!SettingsStore.instance) {
      SettingsStore.instance = new SettingsStore();
      AppStorage.setOrCreate('set_speed', 1.0);
      AppStorage.setOrCreate('set_auto_preload', false);
      AppStorage.setOrCreate('set_progress', true);
      AppStorage.setOrCreate('set_online_books', true);
      AppStorage.setOrCreate('set_library_id', '');
      AppStorage.setOrCreate('set_sort_by', 'createdAt');
      AppStorage.setOrCreate('set_view_mode', 'grid');
      AppStorage.setOrCreate('set_cover_shape', 'square');
      AppStorage.setOrCreate('set_skip_back', 15);
      AppStorage.setOrCreate('set_skip_forward', 30);
      AppStorage.setOrCreate('set_player_visual', 'vinyl');
    }
    return SettingsStore.instance;
  }

  async load(): Promise<void> {
    try {
      const text = await APIClient.getInstance().raw(http.RequestMethod.GET, '/api/settings');
      const obj = JSON.parse(text) as Record<string, Object>;
      const extra = (obj['settings_json'] as Record<string, Object>) ?? {};

      const pick = (k: string): Object | undefined => {
        if (obj[k] !== undefined && obj[k] !== null) {
          return obj[k];
        }
        if (extra[k] !== undefined && extra[k] !== null) {
          return extra[k];
        }
        return undefined;
      };

      const speed = pick('playback_speed');
      if (typeof speed === 'number' && speed > 0) {
        AppStorage.setOrCreate('set_speed', speed);
      }
      const preload = pick('auto_preload');
      if (typeof preload === 'boolean') {
        AppStorage.setOrCreate('set_auto_preload', preload);
      }
      const prog = pick('bookshelf_progress_enabled');
      if (typeof prog === 'boolean') {
        AppStorage.setOrCreate('set_progress', prog);
      }
      const online = pick('online_books_enabled');
      if (typeof online === 'boolean') {
        AppStorage.setOrCreate('set_online_books', online);
      }
      const lib = pick('bookshelf_library_id');
      if (typeof lib === 'string') {
        AppStorage.setOrCreate('set_library_id', lib);
      }
      const sort = pick('bookshelf_sort_by');
      if (typeof sort === 'string') {
        AppStorage.setOrCreate('set_sort_by', sort);
      }
      const view = pick('bookshelf_view_mode');
      if (typeof view === 'string') {
        AppStorage.setOrCreate('set_view_mode', view === 'list' ? 'list' : 'grid');
      }
      const shape = pick('bookshelf_cover_shape');
      if (typeof shape === 'string') {
        AppStorage.setOrCreate('set_cover_shape', shape === 'rect' ? 'rect' : 'square');
      }
      await this.loadSourceLibraries();
    } catch (_) {
    }
  }

  async loadSourceLibraries(): Promise<void> {
    const libs = await APIClient.getInstance().fetch<LibraryInfo[]>('/api/libraries');
    if (libs) {
      const ids = new Set<string>();
      for (let i = 0; i < libs.length; i++) {
        if (libs[i].library_type === 'source') {
          ids.add(libs[i].id);
        }
      }
      this.sourceLibraryIds = ids;
    }
  }

  isOnline(libraryType?: string, libraryId?: string): boolean {
    if (libraryType === 'source') {
      return true;
    }
    if (libraryId) {
      return this.sourceLibraryIds.has(libraryId);
    }
    return false;
  }

  isHiddenBook(b: Book): boolean {
    const onlineEnabled = AppStorage.get<boolean>('set_online_books') ?? true;
    return !onlineEnabled && this.isOnline(b.library_type, b.library_id);
  }

  isHiddenRecent(r: RecentItem): boolean {
    const onlineEnabled = AppStorage.get<boolean>('set_online_books') ?? true;
    return !onlineEnabled && this.isOnline(undefined, r.library_id);
  }

  private save(patch: Record<string, Object>): void {
    APIClient.getInstance().raw(http.RequestMethod.POST, '/api/settings', undefined, patch).catch(() => {});
  }

  setSpeed(v: number): void {
    AppStorage.setOrCreate('set_speed', v);
    this.save({ 'playback_speed': v });
  }

  setAutoPreload(v: boolean): void {
    AppStorage.setOrCreate('set_auto_preload', v);
    this.save({ 'auto_preload': v });
  }

  setProgress(v: boolean): void {
    AppStorage.setOrCreate('set_progress', v);
    this.save({ 'bookshelf_progress_enabled': v });
  }

  setOnlineBooks(v: boolean): void {
    AppStorage.setOrCreate('set_online_books', v);
    this.save({ 'online_books_enabled': v });
  }

  setLibrary(v: string): void {
    AppStorage.setOrCreate('set_library_id', v);
    this.save({ 'bookshelf_library_id': v });
  }

  setSort(v: string): void {
    AppStorage.setOrCreate('set_sort_by', v);
    this.save({ 'bookshelf_sort_by': v });
  }

  setViewMode(v: string): void {
    AppStorage.setOrCreate('set_view_mode', v);
    this.save({ 'bookshelf_view_mode': v });
  }

  setCoverShape(v: string): void {
    AppStorage.setOrCreate('set_cover_shape', v);
    this.save({ 'bookshelf_cover_shape': v });
  }
}
