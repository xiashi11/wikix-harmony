import { WpMotion } from './WpMotion';
import { wpImmersiveMaterial } from './WpGlass';

/**
 * 按压载体：不自己画任何高光。
 *
 * 按压反馈全部由系统沉浸材质给出：
 *   - systemMaterial(ImmersiveMaterial)：按压弹性形变（interactive）、材质内的点光源（lightEffect）、
 *     系统按算力自动降级；厚度档位沿用设置页的口径
 *   - 不再叠手搓径向光斑：那种"跟着手指跑的一团光"读字时很碍眼
 * hitTest 保持透明，点击语义仍归内容自己。
 */
@Component
export struct WpPressable {
  @Prop pressedScale: number = 0.985;
  /** 材质档位：默认轻薄（列表行、卡片都用这一档） */
  @Prop material: string = 'thin';
  @Prop radius: number = 12;
  @BuilderParam content: () => void;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        this.content()
      }
      .width('100%')

      // 系统沉浸材质：按下时才显形，弹性形变与局部点光源都由系统合成
      Column()
        .width('100%')
        .height('100%')
        .borderRadius(this.radius)
        .systemMaterial(wpImmersiveMaterial(this.material))
        .visibility(this.pressed ? Visibility.Visible : Visibility.None)
        .animation({ duration: WpMotion.instant, curve: Curve.Friction })
        .hitTestBehavior(HitTestMode.None)
    }
    .width('100%')
    .clip(true)
    .scale({
      x: this.pressed ? WpMotion.press(this.pressedScale) : 1,
      y: this.pressed ? WpMotion.press(this.pressedScale) : 1
    })
    .animation({ duration: WpMotion.instant, curve: Curve.Friction })
    .onTouch((event: TouchEvent) => {
      if (event.type === TouchType.Down) {
        this.pressed = true;
      } else if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
        this.pressed = false;
      }
    })
    .onClick(() => {
      this.onTap();
    })
  }
}
