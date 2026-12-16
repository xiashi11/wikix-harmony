import { WpImageParam, WpNav } from '../common/WpNav';
import { WpHttp } from '../common/WpHttp';
import { WpMotion } from '../common/WpMotion';
import { WpIcon } from '../common/WpIcon';
import { photoAccessHelper } from '@kit.MediaLibraryKit';
import { fileIo } from '@kit.CoreFileKit';
import { common } from '@kit.AbilityKit';

@Component
export struct WpImagePage {
  private param: WpImageParam | null = WpNav.pendingImage;
  @StorageProp('wpTopInset') topInset: number = 0;
  @StorageProp('wpBottomInset') bottomInset: number = 0;
  @State scaleValue: number = 1.0;
  @State captionText: string = '';
  @State imageUrl: string = '';
  @State saving: boolean = false;
  @State appearT: number = 0;
  @State gallery: string[] = [];
  @State current: number = 0;
  private startIndex: number = 0;
  private captions: string[] = [];

  aboutToAppear(): void {
    if (this.param !== null) {
      this.imageUrl = this.param.url;
      this.captionText = this.param.caption;
      this.gallery = this.param.urls;
      this.current = this.param.index;
      this.startIndex = this.param.index;
      this.captions = this.param.captions;
    }
  }

  /** 有无缩略图共用：没有共享几何时靠轻淡入补一个入场 */
  private transitionId(): string {
    return this.param === null ? '' : this.param.transitionId;
  }

  private extName(): string {
    let path: string = this.imageUrl;
    const q: number = path.indexOf('?');
    if (q >= 0) {
      path = path.substring(0, q);
    }
    const dot: number = path.lastIndexOf('.');
    if (dot < 0) {
      return 'jpg';
    }
    const ext: string = path.substring(dot + 1).toLowerCase();
    if (ext === 'png' || ext === 'webp' || ext === 'heif' || ext === 'jpeg') {
      return ext === 'jpeg' ? 'jpg' : ext;
    }
    return 'jpg';
  }

  /** 下载原图 → 写沙箱缓存 → 系统确认后落相册 */
  private async saveToAlbum(): Promise<void> {
    if (this.saving || this.imageUrl.length === 0) {
      return;
    }
    this.saving = true;
    const prompt = this.getUIContext().getPromptAction();
    let cachePath: string = '';
    try {
      const buffer: ArrayBuffer | null = await WpHttp.getBuffer(this.imageUrl);
      if (buffer === null) {
        prompt.showToast({ message: '图片下载失败' });
        this.saving = false;
        return;
      }
      const ctx = this.getUIContext().getHostContext() as common.UIAbilityContext;
      const ext: string = this.extName();
      const filePath: string = ctx.cacheDir + '/wp_img_' + Date.now().toString() + '.' + ext;
      cachePath = filePath;
      const file = fileIo.openSync(filePath, fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE);
      fileIo.writeSync(file.fd, buffer);
      fileIo.closeSync(file);

      const helper = photoAccessHelper.getPhotoAccessHelper(ctx);
      const request: photoAccessHelper.MediaAssetChangeRequest =
        photoAccessHelper.MediaAssetChangeRequest.createImageAssetRequest(ctx, 'file://' + filePath);
      await helper.applyChanges(request);
      prompt.showToast({ message: '已保存到相册' });
    } catch (err) {
      prompt.showToast({ message: '保存失败，请稍后重试' });
    } finally {
      this.saving = false;
      if (cachePath.length > 0) {
        try {
          fileIo.unlinkSync(cachePath);
        } catch (e) {
        }
      }
    }
  }

