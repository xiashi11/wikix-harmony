/**
 * 附近条目：定位 → geosearch → 列表。
 * 定位走系统 Location Kit（首次弹权限），条目检索走维基 geosearch 接口。
 * 不提供地图视图：Map Kit 的底图需要签名包与开发者后台开通服务，未开通时只剩空白容器，
 * 与其留一个空壳，不如把这条路径收掉。
 */
import { geoLocationManager } from '@kit.LocationKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { LengthMetrics } from '@kit.ArkUI';
import { WpApi, WpGeoItem } from '../model/WpApi';
import { WpStore } from '../model/WpStore';
import { WpArticleParam } from '../model/WpModels';
import { WpNav } from '../common/WpNav';
import { WpArticleRow, WpEmptyView, WpSkeletonBlock } from '../components/WpCommon';
import { WpBackButton, WpIcon } from '../common/WpIcon';
import { wpImmersiveMaterial } from '../common/WpGlass';
import { WpHaptic } from '../common/WpMotion';

const PERMS: Permissions[] = ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'];

interface WpCity {
  name: string;
  lat: number;
  lon: number;
}

/** 定位不可用（模拟器 / 关闭了系统定位）时的手动地点，对应官方 Nearby 页的「更换地点」 */
const CITIES: WpCity[] = [
  { name: '北京', lat: 39.9042, lon: 116.4074 },
  { name: '上海', lat: 31.2304, lon: 121.4737 },
  { name: '广州', lat: 23.1291, lon: 113.2644 },
  { name: '深圳', lat: 22.5431, lon: 114.0579 },
  { name: '郑州', lat: 34.7466, lon: 113.6254 },
  { name: '西安', lat: 34.3416, lon: 108.9398 },
  { name: '成都', lat: 30.5728, lon: 104.0668 },
  { name: '乌鲁木齐', lat: 43.8256, lon: 87.6168 },
  { name: '杭州', lat: 30.2741, lon: 120.1551 },
  { name: '香港', lat: 22.3193, lon: 114.1694 },
  { name: '台北', lat: 25.033, lon: 121.5654 },
  { name: '东京', lat: 35.6762, lon: 139.6503 },
  { name: '伦敦', lat: 51.5074, lon: -0.1278 },
  { name: '纽约', lat: 40.7128, lon: -74.006 }
];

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
  @State showCityPicker: boolean = false;
  private lang: string = WpStore.lang;

  aboutToAppear(): void {
    this.start();
  }

  private distLabel(meters: number): string {
    if (meters < 100) {
      return '不足 100 米';
    }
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
        this.errorText = '未授予定位权限。可以用右上角的手动地点，或者到系统设置里允许定位。';
        return;
      }
      const loc: geoLocationManager.Location = await geoLocationManager.getCurrentLocation({
        priority: geoLocationManager.LocationRequestPriority.FIRST_FIX,
        scenario: geoLocationManager.LocationRequestScenario.UNSET,
        maxAccuracy: 0,
        timeoutMs: 8000
      });
      await this.loadAt(loc.latitude, loc.longitude, '当前定位');
    } catch (err) {
      this.locating = false;
      this.loading = false;
      const code: number = (err as BusinessError).code;
      this.errorText = code === 3301100
        ? '系统定位服务已关闭。可以点顶部的地点自己选一个城市，或到系统设置里打开定位。'
        : '暂时拿不到当前位置（错误码 ' + code.toString() + '），可以手动选个地点。';
    }
  }

  /** 以给定坐标检索周边条目；label 是顶栏显示的来源说明 */
  private async loadAt(lat: number, lon: number, label: string): Promise<void> {
    this.errorText = '';
    this.placeLabel = label;
    this.locating = false;
    this.loading = true;
    try {
      this.items = await WpApi.nearby(this.lang, lat, lon, 10000, 20);
    } catch (err) {
      this.items = [];
    }
    this.loading = false;
    if (this.items.length === 0) {
      this.errorText = '周边 10 公里内没有检索到条目，可以换个地点再试。';
    }
  }

  @Builder
  topBar() {
    Row({ space: 10 }) {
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
          .fontColor($r('sys.color.font_primary'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(this.placeLabel.length > 0 ? this.placeLabel + ' · 10 公里内' : '尚未确定地点')
          .fontSize(11)
          .fontColor($r('sys.color.font_secondary'))
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)
    }
    .width('100%')
    .height(56 + this.topInset)
    .padding({ top: this.topInset, left: 6, right: 10 })
    .alignItems(VerticalAlign.Center)
  }

  private useCity(city: WpCity): void {
    this.showCityPicker = false;
    this.loadAt(city.lat, city.lon, city.name);
  }

  @Builder
  citySheet() {
    Column({ space: 0 }) {
      Row() {
        Text('选择地点')
          .fontSize(17)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_primary'))
        Blank()
        Text('取消')
          .fontSize(14)
          .fontColor($r('app.color.wp_brand'))
          .onClick(() => {
            this.showCityPicker = false;
          })
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 4, bottom: 10 })

      Text('以该坐标为圆心，检索 10 公里内的百科条目。定位不可用时也能用。')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
        .padding({ left: 20, right: 20, bottom: 14 })

      Scroll() {
        Flex({ wrap: FlexWrap.Wrap, space: { main: LengthMetrics.vp(8), cross: LengthMetrics.vp(8) } }) {
          ForEach(CITIES, (city: WpCity) => {
            Text(city.name)
              .fontSize(14)
              .fontColor($r('sys.color.font_primary'))
              .padding({ left: 16, right: 16, top: 9, bottom: 9 })
              .borderRadius(18)
              .backgroundColor($r('sys.color.comp_background_tertiary'))
              .onClick(() => {
                WpHaptic.tap();
                this.useCity(city);
              })
          }, (city: WpCity) => city.name)
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 20, right: 20 })
      .scrollBar(BarState.Off)
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding({ bottom: this.bottomInset + 12 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  listPane() {
    List({ space: 0 }) {
      ListItem() {
        Column().width('100%').height(56 + this.topInset + 44)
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

  /** 内容区顶部的地点条：系统标题栏不接点击，把「更换地点」放在内容层 */
  @Builder
  locationBar() {
    Row({ space: 6 }) {
      WpIcon({ iconName: 'pin', iconSize: 14, iconColor: $r('app.color.wp_brand') })
      Text(this.placeLabel.length > 0 ? this.placeLabel : '选择地点')
        .fontSize(13)
        .fontColor($r('app.color.wp_brand'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)
      Text('更换')
        .fontSize(12)
        .fontColor($r('app.color.wp_brand'))
      WpIcon({ iconName: 'chevronDown', iconSize: 10, iconColor: $r('app.color.wp_brand') })
    }
    .width('100%')
    .height(40)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      this.showCityPicker = true;
    })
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
              .fontColor($r('sys.color.font_secondary'))
          }
          .width('100%')
          .height('100%')
          .padding({ left: 16, right: 16, top: 56 + this.topInset + 52 })
        } else if (this.items.length === 0) {
          Column() {
            Column().width('100%').height(56 + this.topInset)
            Column() {
              WpEmptyView({ emptyTitle: '没有找到附近条目', emptyHint: this.errorText })
            }
            .width('100%')
            .layoutWeight(1)
            .justifyContent(FlexAlign.Center)
          }
          .width('100%')
          .height('100%')
        } else {
          this.listPane()
        }

        Column() {
          Column().width('100%').height(56 + this.topInset)
          this.locationBar()
        }
        .width('100%')
        .backgroundColor($r('sys.color.background_primary'))
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('sys.color.background_primary'))
      .bindSheet($$this.showCityPicker, this.citySheet(), {
        height: SheetSize.MEDIUM,
        dragBar: true,
        showClose: false,
        backgroundColor: $r('sys.color.background_primary')
      })
    }
    .title(this.topBar(), {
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
  }
}