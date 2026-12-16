let otdStorage: LocalStorage = new LocalStorage();

/**
 * 桌面卡片：历史上的今天。
 * 三条事件由 FormExtensionAbility 推到 LocalStorage，卡片只负责排版。
 */
@Entry(otdStorage)
@Component
struct OnThisDayCard {
  @LocalStorageProp('headline') headline: string = '历史上的今天';
  @LocalStorageProp('line1') line1: string = '';
  @LocalStorageProp('line2') line2: string = '';
  @LocalStorageProp('line3') line3: string = '';
  @LocalStorageProp('empty') empty: string = '正在获取今天的事件…';

  @Builder
  row(text: string) {
    Text(text)
      .fontSize(12)
      .lineHeight(18)
      .fontColor('#202122')
      .maxLines(2)
      .textOverflow({ overflow: TextOverflow.Ellipsis })
      .width('100%')
  }

  build() {
    Column({ space: 6 }) {
      Row({ space: 6 }) {
        Text('W')
          .fontSize(12)
          .fontWeight(FontWeight.Bold)
          .fontColor('#3366CC')
          .width(20)
          .height(20)
          .textAlign(TextAlign.Center)
          .borderRadius(10)
          .backgroundColor('#EAF1FB')
        Text(this.headline)
          .fontSize(11)
          .fontColor('#72777D')
          .layoutWeight(1)
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      if (this.line1.length === 0) {
        Text(this.empty)
          .fontSize(12)
          .lineHeight(18)
          .fontColor('#54595D')
          .maxLines(3)
          .width('100%')
      } else {
        this.row('· ' + this.line1)
        if (this.line2.length > 0) {
          this.row('· ' + this.line2)
        }
        if (this.line3.length > 0) {
          this.row('· ' + this.line3)
        }
      }

      Blank()

      Text('轻点看完整条目')
        .fontSize(10)
        .fontColor('#72777D')
    }
    .width('100%')
    .height('100%')
    .padding(12)
    .alignItems(HorizontalAlign.Start)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .clip(true)
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: { 'from': 'card' }
      });
    })
  }
}