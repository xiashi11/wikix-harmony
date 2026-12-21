/**
 * 沉浸光感材质映射：所有栏面共用一套档位。
 *
 * 只用系统原生物质，不画位图：
 *   - systemMaterial（ImmersiveMaterial）由系统合成毛玻璃、折射、边缘高光、点光源、阴影与按压形变
 *   - 档位五级：ultraThin / thin / standard / thick / ultraThick → ImmersiveStyle 五个厚度
 *   - 计算力档（EXQUISITE / GENTLE / SMOOTH / ADAPTIVE）由系统按设备性能选择，应用只读取、不写
 *
 * 兼容旧值：thin / standard / thick 为历史设置，映射不变。
 */
import { uiMaterial } from '@kit.ArkUI';

/** 五档 key 与中文标签，设置页、材质页共用 */
export const WP_MAT_KEYS: string[] = ['ultraThin', 'thin', 'standard', 'thick', 'ultraThick'];
export const WP_MAT_LABELS: string[] = ['极薄', '轻薄', '标准', '厚重', '极厚'];

/** 系统沉浸材质是否可用（API 26+，且设备算力档位支持） */
export function wpImmersiveSupported(): boolean {
  try {
    return uiMaterial.isImmersiveMaterialSupported();
  } catch (e) {
    return false;
  }
}

/**
 * 设备真实算力档（只读）：EXQUISITE / GENTLE / SMOOTH。
 * ADAPTIVE 不是系统档位，而是应用侧的「交给系统自动选」；
 * 这里直接读系统值，读不到就按 GENTLE 处理（宁可少开光效，也不让低端机硬扛）。
 */
export function wpComputeLevel(): string {
  try {
    const level: uiMaterial.MaterialLevel = uiMaterial.getGlobalMaterialLevel();
    if (level === uiMaterial.MaterialLevel.EXQUISITE) {
      return 'EXQUISITE';
    }
    if (level === uiMaterial.MaterialLevel.SMOOTH) {
      return 'SMOOTH';
    }
    return 'GENTLE';
  } catch (e) {
    return 'GENTLE';
  }
}

/** 算力档中文说明，设置页与材质页共用 */
export function wpComputeLabel(): string {
  const level: string = wpComputeLevel();
  if (level === 'EXQUISITE') {
    return 'EXQUISITE · 高算力：全量光效（点光源 + 材质流光 + 投影）';
  }
  if (level === 'SMOOTH') {
    return 'SMOOTH · 低算力：仅保留磨砂与按压形变，关闭点光源';
  }
  return 'GENTLE · 中算力：点光源与投影降一级，仍保留流光';
}

/** 沉浸光感强度 0–100（应用侧）。系统只有全局开关、没有数值，这里按 balabala 的做法自查 */
export function wpGlassStrength(): number {
  const v: number | undefined = AppStorage.get<number>('wpGlassStrength');
  if (v === undefined) {
    return 70;
  }
  return Math.max(0, Math.min(100, v));
}

/** 光感强度文案：弱 / 标准 / 强 */
export function wpStrengthLabel(strength: number): string {
  if (strength <= 0) {
    return '关闭';
  }
  if (strength < 40) {
    return '弱';
  }
  if (strength <= 80) {
    return '标准';
  }
  return '强';
}

/** 智能反色开关（应用侧）。系统语义：只有薄材质才吃得住反色，厚档反色会把文字压灰 */
export function wpSmartInvert(): boolean {
  const v: boolean | undefined = AppStorage.get<boolean>('wpSmartInvert');
  return v === undefined ? true : v;
}

/**
 * 当前这一面会不会真的反色：
 *   开关打开 ∧ 强度 > 0 ∧ 材质足够薄（ULTRA_THIN / THIN）。
 * 返回文案给设置页显示，避免用户以为「开了就一定反」。
 */
export function wpInvertState(material: string, strength: number): string {
  if (!wpSmartInvert()) {
    return '已关闭：所有材质面使用固定前景色';
  }
  if (strength <= 0) {
    return '强度为 0：材质不合成，反色不生效';
  }
  if (material === 'ultraThin' || material === 'thin') {
    return '生效中：薄材质按背景互补色自动反色';
  }
  return '当前档位偏厚，系统不反色（切到极薄/轻薄即生效）';
}

/** 点光源颜色：强度直接折算成 alpha，0 就是完全不出光 */
function wpLightColor(): string {
  const alpha: number = Math.round(wpGlassStrength() * 0x99 / 100);
  let hex: string = alpha.toString(16).toUpperCase();
  if (hex.length < 2) {
    hex = '0' + hex;
  }
  return '#' + hex + 'FFFFFF';
}

/** 把 #AARRGGBB 的 alpha 按系数缩放：强度低时沉降遮罩跟着变浅 */
function wpScaleAlpha(color: string, factor: number): string {
  const alpha: number = parseInt(color.substring(1, 3), 16);
  let next: number = Math.round(alpha * factor);
  next = Math.max(0, Math.min(255, next));
  let hex: string = next.toString(16).toUpperCase();
  if (hex.length < 2) {
    hex = '0' + hex;
  }
  return '#' + hex + color.substring(3);
}

/** 档位 → 系统沉浸材质样式 */
export function wpImmersiveStyle(material: string): uiMaterial.ImmersiveStyle {
  if (material === 'ultraThin') {
    return uiMaterial.ImmersiveStyle.ULTRA_THIN;
  }
  if (material === 'thin') {
    return uiMaterial.ImmersiveStyle.THIN;
  }
  if (material === 'thick') {
    return uiMaterial.ImmersiveStyle.THICK;
  }
  if (material === 'ultraThick') {
    return uiMaterial.ImmersiveStyle.ULTRA_THICK;
  }
  return uiMaterial.ImmersiveStyle.REGULAR;
}

