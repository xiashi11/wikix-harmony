/**
 * 玻璃底座（沉浸光感）：底栏、条目工具条、条目顶栏共用同一套材质。
 *
 * 只用系统原生能力，不画位图：
 *   1. backgroundBlurStyle —— 系统磨砂材质（COMPONENT_THICK + adaptiveColor），底栏/工具条/顶栏同一块材质
 *   2. 顶部辉光 —— 上缘 1/3 白色渐变，制造玻璃厚度的高光
 *   3. 底部沉降 —— 全高暗渐变，避免浅色下糊成死白块
 *   4. 逐边描边 —— 上亮下暗，模拟受光面
 *
 * 注：backgroundEffect() 在本机 API 20 模拟器上实测不渲染，材质统一走 backgroundBlurStyle。
 */
import { uiMaterial } from '@kit.ArkUI';

/** 系统沉浸材质是否可用（API 26+，且设备算力档位支持） */
export function wpImmersiveSupported(): boolean {
  try {
    return uiMaterial.isImmersiveMaterialSupported();
  } catch (e) {
    return false;
  }
}

/** 材质档位 → 系统沉浸材质样式（含阴影/形变/取色策略，设置页换档全局生效） */
export function wpImmersiveMaterial(material: string): uiMaterial.ImmersiveMaterial {
  if (material === 'thin') {
    return new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.THIN });
  }
  if (material === 'thick') {
    return new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.ULTRA_THICK });
  }
  return new uiMaterial.ImmersiveMaterial({ style: uiMaterial.ImmersiveStyle.REGULAR });
}
/** 底栏沉降遮罩：档位越高压得越实，深色另算 */
export function wpBarMask(material: string, dark: boolean): string {
  if (material === 'thin') {
    return dark ? '#33000000' : '#33F1F3F5';
  }
  if (material === 'thick') {
    return dark ? '#8C000000' : '#8CF1F3F5';
  }
  return dark ? '#66000000' : '#5CF1F3F5';
}

/** 材质档位 → 系统沉浸材质样式 */
export function wpImmersiveStyle(material: string): uiMaterial.ImmersiveStyle {
  if (material === 'thin') {
    return uiMaterial.ImmersiveStyle.ULTRA_THIN;
  }
  if (material === 'thick') {
    return uiMaterial.ImmersiveStyle.ULTRA_THICK;
  }
  return uiMaterial.ImmersiveStyle.THIN;
}

@Component
export struct WpGlassPlate {
  /** 圆角，底栏 29 / 工具条 27 / 顶栏 0 */
  @Prop radius: number = 29;
  /** 阴影半径，0 表示不投影（贴边的顶栏） */
  @Prop shadowRadius: number = 26;
  /** 沉降渐变强度：0 关闭，1 标准 */
  @Prop settle: number = 1;
  /** 顶部辉光高度 */
  @Prop glowHeight: number = 20;
  @StorageProp('wpDark') dark: boolean = false;
  /** 材质档位：thin / standard / thick，全局统一，来自设置页 */
  @StorageProp('wpMaterial') material: string = 'standard';
  /** 走系统沉浸材质（折射 + 边缘流光 + 点光源）而不是背景磨砂；仅 API 26+ 且在生效范围内可用 */
  @Prop immersive: boolean = false;

  /** 档位 → 系统磨砂材质。档位只影响"厚度"，四层层次不变 */
  private blurStyle(): BlurStyle {
    if (this.material === 'thin') {
      return BlurStyle.COMPONENT_THIN;
    }
    if (this.material === 'thick') {
      return BlurStyle.COMPONENT_ULTRA_THICK;
    }
    return BlurStyle.COMPONENT_THICK;
  }

  private topColor(): string {
    return this.dark ? '#3DFFFFFF' : '#66FFFFFF';
  }

  private sideColor(): string {
    return this.dark ? '#1FFFFFFF' : '#26FFFFFF';
  }

  private bottomColor(): string {
    return this.dark ? '#0FFFFFFF' : '#14FFFFFF';
  }

  build() {
    if (this.immersive) {
      // 系统沉浸材质：材质滤镜、折射、边缘高光、阴影由系统合成，不再叠自绘高光（会发脏）
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(this.radius)
        .systemMaterial(wpImmersiveMaterial(this.material))
        .hitTestBehavior(HitTestMode.Transparent)
    } else {
      Stack() {
      // 1. 系统背景模糊 + 底色：API 26 起 backgroundEffect 支持可调模糊/饱和/亮度，
      // 比固定档位的 backgroundBlurStyle 更接近系统材质；渲染不出来时退化为半透明底色。
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(this.radius)
        .backgroundColor($r('app.color.wp_tabbar'))
        .backgroundEffect({
          radius: this.dark ? 34 : 30,
          saturation: 1.15,
          brightness: this.dark ? 0.9 : 1.04,
          color: this.dark ? '#66000000' : '#66FFFFFF'
        })
        .shadow(this.shadowRadius > 0
          ? { radius: this.shadowRadius, color: $r('app.color.wp_shadow'), offsetY: 8 }
          : { radius: 0, color: Color.Transparent })

      // 2. 顶部辉光
      Column()
        .width('100%')
        .height(this.glowHeight)
        .borderRadius({ topLeft: this.radius, topRight: this.radius })
        .linearGradient({
          angle: 180,
          colors: [[this.dark ? '#1FFFFFFF' : '#2EFFFFFF', 0.0], ['#00FFFFFF', 1.0]]
        })

      // 3. 底部沉降
      if (this.settle > 0) {
        Column()
          .width('100%')
          .height('100%')
          .borderRadius(this.radius)
          .linearGradient({
            angle: 180,
            colors: [['#00000000', 0.7], [this.dark ? '#26000000' : '#14000000', 1.0]]
          })
          .opacity(this.settle)
      }

      // 4. 逐边高光描边
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(this.radius)
        .border({
          width: 1,
          color: {
            top: this.topColor(),
            left: this.sideColor(),
            right: this.sideColor(),
            bottom: this.bottomColor()
          }
        })
      }
      .width('100%')
      .height('100%')
      .hitTestBehavior(HitTestMode.Transparent)
    }
  }
}
