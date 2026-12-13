/**
 * 附近条目：定位 → geosearch → 按距离排序的条目列表。
 * 定位走系统 Location Kit（首次弹权限），失败时给出明确原因与重试入口。
 */
import { geoLocationManager } from '@kit.LocationKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { WpApi, WpGeoItem } from '../model/WpApi';
import { WpStore } from '../model/WpStore';
import { WpArticleParam } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpArticleRow, WpEmptyView, WpSkeletonBlock } from '../components/WpCommon';
import { WpBackButton } from '../common/WpIcon';
import { uiMaterial } from '@kit.ArkUI';
import { wpImmersiveMaterial } from '../common/WpGlass';

const PERMS: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];

@Component
export struct WpNearbyPage {
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @StorageProp('wpMaterial') material: string = 'standard';
  @State locating: boolean = true;
  @State loading: boolean = false;
  @State items: WpGeoItem[] = [];
  @State errorText: string = '';
  @State placeLabel: string = '';
  private lang: string = WpStore.lang;

  aboutToAppear(): void {
    this.start();
  }

  private distLabel(meters: number): string {
    if (meters < 1000) {
      return Math.round(meters).toString() + ' 米';
    }
    return (Math.round(meters / 100) / 10).toString() + ' 公里';
  }

  private async start(): Promise<void> {
    this.locating = true;
    this.errorText = '';
    const ctx: common.UIAbilityContext = getContext(this) as common.UIAbilityContext;
    try {
      const at: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
      const res = await at.requestPermissionsFromUser(ctx, PERMS);
      const granted: boolean = res.authResults.length > 0 && res.authResults[res.authResults.length - 1] === 0;
      if (!granted) {
        this.locating = false;
        this.errorText = '未授予定位权限。附近条目需要用当前位置检索周边百科条目。';
        return;
      }
      const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation({
        priority: geoLocationManager.LocationRequestPriority.FIRST_FIX,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
        maxAccuracy: 0,
        timeoutMs: 8000
      });
      this.placeLabel = loc.latitude.toFixed(3) + ', ' + loc.longitude.toFixed(3);
      this.locating = false;
      this.loading = true;
      this.items = await WpApi.nearby(this.lang, loc.latitude, loc.longitude, 10000, 20);
      this.loading = false;
      if (this.items.length === 0) {
        this.errorText = '周边 10 公里内没有检索到条目，可以换个位置再试。';
      }
    } catch (err) {
      this.locating = false;
      this.loading = false;
      const code: number = (err as BusinessError).code;
      this.errorText = code === 3301100
        ? '系统定位服务已关闭，请在设置中打开定位后重试。'
        : '暂时拿不到当前位置（错误码 ' + code.toString() + '），可稍后重试。';
    }
  }

  @Builder
  topBar() {
    Row({ space: 14 }) {
      WpBackButton({
        onBack: () => {
          WpNav.back();
        }
      })
      Column({ space: 1 }) {
        Text('附近条目')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .letterSpacing(-0.3)
          .fontColor($r('app.color.wp_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        if (this.placeLabel.length > 0) {
          Text('坐标 ' + this.placeLabel + ' · 半径 10 公里')
            .fontSize(11)
            .fontColor($r('app.color.wp_text_tertiary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      Text('重试')
        .fontSize(14)
        .fontColor($r('app.color.wp_brand'))
        .padding({ left: 8, right: 8, top: 6, bottom: 6 })
        .onClick(() => {
          this.items = [];
          this.start();
        })
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 6, right: 10 })
    .alignItems(VerticalAlign.Center)
  }

  build() {
    NavDestination() {
      Stack({ alignContent: Alignment.Top }) {
        if (this.locating || this.loading) {
          Column({ space: 12 }) {
            WpSkeletonBlock({ blockHeight: 76, blockRadius: 16 })
            WpSkeletonBlock({ blockHeight: 76, blockRadius: 16 })
            WpSkeletonBlock({ blockHeight: 76, blockRadius: 16 })
            Text(this.locating ? '正在获取当前位置…' : '正在检索周边条目…')
              .fontSize(12)
              .fontColor($r('app.color.wp_text_tertiary'))
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16, top: 56 + this.topInset + 12 })
        } else if (this.items.length === 0) {
          WpEmptyView({ emptyTitle: '没有找到附近条目', emptyHint: this.errorText })
            .width('100%')
            .height('100%')
        } else {
          List({ space: 0 }) {
            ListItem() {
              Column().width('100%').height(56 + this.topInset)
            }
            ForEach(this.items, (item: WpGeoItem) => {
              ListItem() {
                WpArticleRow({
                  rowTitle: item.title,
                  rowSubtitle: this.distLabel(item.dist),
                  rowDescription: item.desc,
                  rowThumb: WpApi.imageUrl(item.thumb),
                  onTap: () => {
                    WpNav.openArticle(new WpArticleParam(item.title, this.lang, item.desc, item.thumb));
                  }
                })
              }
            }, (item: WpGeoItem) => item.title + '|' + item.dist.toString())
            ListItem() {
              Column().height(this.bottomInset + 16)
            }
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16 })
          .scrollBar(BarState.Off)
          .edgeEffect(EdgeEffect.Spring)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.wp_bg'))
    }
    .title(this.topBar(), {
      barStyle: BarStyle.STACK,
      scrollEffectOptions: { scrollEffectType: ScrollEffectType.GRADUAL_BLUR },
      systemMaterial: wpImmersiveMaterial(this.material)
    })
    .hideBackButton(true)
    .systemTransition(NavigationSystemTransitionType.SLIDE_RIGHT)
  }
}


