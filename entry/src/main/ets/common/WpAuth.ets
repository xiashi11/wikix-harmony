import { http } from '@kit.NetworkKit';
import { WpHttp, WpResponse } from './WpHttp';
import { WpStore } from '../model/WpStore';
import { WpApi } from '../model/WpApi';
import { hilog } from '@kit.PerformanceAnalysisKit';

const WP_AUTH_TAG: string = 'WpAuth';

/**
 * 维基账号会话。
 *
 * MediaWiki 桌面版的 action=login 对普通账号已经关闭，唯一不需要注册 OAuth 应用、
 * 又能在 API 里长期用的是「机器人密码」（Special:BotPasswords 生成，用户名写成 用户@标签）。
 * 这里就按这条路实现：拿 logintoken → 提交 → 用 userinfo 复核身份，会话 cookie 落偏好文件。
 * 写操作（编辑 / 监视 / 讨论）再用 csrf token。
 */
export class WpAuth {
  /** 账号站点：跟内容语言走，zh → zh.wikipedia.org */
  static host: string = 'zh.wikipedia.org';
  /** 已登录用户名，空串表示匿名 */
  static user: string = '';
  /** 登录名（可能带 @标签） */
  static account: string = '';
  private static cookies: Record<string, string> = {};
  private static csrfCache: string = '';
  /** clientlogin 的登录令牌（两步验证续提交时要用） */
  private static loginToken: string = '';
  private static pendingAccount: string = '';

  static signedIn(): boolean {
    return WpAuth.user.length > 0;
  }

  static base(): string {
    return 'https://' + WpAuth.host;
  }

  /** 登录站点跟随内容语言（en → en.wikipedia.org），换语言后需要重新登录 */
  static syncHost(lang: string): void {
    const want: string = lang.length > 0 ? lang : 'zh';
    const next: string = want + '.wikipedia.org';
    if (next !== WpAuth.host) {
      WpAuth.host = next;
      WpAuth.user = '';
      WpAuth.account = '';
      WpAuth.cookies = {};
      WpAuth.csrfCache = '';
      WpAuth.persist();
    }
  }

  static load(): void {
    const host: string = WpStore.readRaw('authHost', '');
    if (host.length > 0) {
      WpAuth.host = host;
    }
    WpAuth.user = WpStore.readRaw('authUser', '');
    WpAuth.account = WpStore.readRaw('authAccount', '');
    WpAuth.cookies = {};
    const raw: string = WpStore.readRaw('authCookies', '');
    if (raw.length > 0) {
      try {
        WpAuth.cookies = JSON.parse(raw) as Record<string, string>;
      } catch (err) {
        WpAuth.cookies = {};
      }
    }
  }

  static async persist(): Promise<void> {
    await WpStore.writeRaw('authHost', WpAuth.host);
    await WpStore.writeRaw('authUser', WpAuth.user);
    await WpStore.writeRaw('authAccount', WpAuth.account);
    await WpStore.writeRaw('authCookies', JSON.stringify(WpAuth.cookies));
  }

  static async signOut(): Promise<void> {
    WpAuth.user = '';
    WpAuth.account = '';
    WpAuth.cookies = {};
    WpAuth.csrfCache = '';
    await WpAuth.persist();
    AppStorage.setOrCreate('wpAuthUser', '');
  }

  private static cookieHeader(): string {
    const parts: string[] = [];
    const keys: string[] = Object.keys(WpAuth.cookies);
    for (const k of keys) {
      parts.push(k + '=' + WpAuth.cookies[k]);
    }
    return parts.join('; ');
  }

  /** 把 Set-Cookie 原文吃进 cookie 罐（只取 name=value，属性忽略） */
  private static eat(cookies: string[]): void {
    for (const one of cookies) {
      const semi: number = one.indexOf(';');
      const pair: string = semi > 0 ? one.substring(0, semi) : one;
      const eq: number = pair.indexOf('=');
      if (eq <= 0) {
        continue;
      }
      const name: string = pair.substring(0, eq).trim();
      const value: string = pair.substring(eq + 1).trim();
      if (name.length === 0) {
        continue;
      }
      if (value.length > 0) {
        WpAuth.cookies[name] = value;
      }
    }
  }

