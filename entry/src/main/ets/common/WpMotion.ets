/**
 * 动效与触感令牌：全应用统一的时长、曲线、幅度、震动强度。
 *
 * 学习 HarmonyX 的做法：动效不是一个写死的数字，而是一套可切换的预置
 * （轻快 / 标准 / 柔弹 / 低动态）。所有状态变化都从这里取参数，
 * 换预置后整应用的手感一起变，不会出现某个页面还停在旧节奏上。
 */
import { curves } from '@kit.ArkUI';
import { vibrator } from '@kit.SensorServiceKit';

export class WpMotion {
  /** 当前预置：lite / standard / soft / low */
  static preset(): string {
    const v: string | undefined = AppStorage.get<string>('wpMotionPreset');
    return v === undefined ? 'standard' : v;
  }

  /** 是否关闭装饰性动效（低动态） */
  static low(): boolean {
    return WpMotion.preset() === 'low';
  }

  /** 时长系数 */
  private static factor(): number {
    const p: string = WpMotion.preset();
    if (p === 'lite') {
      return 0.72;
    }
    if (p === 'soft') {
      return 1.35;
    }
    if (p === 'low') {
      return 0;
    }
    return 1;
  }

  /** 位移幅度系数 */
  private static amplitude(): number {
    const p: string = WpMotion.preset();
    if (p === 'lite') {
      return 0.6;
    }
    if (p === 'soft') {
      return 1.25;
    }
    if (p === 'low') {
      return 0;
    }
    return 1;
  }

  /** 按压缩放幅度系数 */
  private static pressRatio(): number {
    const p: string = WpMotion.preset();
    if (p === 'lite') {
      return 0.6;
    }
    if (p === 'soft') {
      return 1.35;
    }
    if (p === 'low') {
      return 0;
    }
    return 1;
  }

  /** 按下/抬起等即时反馈 */
  static get instant(): number {
    return WpMotion.low() ? 1 : Math.round(90 * WpMotion.factor());
  }

  /** 小范围位移、淡入 */
  static get quick(): number {
    return WpMotion.low() ? 1 : Math.round(160 * WpMotion.factor());
  }

  /** 常规状态切换 */
  static get base(): number {
    return WpMotion.low() ? 1 : Math.round(240 * WpMotion.factor());
  }

  /** 浮层、整页过渡 */
  static get slow(): number {
    return WpMotion.low() ? 1 : Math.round(340 * WpMotion.factor());
  }

  /** 有回弹的主弹簧（按钮、星标、底栏胶囊） */
  static get spring(): curves.ICurve {
    const p: string = WpMotion.preset();
    if (p === 'lite') {
      return curves.springMotion(0.42, 0.88);
    }
    if (p === 'soft') {
      return curves.springMotion(0.26, 0.72);
    }
    if (p === 'low') {
      return curves.cubicBezierCurve(0.2, 0.0, 1.0, 1.0);
    }
    return curves.springMotion(0.34, 0.82);
  }

  /** 更柔的弹簧（浮层、指示条） */
  static get soft(): curves.ICurve {
    const p: string = WpMotion.preset();
    if (p === 'lite') {
      return curves.springMotion(0.46, 0.92);
    }
    if (p === 'soft') {
      return curves.springMotion(0.32, 0.80);
    }
    if (p === 'low') {
      return curves.cubicBezierCurve(0.2, 0.0, 1.0, 1.0);
    }
    return curves.springMotion(0.42, 0.92);
  }

  /** 强调曲线，用于位移类过渡 */
  static get emphasized(): curves.ICurve {
    if (WpMotion.low()) {
      return curves.cubicBezierCurve(0.2, 0.0, 1.0, 1.0);
    }
    return curves.cubicBezierCurve(0.2, 0.0, 0.0, 1.0);
  }

  /** 底栏收起时的下移距离，随幅度预置一起变 */
  static get drop(): number {
    if (WpMotion.low()) {
      return 60;
    }
    return Math.round(120 * Math.max(0.6, WpMotion.amplitude()));
  }

  /** 按压目标缩放值：把设计值按当前幅度系数收敛到 1 */
  static press(scale: number): number {
    const ratio: number = WpMotion.pressRatio();
    return 1 - (1 - scale) * ratio;
  }
}

export class WpHaptic {
  /** 触感强度：off / light / standard / strong */
  static level(): string {
    const v: string | undefined = AppStorage.get<string>('wpHaptic');
    return v === undefined ? 'standard' : v;
  }

  private static duration(): number {
    const l: string = WpHaptic.level();
    if (l === 'off') {
      return 0;
    }
    if (l === 'light') {
      return 8;
    }
    if (l === 'strong') {
      return 18;
    }
    return 12;
  }

  /** 轻触反馈：保存、切换、开关 */
  static tap(): void {
    const ms: number = WpHaptic.duration();
    if (ms <= 0) {
      return;
    }
    try {
      const effect: vibrator.VibrateTime = { type: 'time', duration: ms };
      const attr: vibrator.VibrateAttribute = { id: 0, usage: 'touch' };
      vibrator.startVibration(effect, attr).catch((): void => {
      });
    } catch (err) {
      // 设备不支持震动时静默降级
    }
  }
}
