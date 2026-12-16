/**
 * 底栏滚动收起：按真实滚动偏移的增量方向判定，不看手指触摸。
 * 内容向下滚动（看后面的内容）累计超过阈值 → 收起；
 * 向上回滚超过较小阈值、或回到顶部 → 展开。
 * 横向手势、不可滚动页面、触底回弹都不会误触发。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';

export class WpScroll {
  /** 方向累计量（vp）：同一方向连续滚动才累加，反向清零 */
  private static dirAcc: number = 0;
  private static lastDir: number = 0;
  /** List 的 onScroll 只给偏移不给增量，这里记上一次偏移换算方向 */
  private static lastOffset: number = -1;
  /** 大标题是否已进入实心态（内容压到标题下面时必须实心，否则文字叠在一起） */
  private static headOn: boolean = false;

  static reset(): void {
    WpScroll.dirAcc = 0;
    WpScroll.lastDir = 0;
    WpScroll.lastOffset = -1;
    AppStorage.setOrCreate('wpTabHide', false);
  }

  /** 只有绝对偏移的滚动容器（List）用这个；切页签/切子视图时 reset */
  static observe(offset: number): void {
    const delta: number = WpScroll.lastOffset < 0 ? 0 : offset - WpScroll.lastOffset;
    WpScroll.lastOffset = offset;
    WpScroll.onScroll(offset, delta);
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

  private static setHidden(hidden: boolean): void {
    if ((AppStorage.get<boolean>('wpTabHide') === true) === hidden) {
      return;
    }
    AppStorage.setOrCreate('wpTabHide', hidden);
    hilog.info(0x0000, 'WpScroll', hidden ? 'collapse' : 'expand');
  }

  /**
   * 在 Scroll / List 的 onScroll 里调用。
   * @param offset 当前绝对滚动偏移（vp），回到顶部时强制展开
   * @param delta 本次 onScroll 的 yOffset 增量（vp）：正数=内容向下滚，负数=回滚
   */
  static onScroll(offset: number, delta: number): void {
    if (offset <= 4) {
      WpScroll.dirAcc = 0;
      WpScroll.lastDir = 0;
      WpScroll.setHidden(false);
      return;
    }
    if (delta === 0) {
      return;
    }
    const dir: number = delta > 0 ? 1 : -1;
    if (dir !== WpScroll.lastDir) {
      WpScroll.dirAcc = 0;
      WpScroll.lastDir = dir;
    }
    WpScroll.dirAcc += Math.abs(delta);
    const hidden: boolean = AppStorage.get<boolean>('wpTabHide') === true;
    if (!hidden && dir > 0 && WpScroll.dirAcc >= 32) {
      WpScroll.dirAcc = 0;
      WpScroll.setHidden(true);
    } else if (hidden && dir < 0 && WpScroll.dirAcc >= 14) {
      WpScroll.dirAcc = 0;
      WpScroll.setHidden(false);
    }
  }
}