  static async apiGet(params: string): Promise<string> {
    const url: string = WpAuth.base() + '/w/api.php?' + params;
    const headers: Record<string, string> = {};
    const ck: string = WpAuth.cookieHeader();
    if (ck.length > 0) {
      headers['Cookie'] = ck;
    }
    const resp: WpResponse = await WpHttp.call(http.RequestMethod.GET, url, headers, '');
    WpAuth.eat(resp.cookies);
    return resp.body;
  }

  static async apiPost(form: string): Promise<string> {
    const url: string = WpAuth.base() + '/w/api.php';
    const headers: Record<string, string> = {};
    const ck: string = WpAuth.cookieHeader();
    if (ck.length > 0) {
      headers['Cookie'] = ck;
    }
    const resp: WpResponse = await WpHttp.call(http.RequestMethod.POST, url, headers, form);
    WpAuth.eat(resp.cookies);
    return resp.body;
  }

  /** 从 API 返回里直接抠某个字符串字段（token 里有 +、\、% 等字符，正则按引号边界取） */
  private static field(raw: string, key: string): string {
    if (raw.length === 0) {
      return '';
    }
    const m: RegExpMatchArray | null = raw.match(new RegExp('"' + key + '"\\s*:\\s*"([^"]*)"'));
    if (m === null || m.length < 2) {
      return '';
    }
    // token 里的 \ 在 JSON 中是双写的，不还原就会带着反斜杠发出去，服务器判 badtoken
    return m[1].replace(/\\\\/g, '\\').replace(/\\"/g, '"').replace(/\\\//g, '/');
  }

  /** 登录：成功返回空串，失败返回给用户看的原因 */
  static async signIn(name: string, password: string): Promise<string> {
    const user: string = name.trim();
    const pass: string = password.trim();
    if (user.length === 0 || pass.length === 0) {
      return '请填写用户名与密码';
    }
    WpAuth.user = '';
    WpAuth.cookies = {};
    WpAuth.csrfCache = '';
    const tokenRaw: string = await WpAuth.apiGet('action=query&meta=tokens&type=login&format=json&formatversion=2');
    const loginToken: string = WpAuth.field(tokenRaw, 'logintoken');
    if (loginToken.length === 0) {
      return '取不到登录令牌，多半是网络或代理没通';
    }
    const form: string = 'action=login&format=json&formatversion=2' +
      '&lgname=' + encodeURIComponent(user) +
      '&lgpassword=' + encodeURIComponent(pass) +
      '&lgtoken=' + encodeURIComponent(loginToken);
    const raw: string = await WpAuth.apiPost(form);
    const result: string = WpAuth.field(raw, 'result');
    if (result !== 'Success') {
      return WpAuth.explain(result, raw);
    }
    const me: string = await WpAuth.whoami();
    if (me.length === 0) {
      return '登录请求通过了，但会话没有建立：机器人密码的账号名要写成「用户名@标签」';
    }
    WpAuth.user = me;
    WpAuth.account = user;
    await WpAuth.persist();
    AppStorage.setOrCreate('wpAuthUser', me);
    hilog.info(0x0101, WP_AUTH_TAG, 'signed in as %{public}s', me);
    return '';
  }

  private static explain(result: string, raw: string): string {
    if (result === 'WrongPass' || result === 'WrongPassword') {
      return '密码不对。普通账号请到 Special:BotPasswords 生成机器人密码，不要直接填登录密码';
    }
    if (result === 'NotExists') {
      return '这个账号在 ' + WpAuth.host + ' 上不存在';
    }
    if (result === 'Throttled') {
      return '尝试太频繁，被限流了，过几分钟再试';
    }
    if (result === 'NeedToken') {
      return '登录令牌已过期，请再点一次登录';
    }
    if (result === 'Blocked') {
      return '该账号已被封禁，无法登录';
    }
    if (result.length === 0) {
      return '没有收到登录响应，请检查网络或代理（' + WpAuth.host + '）';
    }
    return '登录失败：' + result;
  }

  /**
   * 主账号密码登录：走 action=clientlogin（官方给主账号留的安全通道）。
   * 成功后同一套 cookie / csrf 逻辑照旧；账号开了两步验证时返回 'NEED_OATH'，再调 signInOath 补码。
   */
  static async signInClient(name: string, password: string): Promise<string> {
    const user: string = name.trim();
    const pass: string = password.trim();
    if (user.length === 0 || pass.length === 0) {
      return '请填写用户名与密码';
    }
    WpAuth.user = '';
    WpAuth.cookies = {};
    WpAuth.csrfCache = '';
    WpAuth.pendingAccount = user;
    const tokenRaw: string = await WpAuth.apiGet('action=query&meta=tokens&type=login&format=json&formatversion=2');
    const loginToken: string = WpAuth.field(tokenRaw, 'logintoken');
    if (loginToken.length === 0) {
      return '取不到登录令牌，多半是网络或代理没通';
    }
    WpAuth.loginToken = loginToken;
    const form: string = 'action=clientlogin&format=json&formatversion=2' +
      '&username=' + encodeURIComponent(user) +
      '&password=' + encodeURIComponent(pass) +
      '&logintoken=' + encodeURIComponent(loginToken) +
      '&loginreturnurl=' + encodeURIComponent(WpAuth.base() + '/');
    return await WpAuth.finishClientLogin(form);
  }

  /** 两步验证（或验证码挑战）的第二段提交 */
  static async signInOath(code: string): Promise<string> {
    const otp: string = code.trim();
    if (otp.length === 0) {
      return '请输入验证码';
    }
    if (WpAuth.loginToken.length === 0) {
      return '登录会话已过期，请重新输入账号密码';
    }
    const form: string = 'action=clientlogin&format=json&formatversion=2' +
      '&OATHToken=' + encodeURIComponent(otp) +
      '&logintoken=' + encodeURIComponent(WpAuth.loginToken) +
      '&logincontinue=1';
    return await WpAuth.finishClientLogin(form);
  }

  private static async finishClientLogin(form: string): Promise<string> {
    const raw: string = await WpAuth.apiPost(form);
    if (raw.length === 0) {
      return '没有收到登录响应，请检查网络或代理（' + WpAuth.host + '）';
    }
    const status: string = WpAuth.field(raw, 'status');
    if (status === 'PASS') {
      const me: string = await WpAuth.whoami();
      if (me.length === 0) {
        return '登录请求通过了，但会话没建立，请再试一次';
      }
      WpAuth.user = me;
      WpAuth.account = WpAuth.pendingAccount;
      WpAuth.loginToken = '';
      await WpAuth.persist();
      AppStorage.setOrCreate('wpAuthUser', me);
      hilog.info(0x0101, WP_AUTH_TAG, 'clientlogin ok as %{public}s', me);
      return '';
    }
    if (status === 'UI') {
      // 还需要一次交互：两步验证码 / 验证码
      return 'NEED_OATH';
    }
    // FAIL：把服务器给的原因原样显示，MediaWiki 会按界面语言返回中文
    const message: string = WpAuth.field(raw, 'message');
    if (message.length > 0) {
      return message.replace(/<[^>]*>/g, '');
    }
    return status.length > 0 ? ('登录失败：' + status) : '登录失败，请检查账号密码';
  }

  /** 复核身份：返回用户名，匿名或失败返回空串 */
  static async whoami(): Promise<string> {
    const raw: string = await WpAuth.apiGet('action=query&meta=userinfo&format=json&formatversion=2');
    if (raw.length === 0) {
      return '';
    }
    const at: number = raw.indexOf('"userinfo"');
    const seg: string = at >= 0 ? raw.substring(at, Math.min(raw.length, at + 600)) : raw;
    const anon: RegExpMatchArray | null = seg.match(/"anon"\s*:/);
    if (anon !== null) {
      return '';
    }
    return WpAuth.field(seg, 'name');
  }

  /** 写操作要的 csrf token（一次登录内复用） */
  static async csrf(): Promise<string> {
    if (WpAuth.csrfCache.length > 0) {
      return WpAuth.csrfCache;
    }
    const raw: string = await WpAuth.apiGet('action=query&meta=tokens&type=csrf&format=json&formatversion=2');
    const token: string = WpAuth.field(raw, 'csrftoken');
    if (token.length > 0) {
      WpAuth.csrfCache = token;
    }
    return token;
  }

  /** 机器人密码的生成入口（系统浏览器打开），登录页给用户一键过去 */
  static botPasswordUrl(): string {
    return WpAuth.base() + '/wiki/Special:BotPasswords';
  }

  static apiBaseHost(): string {
    return WpApi.baseUrl('zh');
  }
}