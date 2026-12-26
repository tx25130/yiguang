const GLASS_COMPACT_TITLE_FONT_SIZE: number = 12;
const GLASS_DEFAULT_LEFT_MAX_WIDTH: number = 103;

// 与 YiguangHomeCardCompact 共享卡片模块作用域，顶层 LocalStorage 变量名必须唯一。
let glassCardStorage = new LocalStorage();

@Entry(glassCardStorage)
@Component
struct YiguangHomeCardGlass {
  @LocalStorageProp('compactScheduleLine1') scheduleLine1: string = '';
  @LocalStorageProp('compactLeftMaxWidth') leftMaxWidth: string = '103';
  @LocalStorageProp('compactLettersHeading') lettersHeading: string = '';
  @LocalStorageProp('compactLettersCount') lettersCount: string = '';

  private leftMaxWidthVp(): number {
    const parsed: number = Number(this.leftMaxWidth);
    return parsed > 0 ? parsed : GLASS_DEFAULT_LEFT_MAX_WIDTH;
  }

  build() {
    Row() {
      Text(this.scheduleLine1)
        .fontSize(GLASS_COMPACT_TITLE_FONT_SIZE)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.floating_card_text'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: this.leftMaxWidthVp() })
        .alignSelf(ItemAlign.Center)

      if (this.lettersHeading.length > 0) {
        Column({ space: 1 }) {
          Text(this.lettersHeading)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.lettersCount)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.floating_card_text'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .alignItems(HorizontalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .alignSelf(ItemAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .padding({ left: 8, right: 8, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.SpaceBetween)
    .backgroundColor($r('app.color.widget_glass_card_bg'))
    // 实机验证：卡片根叠加 backgroundBlurStyle 会把系统模糊背板覆成不透明白底，
    // 因此玻璃感由 enableBlurBackground 系统模糊背板 + 半透明底色承载。
    .onClick(() => {
      postCardAction(this, {
        action: 'router',
        abilityName: 'EntryAbility',
        params: {
          message: 'open',
          target: 'time_calendar'
        }
      });
    })
  }
}
