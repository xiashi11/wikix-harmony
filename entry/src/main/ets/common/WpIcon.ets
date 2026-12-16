/**
 * 图标：统一走系统符号（sys.symbol.*），与 HarmonyOS 原生图标同源。
 * 只有一个入参名字 + 尺寸 + 颜色，调用方不关心资源 id；
 * 颜色随主题、深浅色自适应，和 HarmonyX 的图标体系一致。
 */
@Component
export struct WpIcon {
  iconName: string = '';
  iconSize: number = 24;
  @Prop iconColor: ResourceColor = $r('sys.color.font_secondary');

  private symbol(): Resource {
    if (this.iconName === 'home') {
      return $r('sys.symbol.house');
    }
    if (this.iconName === 'bookmark') {
      return $r('sys.symbol.bookmark');
    }
    if (this.iconName === 'bookmarkFill') {
      return $r('sys.symbol.bookmark_fill');
    }
    if (this.iconName === 'bookmarkLine') {
      return $r('sys.symbol.bookmark');
    }
    if (this.iconName === 'sun') {
      return $r('sys.symbol.sun_max');
    }
    if (this.iconName === 'search') {
      return $r('sys.symbol.magnifyingglass');
    }
    if (this.iconName === 'clock') {
      return $r('sys.symbol.clock');
    }
    if (this.iconName === 'dots') {
      return $r('sys.symbol.line_3_horizontal');
    }
    if (this.iconName === 'close') {
      return $r('sys.symbol.xmark');
    }
    if (this.iconName === 'chevronLeft') {
      return $r('sys.symbol.chevron_left');
    }
    if (this.iconName === 'chevronRight') {
      return $r('sys.symbol.chevron_right');
    }
    if (this.iconName === 'chevronDown') {
      return $r('sys.symbol.chevron_down');
    }
    if (this.iconName === 'chevronUp') {
      return $r('sys.symbol.chevron_up');
    }
    if (this.iconName === 'globe') {
      return $r('sys.symbol.character');
    }
    if (this.iconName === 'text') {
      return $r('sys.symbol.textformat');
    }
    if (this.iconName === 'pin') {
      return $r('sys.symbol.pin');
    }
    if (this.iconName === 'info') {
      return $r('sys.symbol.info_circle');
    }
    if (this.iconName === 'copyright') {
      return $r('sys.symbol.doc_text');
    }
    if (this.iconName === 'shuffle') {
      return $r('sys.symbol.shuffle');
    }
    if (this.iconName === 'settings') {
      return $r('sys.symbol.gearshape');
    }
    if (this.iconName === 'character') {
      return $r('sys.symbol.character');
    }
    if (this.iconName === 'list') {
      return $r('sys.symbol.list_bullet');
    }
    if (this.iconName === 'share') {
      return $r('sys.symbol.share');
    }
    if (this.iconName === 'plus') {
      return $r('sys.symbol.plus');
    }
    if (this.iconName === 'trash') {
      return $r('sys.symbol.trash');
    }
    if (this.iconName === 'check') {
      return $r('sys.symbol.checkmark');
    }
    if (this.iconName === 'person') {
      return $r('sys.symbol.person');
    }
    if (this.iconName === 'refresh') {
      return $r('sys.symbol.arrow_clockwise');
    }
    if (this.iconName === 'bell') {
      return $r('sys.symbol.bell');
    }
    return $r('sys.symbol.house');
  }

  build() {
    SymbolGlyph(this.symbol())
      .fontSize(this.iconSize)
      .fontColor([this.iconColor])
      .hitTestBehavior(HitTestMode.Transparent)
  }
}

/** 子页左上角圆形返回键（HarmonyX 同款：浅底圆 + 极细箭头） */
@Component
export struct WpBackButton {
  @Prop buttonSize: number = 44;
  onBack: () => void = () => {
  };

  build() {
    Stack({ alignContent: Alignment.Center }) {
      WpIcon({ iconName: 'chevronLeft', iconSize: this.buttonSize * 0.4, iconColor: $r('sys.color.font_primary') })
    }
    .width(this.buttonSize)
    .height(this.buttonSize)
    .borderRadius(this.buttonSize / 2)
    .backgroundColor($r('sys.color.comp_background_list_card'))
    .accessibilityText('返回')
    .accessibilityLevel('yes')
    .onClick(() => {
      this.onBack();
    })
  }
}
