/**
 * 全局字号：读系统字体缩放（设置 → 显示和亮度 → 字体大小），
 * 关键界面文本按比例放大/缩小；正文另有独立滑杆，二者叠加。
 * 取值 0.85–1.6，避免系统极端档位把布局撑破。
 */
export class WpFont {
  static scale: number = 1;

  static init(systemScale: number | undefined): void {
    let s: number = systemScale !== undefined && systemScale > 0 ? systemScale : 1;
    if (s < 0.85) {
      s = 0.85;
    }
    if (s > 1.6) {
      s = 1.6;
    }
    WpFont.scale = s;
    AppStorage.setOrCreate('wpSysFont', s);
  }

  /** 按系统缩放换算字号 */
  static s(size: number): number {
    return Math.round(size * WpFont.scale * 10) / 10;
  }
}