/** 档位 → 系统沉浸材质（含按压形变、点光源与投影，系统自行按算力降级） */
export function wpImmersiveMaterial(material: string): uiMaterial.ImmersiveMaterial {
  const level: string = wpComputeLevel();
  const strength: number = wpGlassStrength();
  const invert: boolean = wpSmartInvert() && strength > 0 &&
    (material === 'ultraThin' || material === 'thin');
  const opts: uiMaterial.ImmersiveOptions = {
    style: wpImmersiveStyle(material),
    // 智能反色只在薄档成立：系统按材质背后的真实亮度取互补色，厚档反色会把正文压灰
    colorInvert: invert,
    // 按压形变是材质自身的反馈，强度关到 0 才彻底停
    interactive: strength > 0,
    // 低算力不出投影：阴影是每帧合成的大头
    applyShadow: level !== 'SMOOTH'
  };
  // SMOOTH 只给磨砂 + 按压，点光源/材质流光都不开
  if (level !== 'SMOOTH' && strength > 0) {
    opts.lightEffect = { color: wpLightColor() };
  }
  return new uiMaterial.ImmersiveMaterial(opts);
}

/**
 * 搜索框专用通透材质：materialColor 全透明，不叠纯色底，直接让系统液态玻璃读背后的内容。
 * 不支持沉浸材质或强度关到 0 时返回 undefined，调用方退回普通半透明底。
 */
export function wpSearchMaterial(material: string): uiMaterial.ImmersiveMaterial | undefined {
  if (!wpImmersiveSupported() || wpGlassStrength() <= 0) {
    return undefined;
  }
  const level: string = wpComputeLevel();
  const opts: uiMaterial.ImmersiveOptions = {
    style: wpImmersiveStyle(material),
    materialColor: '#00000000',
    colorInvert: wpSmartInvert(),
    interactive: true,
    applyShadow: true
  };
  if (level !== 'SMOOTH') {
    opts.lightEffect = { color: wpLightColor() };
  }
  return new uiMaterial.ImmersiveMaterial(opts);
}

/** 分面实际档位：own 为 auto 时取全局 */
export function wpSurfaceLevel(own: string, globalLevel: string): string {
  return own === '' || own === 'auto' ? globalLevel : own;
}

/** 分面材质：own 为该面自己的档位（auto 表示跟随全局），globalLevel 为设置页总档位 */
export function wpSurfaceMaterial(own: string, globalLevel: string): uiMaterial.ImmersiveMaterial {
  return wpImmersiveMaterial(wpSurfaceLevel(own, globalLevel));
}

/** 档位 → 系统磨砂厚度（材质的降级路径，用于不支持沉浸光感的设备） */
export function wpBlurStyle(material: string): BlurStyle {
  if (material === 'ultraThin') {
    return BlurStyle.COMPONENT_ULTRA_THIN;
  }
  if (material === 'thin') {
    return BlurStyle.COMPONENT_THIN;
  }
  if (material === 'thick') {
    return BlurStyle.COMPONENT_THICK;
  }
  if (material === 'ultraThick') {
    return BlurStyle.COMPONENT_ULTRA_THICK;
  }
  return BlurStyle.COMPONENT_REGULAR;
}

/** 底栏沉降遮罩：档位越厚压得越实，深色另算；强度越低越浅，关到 0 就完全透明 */
export function wpBarMask(material: string, dark: boolean): string {
  const factor: number = 0.25 + 0.75 * wpGlassStrength() / 100;
  return wpScaleAlpha(wpBarMaskBase(material, dark), factor);
}

function wpBarMaskBase(material: string, dark: boolean): string {
  if (material === 'ultraThin') {
    return dark ? '#1F000000' : '#1FF1F3F5';
  }
  if (material === 'thin') {
    return dark ? '#33000000' : '#33F1F3F5';
  }
  if (material === 'thick') {
    return dark ? '#8C000000' : '#8CF1F3F5';
  }
  if (material === 'ultraThick') {
    return dark ? '#A6000000' : '#A6F1F3F5';
  }
  return dark ? '#66000000' : '#5CF1F3F5';
}

/** 档位中文名 */
export function wpMatLabel(material: string): string {
  for (let i = 0; i < WP_MAT_KEYS.length; i++) {
    if (WP_MAT_KEYS[i] === material) {
      return WP_MAT_LABELS[i];
    }
  }
  return '标准';
}

/** 光感预设：精美 / 轻柔 / 流畅，对应标题栏、底栏、面板、对话框四面的档位 */
export class WpMatPreset {
  key: string;
  title: string;
  header: string;
  bar: string;
  sheet: string;
  dialog: string;

  constructor(key: string, title: string, header: string, bar: string, sheet: string, dialog: string) {
    this.key = key;
    this.title = title;
    this.header = header;
    this.bar = bar;
    this.sheet = sheet;
    this.dialog = dialog;
  }
}

export function wpMatPresets(): WpMatPreset[] {
  return [
    new WpMatPreset('exquisite', '精美', 'ultraThin', 'ultraThin', 'thin', 'ultraThin'),
    new WpMatPreset('gentle', '轻柔', 'thin', 'thin', 'standard', 'thin'),
    new WpMatPreset('smooth', '流畅', 'standard', 'standard', 'thick', 'standard')
  ];
}

/** 计算力档说明：系统只读，应用不写；文本里带当前设备的实际档位 */
export function wpComputeNote(): string {
  return '当前设备算力档：' + wpComputeLabel() + '。四档中 ADAPTIVE 表示交给系统按性能与负载自动选择，应用侧不强行指定。';
}
