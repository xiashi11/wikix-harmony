import { common, Want } from '@kit.AbilityKit';
import { WpNav } from '../common/WpNav';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpAuth } from '../common/WpAuth';
import { WpWiki } from '../model/WpWiki';
import { WpHaptic } from '../common/WpMotion';
import { WpStore } from '../model/WpStore';
import { WpArticleParam } from '../model/WpModels';

/**
 * 账号页（A1）。
 *
 * 官方两端用 OAuth 登录；MediaWiki 侧唯一「不用先注册 OAuth 消费者、又能在 API 里长期使用」的
 * 凭据是机器人密码（Special:BotPasswords）。这里按这条路做：用户名写 用户@标签，密码填生成的串。
 */
@Component
export struct WpLoginPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @StorageProp('wpLang') lang: string = 'zh';
  @State user: string = '';
  @State account: string = '';
  @State password: string = '';
  @State busy: boolean = false;
  @State msg: string = '';
  @State syncMsg: string = '';
  /** password = 主账号密码（clientlogin）；bot = 机器人密码 */
  @State mode: string = 'password';
  /** 账号需要额外验证（两步验证 / 邮箱验证码） */
  @State needOath: boolean = false;
  @State oath: string = '';
  @State oathLabel: string = '验证码';
  @State oathHint: string = '请输入收到的验证码';
  /** 上次同步时间（持久化，空串表示从没同步过） */
  @State lastSync: string = '';

  aboutToAppear(): void {
    WpAuth.load();
    WpAuth.syncHost(this.lang);
    this.user = WpAuth.user;
    this.account = WpAuth.account;
    this.lastSync = WpLoginPage.agoText(WpStore.readStringSync('lastSyncAt', ''));
  }

  @Builder
  header() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Text('账号')
        .fontSize(18)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
        .letterSpacing(-0.3)
        .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 16, right: 16 })
    .alignItems(VerticalAlign.Center)
  }

  private openBotPage(): void {
    try {
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const want: Want = {
        action: 'ohos.want.action.viewData',
        entities: ['entity.system.browsable'],
        uri: WpAuth.botPasswordUrl()
      };
      ctx.startAbility(want);
    } catch (err) {
      this.msg = '打不开浏览器，请手动访问 ' + WpAuth.botPasswordUrl();
    }
  }

  private async doLogin(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.msg = '正在登录…';
    let err: string = '';
    try {
      if (this.mode === 'bot') {
        err = await WpAuth.signIn(this.account, this.password);
      } else if (this.needOath) {
        err = await WpAuth.signInOath(this.oath);
      } else {
        err = await WpAuth.signInClient(this.account, this.password);
      }
    } catch (e) {
      err = '登录出错：' + JSON.stringify(e);
    } finally {
      this.busy = false;
    }
    if (err === 'NEED_OATH') {
      this.needOath = true;
      this.oath = '';
      const email: boolean = WpAuth.challengeIsEmail();
      this.oathLabel = email ? '邮箱验证码' : '两步验证码';
      this.oathHint = email ? '输入邮箱收到的验证码' : '输入验证器上的验证码';
      const prompt: string = WpAuth.challengePrompt();
      this.msg = prompt.length > 0 ? prompt
        : (email ? '验证码已发送到你的邮箱，请查看邮件后输入' : '这个账号开了两步验证，请输入验证器上的 6 位验证码');
      return;
    }
    if (err.length > 0) {
      this.msg = err;
      this.user = '';
      return;
    }
    this.needOath = false;
    this.oath = '';
    this.user = WpAuth.user;
    this.password = '';
    this.msg = '';
    this.syncMsg = '已登录：' + this.user + '，正在同步阅读列表…';
    WpHaptic.tap();
    // 登录完自动同步一次：拉回账号里的，并把本机独有的推上去
    let pulled: number = -1;
    let pushed: number = -1;
    try {
      pulled = await WpWiki.pullLists();
      pushed = await WpWiki.pushLists();
    } catch (e) {
      this.syncMsg = '已登录：' + this.user + '；同步出错，请稍后手动同步';
      return;
    }
    if (pulled < 0 && pushed < 0) {
      this.syncMsg = '已登录：' + this.user + '；同步失败，请检查网络或代理后重试';
    } else {
      this.syncMsg = '已登录：' + this.user + '；拉回 ' + Math.max(pulled, 0).toString() +
        ' 个条目，上传 ' + Math.max(pushed, 0).toString() + ' 个条目';
      const stamp: string = Date.now().toString();
      await WpStore.writeRaw('lastSyncAt', stamp);
      this.lastSync = WpLoginPage.agoText(stamp);
    }
  }

  private async doLogout(): Promise<void> {
    await WpAuth.signOut();
    this.user = '';
    this.account = '';
    this.password = '';
    this.syncMsg = '';
    this.msg = '';
  }

  /** 双向同步：先拉回账号里的，再把本机独有的推上去；结果与时间都落到界面上 */
  private async doSync(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.syncMsg = '正在同步阅读列表…';
    const pulled: number = await WpWiki.pullLists();
    const pushed: number = await WpWiki.pushLists();
    this.busy = false;
    if (pulled < 0 && pushed < 0) {
      this.syncMsg = '同步失败：请确认已登录、网络与代理正常';
      WpHaptic.tap();
      return;
    }
    const stamp: string = Date.now().toString();
    await WpStore.writeRaw('lastSyncAt', stamp);
    this.lastSync = WpLoginPage.agoText(stamp);
    this.syncMsg = '拉回 ' + pulled.toString() + ' 个条目，上传 ' + pushed.toString() + ' 个条目';
    WpHaptic.tap();
  }

  /** 把同步时间戳说成人话：刚刚 / N 分钟前 / N 小时前 / N 天前 */
  private static agoText(stamp: string): string {
    const at: number = Number.parseInt(stamp, 10);
    // 0 / 空 / 非法都按「还没同步过」处理，别算成 1970 年
    if (Number.isNaN(at) || at <= 0) {
      return '';
    }
    const diff: number = Date.now() - at;
    if (diff < 60000) {
      return '刚刚';
    }
    const min: number = Math.floor(diff / 60000);
    if (min < 60) {
      return min.toString() + ' 分钟前';
    }
    const hour: number = Math.floor(min / 60);
    if (hour < 24) {
      return hour.toString() + ' 小时前';
    }
    return Math.floor(hour / 24).toString() + ' 天前';
  }

  private pad(v: number): string {
    return v < 10 ? ('0' + v.toString()) : v.toString();
  }

  private async doPush(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.syncMsg = '正在上传本地阅读列表…';
    const n: number = await WpWiki.pushLists();
    this.busy = false;
    this.syncMsg = n < 0 ? '上传失败：请确认已登录、网络与代理正常'
      : ('已上传 ' + n.toString() + ' 个条目到账号');
    WpHaptic.tap();
  }

  private async doPull(): Promise<void> {
    if (this.busy) {
      return;
    }
    this.busy = true;
    this.syncMsg = '正在从账号拉取…';
    const n: number = await WpWiki.pullLists();
    this.busy = false;
    this.syncMsg = n < 0 ? '拉取失败：请确认已登录、网络与代理正常'
      : (n === 0 ? '账号上没有新的条目' : ('已拉回 ' + n.toString() + ' 个条目'));
    WpHaptic.tap();
  }

  @Builder
  modeChip(label: string, value: string) {
    Text(label)
      .fontSize(14)
      .fontWeight(this.mode === value ? FontWeight.Medium : FontWeight.Normal)
      .fontColor(this.mode === value ? $r('sys.color.font_primary') : $r('sys.color.font_secondary'))
      .textAlign(TextAlign.Center)
      .layoutWeight(1)
      .height(36)
      .borderRadius(10)
      .backgroundColor(this.mode === value ? $r('sys.color.comp_background_list_card') : Color.Transparent)
      .onClick(() => {
        if (this.mode === value) {
          return;
        }
        this.mode = value;
        this.needOath = false;
        this.oath = '';
        this.msg = '';
      })
  }

  @Builder
  fieldLabel(text: string) {
    Text(text)
      .fontSize(12)
      .fontColor($r('sys.color.font_secondary'))
      .width('100%')
      .margin({ top: 16, bottom: 6 })
  }

  @Builder
  accountLink(icon: string, title: string, subtitle: string, action: () => void) {
    Row({ space: 12 }) {
      WpIcon({ iconName: icon, iconSize: 20, iconColor: $r('sys.color.font_secondary') })
      Column({ space: 2 }) {
        Text(title)
          .fontSize(16)
          .fontColor($r('sys.color.font_primary'))
        Text(subtitle)
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
      WpIcon({ iconName: 'chevronRight', iconSize: 16, iconColor: $r('sys.color.font_tertiary') })
    }
    .width('100%')
    .padding(16)
    .alignItems(VerticalAlign.Center)
    .onClick(() => {
      action();
    })
  }

  build() {
    NavDestination() {
      Scroll() {
        Column() {
          Column().width('100%').height(56 + this.topInset + 8)

          if (this.user.length > 0) {
            // ── 已登录 ──
            Row({ space: 14 }) {
              Stack({ alignContent: Alignment.Center }) {
                Column()
                  .width(48)
                  .height(48)
                  .borderRadius(24)
                  .backgroundColor($r('app.color.wp_brand_soft'))
                Text(this.user.substring(0, 1).toUpperCase())
                  .fontSize(20)
                  .fontWeight(FontWeight.Bold)
                  .fontColor($r('app.color.wp_brand'))
              }
              .width(48)
              .height(48)
              Column({ space: 3 }) {
                Text(this.user)
                  .fontSize(17)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('sys.color.font_primary'))
                Text(WpAuth.host)
                  .fontSize(12)
                  .fontColor($r('sys.color.font_secondary'))
              }
              .alignItems(HorizontalAlign.Start)
              .layoutWeight(1)
            }
            .width('100%')
            .padding(16)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .alignItems(VerticalAlign.Center)

            Text('阅读列表同步')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .margin({ top: 22, bottom: 8 })

            Column() {
              Row({ space: 12 }) {
                WpIcon({
                  iconName: 'refresh',
                  iconSize: 20,
                  iconColor: this.busy ? $r('sys.color.font_tertiary') : $r('sys.color.font_secondary')
                })
                Column({ space: 3 }) {
                  Text(this.busy ? '正在同步…' : '立即同步')
                    .fontSize(16)
                    .fontColor($r('sys.color.font_primary'))
                  Text(this.lastSync.length > 0
                    ? ('上次同步：' + this.lastSync + '，点一下重新同步')
                    : '两个方向一起做：先拉回账号里的列表，再把本机独有的推上去')
                    .fontSize(12)
                    .fontColor($r('sys.color.font_secondary'))
                }
                .alignItems(HorizontalAlign.Start)
                .layoutWeight(1)
                if (!this.busy) {
                  WpIcon({ iconName: 'chevronRight', iconSize: 16, iconColor: $r('sys.color.font_tertiary') })
                }
              }
              .width('100%')
              .padding(16)
              .alignItems(VerticalAlign.Center)
              .onClick(() => {
                this.doSync();
              })
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .clip(true)

            if (this.syncMsg.length > 0) {
              Text(this.syncMsg)
                .fontSize(12)
                .lineHeight(18)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
                .margin({ top: 10 })
            }

            Text('账号与协作')
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
              .width('100%')
              .margin({ top: 22, bottom: 8 })

            Column() {
              this.accountLink('list', '我的贡献', '查看你在本维基的编辑记录', () => {
                WpNav.openContributions();
              })
              Divider()
                .strokeWidth(0.5)
                .color($r('sys.color.comp_divider'))
                .margin({ left: 48 })
              this.accountLink('person', '用户页', 'User:' + this.user, () => {
                WpNav.openArticle(new WpArticleParam('User:' + this.user, this.lang, '', ''));
              })
              Divider()
                .strokeWidth(0.5)
                .color($r('sys.color.comp_divider'))
                .margin({ left: 48 })
              this.accountLink('character', '用户讨论', 'User talk:' + this.user, () => {
                WpNav.openArticle(new WpArticleParam('User talk:' + this.user, this.lang, '', ''));
              })
            }
            .width('100%')
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_list_card'))
            .clip(true)

            Button('退出登录')
              .width('100%')
              .height(46)
              .fontSize(15)
              .fontColor($r('sys.color.warning'))
              .backgroundColor($r('sys.color.comp_background_list_card'))
              .borderRadius(23)
              .margin({ top: 24 })
              .onClick(() => {
                this.doLogout();
              })
          } else {
            // ── 未登录 ──
            Column({ space: 8 }) {
              Text('登录后可以做什么')
                .fontSize(15)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('sys.color.font_primary'))
                .width('100%')
              Text('· 阅读列表在设备之间同步\n· 编辑条目、参与讨论页\n· 监视条目，查看贡献、用户页与用户讨论')
                .fontSize(13)
                .lineHeight(22)
                .fontColor($r('sys.color.font_secondary'))
                .width('100%')
            }
            .width('100%')
            .padding(16)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .alignItems(HorizontalAlign.Start)

            Row() {
              this.modeChip('账号密码', 'password')
              this.modeChip('机器人密码', 'bot')
            }
            .width('100%')
            .padding(3)
            .borderRadius(13)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .margin({ top: 16 })

            this.fieldLabel('用户名')
            TextInput({
              placeholder: this.mode === 'bot' ? '用户名@标签，例如 Example@wikix' : '维基百科用户名',
              text: this.account
            })
              .height(46)
              .fontSize(15)
              .borderRadius(12)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .onChange((v: string) => {
                this.account = v;
              })

            this.fieldLabel(this.mode === 'bot' ? '机器人密码' : '密码')
            TextInput({
              placeholder: this.mode === 'bot' ? 'Special:BotPasswords 生成的那串密码' : '维基百科登录密码',
              text: this.password
            })
              .type(InputType.Password)
              .height(46)
              .fontSize(15)
              .borderRadius(12)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .onChange((v: string) => {
                this.password = v;
              })

            if (this.needOath) {
              this.fieldLabel(this.oathLabel)
              TextInput({ placeholder: this.oathHint, text: this.oath })
                .height(46)
                .fontSize(15)
                .borderRadius(12)
                .type(InputType.Normal)
                .backgroundColor($r('sys.color.comp_background_tertiary'))
                .onChange((v: string) => {
                  this.oath = v;
                })
            }

            Button(this.busy ? '请稍候…' : (this.needOath ? '验证并登录' : '登录'))
              .width('100%')
              .height(48)
              .fontSize(16)
              .fontColor($r('app.color.wp_on_brand'))
              .backgroundColor($r('app.color.wp_brand'))
              .borderRadius(24)
              .margin({ top: 20 })
              .enabled(!this.busy)
              .onClick(() => {
                this.doLogin();
              })

            if (this.msg.length > 0) {
              Text(this.msg)
                .fontSize(13)
                .lineHeight(19)
                .fontColor(this.msg === '正在登录…' || this.needOath
                  ? $r('sys.color.font_secondary') : $r('sys.color.warning'))
                .width('100%')
                .margin({ top: 10 })
            }

            Column() {
              Row({ space: 10 }) {
                WpIcon({ iconName: 'info', iconSize: 18, iconColor: $r('sys.color.font_tertiary') })
                Text(this.mode === 'bot'
                  ? '机器人密码在 Special:BotPasswords 生成，权限可以只给「编辑」，泄露了也能随时吊销，不影响主账号。'
                  : '用的是维基百科的账号密码，走官方 clientlogin 通道。开了两步验证的账号会多一步验证码；登录成功会给你的邮箱发一封「新设备登录」提醒，随后自动同步账号里的阅读列表。')
                  .fontSize(12)
                  .lineHeight(19)
                  .fontColor($r('sys.color.font_secondary'))
                  .layoutWeight(1)
              }
              .width('100%')
              .alignItems(VerticalAlign.Top)

              // 只有选了机器人密码模式才给这个入口，走账号密码登录时不出现
              if (this.mode === 'bot') {
                Text('去生成机器人密码')
                  .fontSize(14)
                  .fontWeight(FontWeight.Medium)
                  .fontColor($r('app.color.wp_brand'))
                  .margin({ top: 12 })
                  .onClick(() => {
                    this.openBotPage();
                  })
              }
            }
            .width('100%')
            .padding(16)
            .borderRadius(18)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .alignItems(HorizontalAlign.Start)
            .margin({ top: 18 })
          }

          Column().height(this.bottomInset + 40)
        }
        .width('100%')
      }
      .layoutWeight(1)
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .width('100%')
      .padding({ left: 16, right: 16 })
    }
    .title(this.header(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .onShown(() => {
      AppStorage.setOrCreate('wpDetailOpen', true);
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
    .backgroundColor($r('sys.color.background_primary'))
  }
}
