let cardStorage: LocalStorage = new LocalStorage();

@Entry(cardStorage)
@Component
struct ExploreCard {
  @LocalStorageProp('headline') headline: string = '每日精选';
  @LocalStorageProp('body') body: string = '正在获取今天的条目…';
  @LocalStorageProp('image') image: string = '';
  @LocalStorageProp('hint') hint: string = '轻点进入维基百科';

  build() {
    Column() {
      if (this.image.length > 0) {
        Image(this.image)
          .width('100%')
          .layoutWeight(1)
          .objectFit(ImageFit.Cover)
          .borderRadius({ topLeft: 16, topRight: 16 })
      }
      Column({ space: 4 }) {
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
          Text('维基百科 · 每日精选')
            .fontSize(10)
            .fontColor('#72777D')
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.headline)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#202122')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
        Text(this.body)
          .fontSize(11)
          .lineHeight(15)
          .fontColor('#54595D')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')
      }
      .width('100%')
      .padding({ left: 12, right: 12, top: 8, bottom: 10 })
      .alignItems(HorizontalAlign.Start)
    }
    .width('100%')
    .height('100%')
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
