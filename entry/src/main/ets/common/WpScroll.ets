/**
 * 底栏滚动收起：按真实滚动偏移的增量方向判定，不看手指触摸。
 * 参考 HarmonyOS 官方「广场页底部导航栏隐藏/显现」案例：
 * - 忽略单帧微小抖动，同方向滚动累计到阈值才切换；
 * - 向下看新内容时收起，向上回看时更快唤回；
 * - 回到顶部强制展开，巨幅偏移跳变（程序滚动/切换子视图）不当作手势；
 * - 横向手势、不可滚动页面、触底回弹都不会误触发。
 */
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 方向滚动计步器：不依赖具体滚动容器，可被全局底栏和条目工具条复用 */
export class WpScrollMeter {
  /** 向下收起需要累计的真实滚动距离（vp）：比显示阈值大，避免轻碰就藏 */
  private static readonly HIDE_DISTANCE: number = 44;
  /** 向上显示只需一小段回滚，手感更跟手 */
  private static readonly SHOW_DISTANCE: number = 10;
  /** 顶部锁定区：几乎回到顶部时永远保持显示 */
  private static readonly TOP_EDGE: number = 6;
  /** 还没滚离顶部一小段时不允许收起，防止列表轻微回弹误藏 */
  private static readonly HIDE_MIN_OFFSET: number = 24;
  /** 单帧偏移超过此值视为程序跳转，不参与方向累计 */
  private static readonly MAX_GESTURE_STEP: number = 240;

  private dir: number = 0;
  private acc: number = 0;

  reset(): void {
    this.dir = 0;
    this.acc = 0;
  }

  /**
   * 输入本帧滚动增量，返回底栏下一状态。
   * @param hidden 当前是否已收起
   * @param offset 当前绝对偏移（vp），回到顶部时强制显示
   * @param delta 本帧 y 增量（vp）：正数=内容向下滚（看后面），负数=回滚
   */
  next(hidden: boolean, offset: number, delta: number): boolean {
    if (offset <= WpScrollMeter.TOP_EDGE) {
      this.reset();
      return false;
    }
    if (delta === 0) {
      return hidden;
    }
    if (Math.abs(delta) > WpScrollMeter.MAX_GESTURE_STEP) {
      this.reset();
      return hidden;
    }
    const dir: number = delta > 0 ? 1 : -1;
    if (dir !== this.dir) {
      this.dir = dir;
      this.acc = 0;
    }
    this.acc += Math.abs(delta);
    if (!hidden && dir > 0 && offset > WpScrollMeter.HIDE_MIN_OFFSET &&
      this.acc >= WpScrollMeter.HIDE_DISTANCE) {
      this.acc = 0;
      return true;
    }
    if (hidden && dir < 0 && this.acc >= WpScrollMeter.SHOW_DISTANCE) {
      this.acc = 0;
      return false;
    }
    return hidden;
  }
}

export class WpScroll {
  private static meter: WpScrollMeter = new WpScrollMeter();
  /** List 的 onScroll 只给偏移不给增量，这里记上一次偏移换算方向 */
  private static lastOffset: number = -1;
  /** 大标题是否已进入实心态（内容压到标题下面时必须实心，否则文字叠在一起） */
  private static headOn: boolean = false;

  static reset(): void {
    WpScroll.meter.reset();
    WpScroll.lastOffset = -1;
    WpScroll.setHidden(false);
  }

  /**
   * 统一读取 Scroll 的真实绝对偏移，供所有一级页共用。
   * 个别机型 currentOffset 偶尔返回 0，此时退回调用方累计的 fallback。
   */
  static readOffset(scroller: Scroller, fallback: number): number {
    let y: number = fallback;
    try {
      const cur: number = scroller.currentOffset().yOffset;
      if (cur !== 0 || Math.abs(fallback) < 1) {
        y = cur;
      }
    } catch (e) {
    }
    return Math.max(0, y);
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
    const hidden: boolean = AppStorage.get<boolean>('wpTabHide') === true;
    const next: boolean = WpScroll.meter.next(hidden, offset, delta);
    if (next !== hidden) {
      WpScroll.setHidden(next);
    }
  }
}