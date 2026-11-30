export interface UserInfo {
  id: string;
  username: string;
  role?: string;
}

export interface LoginResponse {
  token: string;
  user: UserInfo;
}

export interface Book {
  id: string;
  library_id?: string;
  title?: string;
  author?: string;
  narrator?: string;
  cover_url?: string;
  description?: string;
  library_type?: string;
  is_favorite?: boolean | number;
  created_at?: string;
  progress_percent?: number;
  tags?: string;
  genre?: string;
  year?: number;
  skip_intro?: number;
  skip_outro?: number;
}

export interface Chapter {
  id: string;
  title?: string;
  duration?: number;
  chapter_index?: number;
  is_extra?: number;
  progress_position?: number;
}

export interface RecentItem {
  id?: string;
  book_id: string;
  chapter_id?: string;
  position?: number;
  duration?: number;
  book_title?: string;
  cover_url?: string;
  library_id?: string;
  chapter_title?: string;
  updated_at?: string;
}

export interface PageResponse<T> {
  items: T[];
  total?: number;
  page?: number;
  page_size?: number;
}

export interface BookmarkItem {
  id: string;
  book_id: string;
  chapter_id: string;
  chapter_title?: string;
  chapter_duration?: number;
  position: number;
  note?: string;
  created_at?: string;
}

export interface ActivityBook {
  book_id: string;
  book_title?: string;
  cover_url?: string;
  library_id?: string;
  chapter_count?: number;
  latest_chapter_title?: string;
  latest_position?: number;
}

export interface HistorySummary {
  books?: number;
  chapters?: number;
  position_seconds?: number;
}

export interface LibraryInfo {
  id: string;
  name: string;
  library_type?: string;
}

export interface Series {
  id: string;
  library_id?: string;
  title?: string;
  name?: string;
  author?: string;
  narrator?: string;
  description?: string;
  cover_url?: string;
  books?: Book[];
}

export interface PlaylistItem {
  item_type: string;
  item_id: string;
  book?: Book;
  series?: Series;
}

export interface Playlist {
  id: string;
  title: string;
  description?: string;
  book_ids?: string[];
  books?: Book[];
  items?: PlaylistItem[];
  book_count?: number;
}

export interface OnlineBookItem {
  id: string;
  title?: string;
  author?: string;
  narrator?: string;
  cover_url?: string;
  intro?: string;
  source_id?: string;
}

export interface HomeLayout {
  show_hero: boolean;
  show_stats: boolean;
  show_recommended: boolean;
  show_recent: boolean;
  show_recently_added: boolean;
  show_collections: boolean;
}

export function bookDisplayTitle(b: Book): string {
  return b.title && b.title.length > 0 ? b.title : '未命名';
}

export function bookIsFavorite(b: Book): boolean {
  if (typeof b.is_favorite === 'boolean') {
    return b.is_favorite;
  }
  if (typeof b.is_favorite === 'number') {
    return b.is_favorite !== 0;
  }
  return false;
}

export function bookProgressBadge(b: Book): string {
  if (b.progress_percent === undefined || b.progress_percent === null) {
    return '';
  }
  const n = Math.min(100, Math.max(0, Math.round(b.progress_percent)));
  if (n >= 100) {
    return '已读';
  }
  if (n === 0) {
    return '未读';
  }
  return `${n}%`;
}

export function chapterDisplayTitle(ch: Chapter, index1: number): string {
  return ch.title && ch.title.length > 0 ? ch.title : `第 ${index1} 章`;
}

export function creditDedup(author?: string, narrator?: string): string {
  const a = (author ?? '').trim();
  const n = (narrator ?? '').trim();
  if (a.length > 0 && n.length > 0 && a !== n) {
    return `${a} · ${n}`;
  }
  return a.length > 0 ? a : n;
}

export function playlistCount(p: Playlist): number {
  if (p.book_count !== undefined) {
    return p.book_count;
  }
  if (p.items && p.items.length > 0) {
    return p.items.length;
  }
  if (p.books) {
    return p.books.length;
  }
  return p.book_ids ? p.book_ids.length : 0;
}

export function playlistEntries(p: Playlist): PlaylistItem[] {
  if (p.items && p.items.length > 0) {
    return p.items;
  }
  const books = p.books ?? [];
  const res: PlaylistItem[] = [];
  for (let i = 0; i < books.length; i++) {
    res.push({ item_type: 'book', item_id: books[i].id, book: books[i] });
  }
  return res;
}

export function formatTime(seconds: number): string {
  if (!isFinite(seconds) || seconds < 0) {
    return '0:00';
  }
  const s = Math.floor(seconds);
  const h = Math.floor(s / 3600);
  const m = Math.floor((s % 3600) / 60);
  const sec = s % 60;
  const pad = (v: number): string => (v < 10 ? `0${v}` : `${v}`);
  if (h > 0) {
    return `${h}:${pad(m)}:${pad(sec)}`;
  }
  return `${m}:${pad(sec)}`;
}

export function historySummaryText(s?: HistorySummary): string {
  if (!s) {
    return '最近收听的书和章节';
  }
  const b = s.books ?? 0;
  const c = s.chapters ?? 0;
  const secs = s.position_seconds ?? 0;
  const hours = secs / 3600;
  const time = hours >= 1 ? `约 ${hours.toFixed(1)} 小时` : `约 ${Math.floor(secs / 60)} 分钟`;
  return `最近听过 ${b} 本 / ${c} 章，${time}`;
}
