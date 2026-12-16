let challengeStorage: LocalStorage = new LocalStorage();

/** 桌面卡片：阅读挑战（本周条数 / 每周目标 / 进度） */
@Entry(challengeStorage)
@Component
struct ChallengeCard {
  @LocalStorageProp('count') count: string = '0';
  @LocalStorageProp('goal') goal: string = '15';
  @LocalStorageProp('line') line: string = '本周还没开始读';
  @LocalStorageProp('percent') percent: number = 0;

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
        Text('阅读挑战 · 本周')
          .fontSize(11)
          .fontColor('#72777D')
          .layoutWeight(1)
          .maxLines(1)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 6 }) {
        Text(this.count)
          .fontSize(30)
          .fontWeight(FontWeight.Bold)
          .fontColor('#202122')
        Text('/ ' + this.goal + ' 条')
          .fontSize(12)
          .fontColor('#54595D')
          .margin({ bottom: 6 })
      }
      .alignItems(VerticalAlign.Bottom)

      Progress({ value: this.percent, total: 100, type: ProgressType.Linear })
        .width('100%')
        .height(6)
        .color('#3366CC')
        .backgroundColor('#EAF1FB')
        .borderRadius(3)

      Text(this.line)
        .fontSize(11)
        .fontColor('#54595D')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')

      Blank()

      Text('轻点继续阅读')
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