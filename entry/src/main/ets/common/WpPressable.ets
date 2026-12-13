import { WpMotion } from './WpMotion';

/**
 * 触摸高光：按下时在内容上叠一层斜向高光 + 轻微下沉。
 * 只用系统渐变与属性动画，不加重绘负担；点击语义仍由内容自身承担，
 * 需要整行点击时传 onTap。
 */
@Component
export struct WpPressable {
  @Prop pressedScale: number = 0.985;
  @BuilderParam content: () => void;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;

  build() {
    Stack() {
      Column() {
        this.content()
      }
      .width('100%')

      // 高光：左上来光，压住一半亮度，模拟受光面反射（深色下同样成立）
      Column()
        .width('100%')
        .height('100%')
        .linearGradient({
          angle: 135,
          colors: [['#00FFFFFF', 0.0], ['#1FFFFFFF', 0.42], ['#00FFFFFF', 1.0]]
        })
        .opacity(this.pressed ? 1 : 0)
        .animation({ duration: WpMotion.instant, curve: Curve.Friction })
        .hitTestBehavior(HitTestMode.Transparent)
    }
    .width('100%')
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
