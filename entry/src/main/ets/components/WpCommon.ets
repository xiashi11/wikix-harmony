/**
 * 复用组件：分区标题、条目行、空状态、骨架屏。
 * 全部使用统一设计令牌（圆角 16、间距 16/12、字号 20/16/14/12）。
 */
import { WpMotion } from '../common/WpMotion';
import { WpFont } from '../common/WpFont';
import { WpIcon } from '../common/WpIcon';

@Component
export struct WpSectionHeader {
  title: string = '';
  subtitle: string = '';
  actionLabel: string = '';
  /** 设置类页面的轻量分区标签：小号灰字，不再用 20 号粗标题 */
  plain: boolean = false;
  onAction: () => void = () => {
  };

  build() {
    Row() {
      Column({ space: 2 }) {
        Text(this.title)
          .fontSize(WpFont.s(this.plain ? 13 : 20))
          .fontWeight(this.plain ? FontWeight.Medium : FontWeight.Bold)
          .fontColor(this.plain ? $r('sys.color.font_tertiary') : $r('sys.color.font_primary'))
        if (this.subtitle.length > 0) {
          Text(this.subtitle)
            .fontSize(WpFont.s(12))
            .fontColor($r('sys.color.font_tertiary'))
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.actionLabel.length > 0) {
        Text(this.actionLabel)
          .fontSize(13)
          .fontColor($r('app.color.wp_brand'))
          .fontWeight(FontWeight.Medium)
          .padding({ left: 8, top: 6, bottom: 6 })
          .onClick(() => {
            this.onAction();
          })
      }
    }
    .width('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ top: this.plain ? 20 : 22, bottom: this.plain ? 8 : 10 })
  }
}

@Component
export struct WpArticleRow {
  rowTitle: string = '';
  rowSubtitle: string = '';
  rowDescription: string = '';
  rowThumb: string = '';
  rowTrailing: string = '';
  showDivider: boolean = true;
  compact: boolean = false;
  onTap: () => void = () => {
  };
  @State pressed: boolean = false;

  build() {
    Column() {
      Row({ space: 12 }) {
        if (this.rowThumb.length > 0) {
          Image(this.rowThumb)
            .width(this.compact ? 52 : 64)
            .height(this.compact ? 52 : 64)
            .borderRadius(10)
            .objectFit(ImageFit.Cover)
            .backgroundColor($r('sys.color.comp_background_tertiary'))
            .alt($r('app.media.startIcon'))
        }
        Column({ space: 4 }) {
          Text(this.rowTitle)
            .fontSize(WpFont.s(this.compact ? 15 : 16))
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_primary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
          if (this.rowDescription.length > 0) {
            Text(this.rowDescription)
              .fontSize(WpFont.s(13))
              .fontColor($r('sys.color.font_secondary'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          if (this.rowSubtitle.length > 0) {
            Text(this.rowSubtitle)
              .fontSize(WpFont.s(12))
              .fontColor($r('sys.color.font_tertiary'))
              .maxLines(2)
              .lineHeight(18)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        if (this.rowTrailing.length > 0) {
          Text(this.rowTrailing)
            .fontSize(WpFont.s(12))
            .fontColor($r('sys.color.font_tertiary'))
        }
      }
      .width('100%')
      .padding({ top: 10, bottom: 10 })
      .alignItems(VerticalAlign.Center)

      if (this.showDivider) {
        Divider()
          .color($r('sys.color.comp_divider'))
          .margin({ left: this.rowThumb.length > 0 ? (this.compact ? 64 : 76) : 0 })
      }
    }
    .width('100%')
    .backgroundColor(this.pressed ? $r('sys.color.comp_background_tertiary') : Color.Transparent)
    .scale({ x: this.pressed ? 0.985 : 1, y: this.pressed ? 0.985 : 1 })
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

@Component
export struct WpEmptyView {
  emptyTitle: string = '';
  emptyHint: string = '';
  glyph: string = '◍';
  /** 系统符号名，优先于 glyph（彩色 emoji 会破坏原生质感） */
  icon: string = '';

  build() {
    Column({ space: 10 }) {
      if (this.icon.length > 0) {
        WpIcon({ iconName: this.icon, iconSize: 40, iconColor: $r('sys.color.font_tertiary') })
          .margin({ bottom: 4 })
      } else {
        Text(this.glyph)
          .fontSize(44)
          .fontColor($r('sys.color.font_tertiary'))
      }
      Text(this.emptyTitle)
        .fontSize(WpFont.s(16))
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_primary'))
      if (this.emptyHint.length > 0) {
        Text(this.emptyHint)
          .fontSize(WpFont.s(13))
          .fontColor($r('sys.color.font_tertiary'))
          .textAlign(TextAlign.Center)
          .padding({ left: 32, right: 32 })
      }
    }
    .width('100%')
    .padding({ top: 64, bottom: 64 })
  }
}

@Component
export struct WpSkeletonBlock {
  blockHeight: number = 120;
  blockRadius: number = 16;
  @State pulse: number = 0.55;

  aboutToAppear(): void {
    this.getUIContext().animateTo({
      duration: 900,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    }, () => {
      this.pulse = 1.0;
    });
  }

  build() {
    Column()
      .width('100%')
      .height(this.blockHeight)
      .borderRadius(this.blockRadius)
      .backgroundColor($r('sys.color.comp_background_tertiary'))
      .opacity(this.pulse)
  }
}

@Component
export struct WpChip {
  chipLabel: string = '';
  active: boolean = false;
  onTap: () => void = () => {
  };

  build() {
    Text(this.chipLabel)
      .fontSize(13)
      .fontColor(this.active ? $r('app.color.wp_brand') : $r('sys.color.font_secondary'))
      .backgroundColor(this.active ? $r('app.color.wp_brand_soft') : $r('sys.color.comp_background_tertiary'))
      .padding({ left: 12, right: 12, top: 7, bottom: 7 })
      .borderRadius(16)
      .onClick(() => {
        this.onTap();
      })
  }
}
