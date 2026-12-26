const COMPACT_TITLE_FONT_SIZE: number = 12;
const COMPACT_DEFAULT_LEFT_MAX_WIDTH: number = 103;

let compactCardStorage = new LocalStorage();

@Entry(compactCardStorage)
@Component
struct YiguangHomeCardCompact {
  @LocalStorageProp('compactScheduleLine1') scheduleLine1: string = '';
  @LocalStorageProp('compactLeftMaxWidth') leftMaxWidth: string = '103';
  @LocalStorageProp('compactLettersHeading') lettersHeading: string = '';
  @LocalStorageProp('compactLettersCount') lettersCount: string = '';

  private leftMaxWidthVp(): number {
    const parsed: number = Number(this.leftMaxWidth);
    return parsed > 0 ? parsed : COMPACT_DEFAULT_LEFT_MAX_WIDTH;
  }

  build() {
    Row() {
      Text(this.scheduleLine1)
        .fontSize(COMPACT_TITLE_FONT_SIZE)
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
    .backgroundColor($r('app.color.floating_card_bg'))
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