  build() {
    NavDestination() {
      Stack() {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor(Color.Black)

        if (this.gallery.length > 0) {
          Swiper() {
            ForEach(this.gallery, (src: string, i: number) => {
              Image(src)
                .width('100%')
                .height('100%')
                .objectFit(ImageFit.Contain)
                .geometryTransition(i === this.current ? this.transitionId() : '', { follow: true })
                .opacity(this.transitionId().length > 0 ? 1 : this.appearT)
                .scale({ x: this.scaleValue, y: this.scaleValue })
                .parallelGesture(
                  // 双指缩放
                  PinchGesture({ fingers: 2 })
                    .onActionUpdate((event: GestureEvent) => {
                      const next: number = this.scaleValue * event.scale;
                      this.scaleValue = Math.min(4, Math.max(1, next));
                    })
                )
                .parallelGesture(
                  // 双击放大 / 复位
                  TapGesture({ count: 2 })
                    .onAction(() => {
                      this.getUIContext().animateTo({ duration: WpMotion.quick, curve: Curve.Friction }, () => {
                        this.scaleValue = this.scaleValue > 1.05 ? 1.0 : 2.4;
                      });
                    })
                )
            }, (src: string, i: number) => 'gal_' + i + '_' + src)
          }
          .index(this.startIndex)
          .loop(this.gallery.length > 1)
          .indicator(new DotIndicator()
            .itemWidth(6)
            .itemHeight(6)
            .selectedItemWidth(18)
            .selectedItemHeight(6)
            .color('#59FFFFFF')
            .selectedColor('#FFFFFF')
            .maxDisplayCount(9)
            .bottom(8))
          .onChange((idx: number) => {
            this.current = idx;
            this.imageUrl = this.gallery[idx];
            this.scaleValue = 1.0;
            if (this.captions.length === this.gallery.length && idx < this.captions.length) {
              this.captionText = this.captions[idx];
            }
          })
          .width('100%')
          .height('100%')
        }

        Column() {
          Row({ space: 14 }) {
          Stack({ alignContent: Alignment.Center }) {
              WpIcon({ iconName: 'chevronLeft', iconSize: 17, iconColor: Color.White })
            }
            .width(44)
            .height(44)
            .borderRadius(22)
            .backgroundColor('#33FFFFFF')
            .accessibilityText('返回')
            .accessibilityLevel('yes')
            .onClick(() => {
              WpNav.back();
            })

            Column({ space: 2 }) {
              Text('图片')
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor(Color.White)
                .letterSpacing(-0.3)
              Text('维基共享资源')
                .fontSize(11)
                .fontColor('#99FFFFFF')
            }
            .alignItems(HorizontalAlign.Start)
            .layoutWeight(1)

            SaveButton({
              icon: SaveIconStyle.FULL_FILLED,
              buttonType: ButtonType.Circle
            })
              .iconSize(18)
              .width(44)
              .height(44)
              .backgroundColor('#33FFFFFF')
              .onClick(() => {
                this.saveToAlbum();
              })
          }
          .width('100%')
          .height(60)
          .alignItems(VerticalAlign.Center)

          Blank()

        Column({ space: 6 }) {
          if (this.captionText.length > 0) {
            Text(this.captionText)
              .fontSize(12)
              .lineHeight(19)
              .fontColor('#D9FFFFFF')
              .maxLines(4)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .width('100%')
          }
          Text('双指缩放 · 内容来自维基共享资源')
            .fontSize(10)
            .fontColor('#80FFFFFF')
            .width('100%')
          }
          .alignItems(HorizontalAlign.Start)
          .width('100%')
        }
        .width('100%')
        .height('100%')
        .hitTestBehavior(HitTestMode.Transparent)
        .padding({ left: 20, right: 20, top: this.topInset + 10, bottom: this.bottomInset + 24 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(Color.Black)
      .onAppear(() => {
        if (this.transitionId().length === 0) {
          this.getUIContext().animateTo({ duration: WpMotion.quick, curve: Curve.Friction }, () => {
            this.appearT = 1;
          });
        }
      })
    }
    .onShown(() => {
      AppStorage.setOrCreate('wpDetailOpen', true);
    })
    .onHidden(() => {
      AppStorage.setOrCreate('wpDetailOpen', false);
    })
    .systemTransition(NavigationSystemTransitionType.FADE)
    .hideTitleBar(true)
    .backgroundColor(Color.Black)
  }
}
