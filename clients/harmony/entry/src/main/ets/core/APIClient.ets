import { http } from '@kit.NetworkKit';

export interface ResolveResult {
  base: string;
  needsGateway: boolean;
  report: string[];
}

export class APIError extends Error {
  status: number;

  constructor(message: string, status: number = 0) {
    super(message);
    this.status = status;
  }
}

export class APIClient {
  private static instance: APIClient;
  baseURL: string = '';
  token: string = '';
  gatewayCookie: string = '';

  static getInstance(): APIClient {
    if (!APIClient.instance) {
      APIClient.instance = new APIClient();
    }
    return APIClient.instance;
  }

  static normalize(raw: string): string {
    let s = raw.trim();
    if (s.length === 0) {
      return '';
    }
    const lower = s.toLowerCase();
    if (!lower.startsWith('http://') && !lower.startsWith('https://')) {
      s = 'http://' + s;
    }
    while (s.endsWith('/')) {
      s = s.substring(0, s.length - 1);
    }
    return s;
  }

  static looksLikeGatewayReject(body: string): boolean {
    const trimmed = body.trim().toLowerCase();
    return trimmed === 'invalid token' || trimmed.includes('invalid token') || trimmed.startsWith('<!doctype html');
  }

  makeURL(path: string, query?: Record<string, string>): string {
    let url = this.baseURL + path;
    if (query) {
      const keys = Object.keys(query).sort();
      const parts: string[] = [];
      for (let i = 0; i < keys.length; i++) {
        const k = keys[i];
        const v = query[k];
        if (v !== undefined) {
          parts.push(`${encodeURIComponent(k)}=${encodeURIComponent(v)}`);
        }
      }
      if (parts.length > 0) {
        url += (url.includes('?') ? '&' : '?') + parts.join('&');
      }
    }
    return url;
  }

  streamURL(chapterId: string): string {
    const q: Record<string, string> = {};
    if (this.token.length > 0) {
      q['token'] = this.token;
    }
    return this.makeURL(`/api/stream/${chapterId}`, q);
  }

  coverURL(cover?: string, libraryId?: string, bookId?: string, width?: number): string {
    if (!cover || cover.length === 0) {
      return '';
    }
    if (cover.startsWith('http') && !cover.includes('#referer=')) {
      return cover;
    }
    if (!libraryId && !cover.startsWith('http')) {
      return this.baseURL + (cover.startsWith('/') ? cover : '/' + cover);
    }
    const q: Record<string, string> = { 'path': cover };
    if (libraryId) {
      q['library_id'] = libraryId;
    }
    if (bookId) {
      q['book_id'] = bookId;
    }
    if (width) {
      q['w'] = `${width}`;
    }
    if (this.token.length > 0) {
      q['token'] = this.token;
    }
    return this.makeURL('/api/proxy/cover', q);
  }

  async raw(method: http.RequestMethod, path: string, query?: Record<string, string>, body?: Object): Promise<string> {
    if (this.baseURL.length === 0) {
      throw new APIError('服务器地址无效', 0);
    }
    const url = this.makeURL(path, query);
    const req = http.createHttp();
    const header: Record<string, string> = {};
    if (this.token.length > 0) {
      header['Authorization'] = `Bearer ${this.token}`;
    }
    if (this.gatewayCookie.length > 0) {
      header['Cookie'] = this.gatewayCookie;
    }
    let extraData: string | undefined = undefined;
    if (body !== undefined) {
      header['Content-Type'] = 'application/json';
      extraData = JSON.stringify(body);
    }
    try {
      const resp = await req.request(url, {
        method: method,
        header: header,
        extraData: extraData,
        connectTimeout: 15000,
        readTimeout: 25000,
        expectDataType: http.HttpDataType.STRING
      });
      const text = typeof resp.result === 'string' ? resp.result : '';
      if (resp.responseCode < 200 || resp.responseCode >= 300) {
        throw new APIError(this.extractErrorMessage(text, resp.responseCode), resp.responseCode);
      }
      return text;
    } catch (e) {
      if (e instanceof APIError) {
        throw e;
      }
      throw new APIError('无法连接服务器，请检查网络或地址', 0);
    } finally {
      req.destroy();
    }
  }

  private extractErrorMessage(text: string, status: number): string {
    try {
      const obj = JSON.parse(text) as Record<string, Object>;
      if (typeof obj['error'] === 'string' && (obj['error'] as string).length > 0) {
        return obj['error'] as string;
      }
      if (typeof obj['message'] === 'string' && (obj['message'] as string).length > 0) {
        return obj['message'] as string;
      }
    } catch (_) {
    }
    return `请求失败（${status}）`;
  }

  async get<T>(path: string, query?: Record<string, string>): Promise<T> {
    const text = await this.raw(http.RequestMethod.GET, path, query);
    return JSON.parse(text) as T;
  }

  async post<T>(path: string, body: Object): Promise<T> {
    const text = await this.raw(http.RequestMethod.POST, path, undefined, body);
    return JSON.parse(text) as T;
  }

  async fetch<T>(path: string, query?: Record<string, string>): Promise<T | null> {
    try {
      return await this.get<T>(path, query);
    } catch (_) {
      return null;
    }
  }

  /// 自动识别直连端口 / 飞牛网关（/app/ting-reader）与 http/https
  async resolveBase(rawInput: string): Promise<ResolveResult> {
    const normalized = APIClient.normalize(rawInput);
    const report: string[] = [];
    if (normalized.length === 0) {
      return { base: '', needsGateway: false, report: ['地址为空'] };
    }
    const candidates: string[] = [];
    const hasScheme = rawInput.trim().toLowerCase().startsWith('http://') || rawInput.trim().toLowerCase().startsWith('https://');
    if (hasScheme) {
      candidates.push(normalized);
      if (!normalized.endsWith('/app/ting-reader')) {
        candidates.push(normalized + '/app/ting-reader');
      }
    } else {
      const host = normalized.replace(/^http:\/\//, '');
      candidates.push(`https://${host}/app/ting-reader`);
      candidates.push(`http://${host}/app/ting-reader`);
      candidates.push(`https://${host}`);
      candidates.push(`http://${host}`);
    }

    for (let i = 0; i < candidates.length; i++) {
      const base = candidates[i];
      const probe = http.createHttp();
      const header: Record<string, string> = {};
      if (this.gatewayCookie.length > 0) {
        header['Cookie'] = this.gatewayCookie;
      }
      try {
        const resp = await probe.request(`${base}/api/health`, {
          method: http.RequestMethod.GET,
          header: header,
          connectTimeout: 6000,
          readTimeout: 6000,
          expectDataType: http.HttpDataType.STRING
        });
        const txt = typeof resp.result === 'string' ? resp.result : '';
        if (resp.responseCode === 200) {
          if (APIClient.looksLikeGatewayReject(txt)) {
            report.push(`${base} -> 飞牛网关需要登录`);
            return { base: base, needsGateway: true, report: report };
          }
          if (txt.trim().startsWith('{')) {
            report.push(`${base} -> OK`);
            return { base: base, needsGateway: false, report: report };
          }
        }
        report.push(`${base} -> HTTP ${resp.responseCode}`);
      } catch (_) {
        report.push(`${base} -> 连接失败`);
      } finally {
        probe.destroy();
      }
    }
    return { base: '', needsGateway: false, report: report };
  }
}
