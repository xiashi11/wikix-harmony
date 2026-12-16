/**
 * 底栏滚动收起：按手指滑动方向判定，不依赖各滚动容器回调语义。
 * 手指向上滑（看后面的内容）超过 110vp → 收起底栏；
 * 手指向下滑超过 32vp 或回到顶部 → 立刻恢复。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';

export class WpScroll {
  private static startY: number = 0;
  private static tracking: boolean = false;
  /** 大标题是否已进入实心态（内容压到标题下面时必须实心，否则文字叠在一起） */
  private static headOn: boolean = false;

  static reset(): void {
    WpScroll.startY = 0;
    WpScroll.tracking = false;
    AppStorage.setOrCreate('wpTabHide', false);
  }

  /**
   * 大标题实心开关：各页自己累计滚动量，越过阈值广播一次。
   * 系统沉浸材质在模拟器上不采样滚动内容，标题会跟正文叠字，所以这里按滚动位置换实心底。
   */
  static headSolid(solid: boolean): void {
    if (solid !== WpScroll.headOn) {
      WpScroll.headOn = solid;
      AppStorage.setOrCreate('wpHeadSolid', solid);
    }
  }

  static clearHead(): void {
    WpScroll.headSolid(false);
  }

  /** 只观察，不消费手势 */
  static track(event: TouchEvent): void {
    if (event.touches.length === 0) {
      return;
    }
    const y: number = event.touches[0].y;
    if (event.type === TouchType.Down) {
      WpScroll.startY = y;
      WpScroll.tracking = true;
      return;
    }
    if (event.type !== TouchType.Move || !WpScroll.tracking) {
      return;
    }
    const dy: number = WpScroll.startY - y;
    const hidden: boolean = AppStorage.get<boolean>('wpTabHide') === true;
    if (!hidden && dy > 110) {
      AppStorage.setOrCreate('wpTabHide', true);
      hilog.info(0x0000, 'WpScroll', 'collapse dy=%{public}d', Math.round(dy));
      WpScroll.startY = y;
    } else if (hidden && dy < -32) {
      AppStorage.setOrCreate('wpTabHide', false);
      hilog.info(0x0000, 'WpScroll', 'expand dy=%{public}d', Math.round(dy));
      WpScroll.startY = y;
    }
  }
}
