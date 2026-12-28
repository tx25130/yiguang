const GLASS_COMPACT_TITLE_FONT_SIZE: number = 12;
const GLASS_DEFAULT_LEFT_MAX_WIDTH: number = 103;
const GLASS_EDGE_WIDTH: number = 0.7;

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
    // 描边计入左右各 8vp 的留白，与 HomeCard 计算的可用文字宽度一致。
    .padding({ left: 8 - GLASS_EDGE_WIDTH, right: 8 - GLASS_EDGE_WIDTH, top: 10, bottom: 10 })
    .alignItems(VerticalAlign.Center)
    .justifyContent(FlexAlign.SpaceBetween)
    .backdropBlur(40)
    .linearGradient({
      angle: 135,
      colors: [
        [$r('app.color.widget_glass_card_bg_start'), 0],
        [$r('app.color.widget_glass_card_bg'), 1]
      ]
    })
    // 外轮廓由桌面统一裁剪，卡片只设置四边高光。
    .border({
      width: GLASS_EDGE_WIDTH,
      color: {
        top: $r('app.color.widget_glass_edge_top'),
        left: $r('app.color.widget_glass_edge_left'),
        bottom: $r('app.color.widget_glass_edge_bottom'),
        right: $r('app.color.widget_glass_edge_right')
      }
    })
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
