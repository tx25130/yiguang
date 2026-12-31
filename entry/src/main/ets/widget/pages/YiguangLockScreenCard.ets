const LOCK_SCREEN_TITLE_FONT_SIZE: number = 12;
const LOCK_SCREEN_DEFAULT_LEFT_MAX_WIDTH: number = 103;
const LOCK_SCREEN_SECONDARY_OPACITY: number = 0.82;

// 与桌面卡片共享模块作用域，锁屏卡片顶层 LocalStorage 变量名必须唯一。
let lockScreenCardStorage = new LocalStorage();

/**
 * 锁屏 1×2 卡片：复用桌面 1×2 卡片的日程 + 今日信件布局与数据字段，
 * 采用 singleColor 单色风格：透明背景、无渐变/模糊/描边，只使用系统前景色与透明度层级。
 */
@Entry(lockScreenCardStorage)
@Component
struct YiguangLockScreenCard {
  @LocalStorageProp('compactScheduleLine1') scheduleLine1: string = '';
  @LocalStorageProp('compactLeftMaxWidth') leftMaxWidth: string = '103';
  @LocalStorageProp('compactLettersHeading') lettersHeading: string = '';
  @LocalStorageProp('compactLettersCount') lettersCount: string = '';

  private leftMaxWidthVp(): number {
    const parsed: number = Number(this.leftMaxWidth);
    return parsed > 0 ? parsed : LOCK_SCREEN_DEFAULT_LEFT_MAX_WIDTH;
  }

  build() {
    Row() {
      Text(this.scheduleLine1)
        .fontSize(LOCK_SCREEN_TITLE_FONT_SIZE)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('sys.color.font_on_primary'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .constraintSize({ maxWidth: this.leftMaxWidthVp() })
        .alignSelf(ItemAlign.Center)

      if (this.lettersHeading.length > 0) {
        Column({ space: 1 }) {
          Text(this.lettersHeading)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_on_primary'))
            .opacity(LOCK_SCREEN_SECONDARY_OPACITY)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Text(this.lettersCount)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.font_on_primary'))
            .opacity(LOCK_SCREEN_SECONDARY_OPACITY)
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
