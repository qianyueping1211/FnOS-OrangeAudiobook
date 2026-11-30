import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { APIClient, APIError } from './APIClient';
import { LoginResponse } from '../model/Models';

export class AuthStore {
  private static instance: AuthStore;
  private pref: preferences.Preferences | null = null;

  static getInstance(): AuthStore {
    if (!AuthStore.instance) {
      AuthStore.instance = new AuthStore();
    }
    return AuthStore.instance;
  }

  init(context: common.Context): void {
    try {
      this.pref = preferences.getPreferencesSync(context, { name: 'orange_auth' });
      const server = this.pref.getSync('server', '') as string;
      const lastInput = this.pref.getSync('server_input', server) as string;
      const username = this.pref.getSync('username', '') as string;
      const token = this.pref.getSync('token', '') as string;
      const cookie = this.pref.getSync('gateway_cookie', '') as string;

      APIClient.getInstance().baseURL = server;
      APIClient.getInstance().token = token;
      APIClient.getInstance().gatewayCookie = cookie;

      AppStorage.setOrCreate('auth_server', server);
      AppStorage.setOrCreate('auth_last_input', lastInput);
      AppStorage.setOrCreate('auth_username', username);
      AppStorage.setOrCreate('auth_logged_in', token.length > 0 && server.length > 0);
      AppStorage.setOrCreate('auth_gateway_url', '');
    } catch (_) {
      AppStorage.setOrCreate('auth_logged_in', false);
    }
  }

  saveGatewayCookie(cookie: string): void {
    APIClient.getInstance().gatewayCookie = cookie;
    if (this.pref) {
      this.pref.putSync('gateway_cookie', cookie);
      this.pref.flush();
    }
  }

  async login(rawServer: string, username: string, password: string): Promise<string> {
    const trimmedServer = rawServer.trim();
    const trimmedUser = username.trim();
    if (trimmedServer.length === 0) {
      throw new APIError('请输入服务器地址');
    }
    if (trimmedUser.length === 0 || password.length === 0) {
      throw new APIError('请输入用户名和密码');
    }

    const client = APIClient.getInstance();
    const resolved = await client.resolveBase(trimmedServer);
    if (resolved.base.length === 0) {
      throw new APIError('无法连接到服务器：\n' + resolved.report.join('\n'));
    }
    if (resolved.needsGateway) {
      AppStorage.setOrCreate('auth_gateway_url', resolved.base);
      return 'NEED_GATEWAY';
    }

    const oldBase = client.baseURL;
    const oldToken = client.token;
    client.baseURL = resolved.base;
    client.token = '';

    try {
      const body: Record<string, string> = {
        'username': trimmedUser,
        'password': password
      };
      const resp = await client.post<LoginResponse>('/api/auth/login', body);
      client.token = resp.token;
      if (this.pref) {
        this.pref.putSync('server', resolved.base);
        this.pref.putSync('server_input', trimmedServer);
        this.pref.putSync('username', resp.user.username);
        this.pref.putSync('token', resp.token);
        this.pref.flush();
      }
      AppStorage.setOrCreate('auth_server', resolved.base);
      AppStorage.setOrCreate('auth_last_input', trimmedServer);
      AppStorage.setOrCreate('auth_username', resp.user.username);
      AppStorage.setOrCreate('auth_logged_in', true);
      return 'OK';
    } catch (e) {
      client.baseURL = oldBase;
      client.token = oldToken;
      if (e instanceof APIError && (e.status === 400 || e.status === 401)) {
        throw new APIError('听书账号的用户名或密码错误', e.status);
      }
      throw e instanceof Error ? e : new APIError('登录失败');
    }
  }

  async validate(): Promise<void> {
    try {
      const text = await APIClient.getInstance().raw(http.RequestMethod.GET, '/api/me');
      if (APIClient.looksLikeGatewayReject(text)) {
        AppStorage.setOrCreate('auth_gateway_url', APIClient.getInstance().baseURL);
      }
    } catch (e) {
      if (e instanceof APIError && e.status === 401) {
        this.logout();
      }
    }
  }

  logout(): void {
    APIClient.getInstance().token = '';
    if (this.pref) {
      this.pref.deleteSync('token');
      this.pref.flush();
    }
    AppStorage.setOrCreate('auth_logged_in', false);
  }
}
