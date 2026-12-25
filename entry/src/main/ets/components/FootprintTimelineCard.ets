import { TimeLetter } from '../common/TimeLetter';

export const FOOTPRINT_CARD_HEIGHT: number = 116;
export const FOOTPRINT_CARD_GAP: number = 14;

/**
 * @Reusable 足迹时间轴项：左侧时间轴节点与连线 + 右侧固定高度信件卡片。
 * 配合 LazyForEach 懒加载，只创建可视区附近的节点并在复用池中更新数据。
 */
@Reusable
@Component
export struct FootprintTimelineCard {
  @Prop letter: TimeLetter;
  @Prop isLast: boolean = false;
  @Prop dateText: string = '';
  @Prop moodName: Resource = $r('app.string.time_mood_calm');
  @Prop moodIcon: Resource = $r('sys.symbol.leaf_fill');
  onOpen: (letter: TimeLetter) => void = () => {};

  aboutToReuse(params: Record<string, ESObject>): void {
    this.letter = params.letter as TimeLetter;
    this.isLast = params.isLast as boolean;
    this.dateText = params.dateText as string;
    this.moodName = params.moodName as Resource;
    this.moodIcon = params.moodIcon as Resource;
    this.onOpen = params.onOpen as (letter: TimeLetter) => void;
  }

  build() {
    Row() {
      Stack({ alignContent: Alignment.Top }) {
        Row()
          .width(2)
          .height(this.isLast ? 14 : FOOTPRINT_CARD_HEIGHT + FOOTPRINT_CARD_GAP)
          .backgroundColor($r('sys.color.icon_emphasize'))
          .opacity(0.22)
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(14)
            .height(14)
            .borderRadius(7)
            .backgroundColor(this.letter.isFavorited ?
              $r('sys.color.icon_emphasize') : $r('app.color.floating_card_bg'))
            .border({ width: 2, color: $r('sys.color.icon_emphasize') })
          if (this.letter.isFavorited) {
            Row()
              .width(4)
              .height(4)
              .borderRadius(2)
              .backgroundColor($r('app.color.on_accent'))
          }
        }
        .width(16)
        .height(16)
        .margin({ top: 6 })
      }
      .width(24)
      .height(this.isLast ? FOOTPRINT_CARD_HEIGHT : FOOTPRINT_CARD_HEIGHT + FOOTPRINT_CARD_GAP)

      Column({ space: 6 }) {
        Row({ space: 6 }) {
          Text(this.dateText)
            .fontSize(11)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('sys.color.icon_emphasize'))
          if (this.letter.isFavorited) {
            SymbolGlyph($r('sys.symbol.star_fill'))
              .fontSize(12)
              .fontColor([$r('sys.color.icon_emphasize')])
          }
          Blank()
          Row({ space: 4 }) {
            SymbolGlyph(this.moodIcon)
              .fontSize(11)
              .fontColor([$r('sys.color.font_secondary')])
            Text(this.moodName)
              .fontSize(11)
              .fontColor($r('sys.color.font_secondary'))
          }
          .padding({ left: 7, right: 7, top: 3, bottom: 3 })
          .borderRadius(10)
          .backgroundColor($r('app.color.floating_page_bg'))
          .alignItems(VerticalAlign.Center)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.letter.title || $r('app.string.time_untitled'))
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .width('100%')

        if (this.letter.content.trim().length > 0) {
          Text(this.letter.content.trim())
            .fontSize(13)
            .fontColor($r('sys.color.font_secondary'))
            .maxLines(2)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .width('100%')
        }
      }
      .layoutWeight(1)
      .height(FOOTPRINT_CARD_HEIGHT)
      .padding(12)
      .borderRadius(14)
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Start)
      .onClick(() => { this.onOpen(this.letter); })
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }
}
