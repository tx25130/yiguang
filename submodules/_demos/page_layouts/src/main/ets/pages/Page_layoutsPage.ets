import {
  COMPACT_WIDTH,
  WIDE_WIDTH,
  horizontalCardWidth,
  isWideLayout,
  isValidWidth,
  listLaneCount,
  stickyGroupSplit,
  TIMELINE_RAIL_WIDTH,
  waterfallColumns
} from './Page_layoutsPolicy';

interface LayoutCard {
  title: Resource;
  description: Resource;
  accent: ResourceColor;
  flowHeight: number;
}

const LAYOUT_OPTIONS: Resource[] = [
  $r('app.string.layout_list'),
  $r('app.string.layout_columns'),
  $r('app.string.layout_waterfall'),
  $r('app.string.layout_grid'),
  $r('app.string.layout_split'),
  $r('app.string.layout_wrap'),
  $r('app.string.layout_stack'),
  $r('app.string.layout_relative'),
  $r('app.string.layout_sticky'),
  $r('app.string.layout_horizontal_cards'),
  $r('app.string.layout_sidebar'),
  $r('app.string.layout_timeline')
];

const CARDS: LayoutCard[] = [
  {
    title: $r('app.string.card_coffee_title'),
    description: $r('app.string.card_coffee_description'),
    accent: $r('app.color.card_coffee'),
    flowHeight: 150
  },
  {
    title: $r('app.string.card_walk_title'),
    description: $r('app.string.card_walk_description'),
    accent: $r('app.color.card_walk'),
    flowHeight: 216
  },
  {
    title: $r('app.string.card_bookshop_title'),
    description: $r('app.string.card_bookshop_description'),
    accent: $r('app.color.card_bookshop'),
    flowHeight: 184
  },
  {
    title: $r('app.string.card_cycle_title'),
    description: $r('app.string.card_cycle_description'),
    accent: $r('app.color.card_cycle'),
    flowHeight: 140
  },
  {
    title: $r('app.string.card_gallery_title'),
    description: $r('app.string.card_gallery_description'),
    accent: $r('app.color.card_gallery'),
    flowHeight: 228
  },
  {
    title: $r('app.string.card_terrace_title'),
    description: $r('app.string.card_terrace_description'),
    accent: $r('app.color.card_terrace'),
    flowHeight: 172
  }
];

const PAGE_INSET = 16;
const CARD_GAP = 12;
const CARD_HEIGHT = 126;
const STACK_HEIGHT = 190;
const RELATIVE_HEIGHT = 140;
const ACCENT_WIDTH = 96;

@Entry
@Component
struct Page_layoutsPage {
  @State private activeLayout: number = 0;
  @State @Watch('onWidthChange') private windowWidth: number = 0;
  @State private selectedCard: number = 0;
  @State private showSideBar: boolean = false;
  private lastValidWidth: number = 0;
  private contentScrollers: Scroller[] = [
    new Scroller(), new Scroller(), new Scroller(), new Scroller(), new Scroller(), new Scroller(),
    new Scroller(), new Scroller(), new Scroller(), new Scroller(), new Scroller(), new Scroller(),
    new Scroller()
  ];
  private savedX: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  private savedY: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0];
  private selectorScroller: Scroller = new Scroller();

  private saveOffset(index: number): void {
    try {
      const offset = this.contentScrollers[index].offset();
      if (!offset) {
        return;
      }
      this.savedX[index] = offset.xOffset;
      this.savedY[index] = offset.yOffset;
    } catch (err) {
      return;
    }
  }

  private restoreOffset(index: number): void {
    setTimeout(() => {
      if (this.activeLayout !== index) {
        return;
      }
      try {
        this.contentScrollers[index].scrollTo({
          xOffset: this.savedX[index],
          yOffset: this.savedY[index],
          animation: false
        });
      } catch (err) {
        return;
      }
    }, 0);
  }

  private onWidthChange(): void {
    this.revealActiveOption();
  }

  private revealActiveOption(): void {
    try {
      this.selectorScroller.scrollToIndex(this.activeLayout, false, ScrollAlign.AUTO);
    } catch (err) {
      return;
    }
  }

  @Builder
  LayoutSwitcher() {
    List({ space: 4, scroller: this.selectorScroller }) {
      ForEach(LAYOUT_OPTIONS, (label: Resource, index: number) => {
        ListItem() {
          Button({ type: ButtonType.Normal }) {
            Text(label)
              .fontSize(13)
              .minFontSize(10)
              .maxFontSize(13)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontWeight(this.activeLayout === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.activeLayout === index ?
                $r('app.color.selected_text') : $r('app.color.demo_desc'))
          }
          .height(44)
          .padding({ left: 12, right: 12 })
          .borderRadius(9)
          .backgroundColor(this.activeLayout === index ?
            $r('app.color.selected_background') : $r('app.color.surface'))
          .accessibilityText(label)
          .accessibilitySelected(this.activeLayout === index)
          .onClick(() => {
            this.saveOffset(this.activeLayout);
            this.activeLayout = index;
            this.revealActiveOption();
            this.restoreOffset(index);
          })
        }
      }, (label: Resource) => label.id.toString())
    }
    .listDirection(Axis.Horizontal)
    .scrollBar(BarState.Off)
    .width('100%')
    .height(52)
    .padding(4)
    .borderRadius(13)
    .backgroundColor($r('app.color.surface'))
  }

  @Builder
  Card(card: LayoutCard, height: number) {
    Column({ space: 6 }) {
      Row()
        .width('100%')
        .layoutWeight(1)
        .borderRadius(8)
        .backgroundColor(card.accent)

      Text(card.title)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.demo_label'))
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })

      Text(card.description)
        .fontSize(13)
        .fontColor($r('app.color.demo_desc'))
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .height(height)
    .padding(12)
    .borderRadius(14)
    .backgroundColor($r('app.color.surface'))
  }

  @Builder
  ListLayout(index: number) {
    List({ space: CARD_GAP, scroller: this.contentScrollers[index] }) {
      ForEach(CARDS, (card: LayoutCard) => {
        ListItem() {
          this.Card(card, CARD_HEIGHT)
        }
      }, (card: LayoutCard) => card.title.id.toString())
    }
    .lanes(this.activeLayout === 0 ? 1 : listLaneCount(this.windowWidth), CARD_GAP)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  WaterfallLayout() {
    WaterFlow({ scroller: this.contentScrollers[2] }) {
      ForEach(CARDS, (card: LayoutCard) => {
        FlowItem() {
          this.Card(card, card.flowHeight)
        }
      }, (card: LayoutCard) => card.title.id.toString())
    }
    .columnsTemplate(waterfallColumns(this.windowWidth))
    .columnsGap(CARD_GAP)
    .rowsGap(CARD_GAP)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  GridLayout() {
    Scroll(this.contentScrollers[3]) {
      GridRow({
        columns: { xs: 4, sm: 8, md: 12 },
        breakpoints: { value: [`${COMPACT_WIDTH}vp`, `${WIDE_WIDTH}vp`], reference: BreakpointsReference.WindowSize },
        gutter: { x: CARD_GAP, y: CARD_GAP }
      }) {
        ForEach(CARDS, (card: LayoutCard, index: number) => {
          GridCol({ span: { xs: 4, sm: index % 2 === 0 ? 5 : 3, md: index % 3 === 0 ? 6 : 3 } }) {
            this.Card(card, CARD_HEIGHT)
          }
        }, (card: LayoutCard) => card.title.id.toString())
      }
      .width('100%')
    }
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  SplitList(width: string) {
    Column({ space: 6 }) {
      ForEach(CARDS, (card: LayoutCard, index: number) => {
        Button({ type: ButtonType.Normal }) {
          Text(card.title)
            .width('100%')
            .fontSize(15)
            .fontWeight(this.selectedCard === index ? FontWeight.Bold : FontWeight.Medium)
            .fontColor(this.selectedCard === index ?
              $r('app.color.selected_text') : $r('app.color.demo_label'))
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
        }
        .width('100%')
        .height(48)
        .padding({ left: 12, right: 12 })
        .borderRadius(9)
        .backgroundColor(this.selectedCard === index ?
          $r('app.color.selected_background') : $r('app.color.surface'))
        .accessibilitySelected(this.selectedCard === index)
        .onClick(() => {
          this.selectedCard = index;
        })
      }, (card: LayoutCard) => card.title.id.toString())
    }
    .width(width)
    .padding(8)
    .borderRadius(14)
    .backgroundColor($r('app.color.surface'))
  }

  @Builder
  SplitDetail() {
    Column({ space: 10 }) {
      Row()
        .width('100%')
        .height(144)
        .borderRadius(10)
        .backgroundColor(CARDS[this.selectedCard].accent)

      Text(CARDS[this.selectedCard].title)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.demo_label'))

      Text(CARDS[this.selectedCard].description)
        .fontSize(15)
        .fontColor($r('app.color.demo_desc'))
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .padding(PAGE_INSET)
    .borderRadius(14)
    .backgroundColor($r('app.color.surface'))
  }

  @Builder
  SplitLayout() {
    Scroll(this.contentScrollers[4]) {
      if (isWideLayout(this.windowWidth)) {
        Row({ space: CARD_GAP }) {
          this.SplitList('32%')
          Column() {
            this.SplitDetail()
          }
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)
      } else {
        Column({ space: CARD_GAP }) {
          this.SplitList('100%')
          this.SplitDetail()
        }
        .width('100%')
      }
    }
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  WrapLayout() {
    Scroll(this.contentScrollers[5]) {
      Flex({ wrap: FlexWrap.Wrap }) {
        ForEach(CARDS, (card: LayoutCard) => {
          Text(card.title)
            .fontSize(15)
            .fontWeight(FontWeight.Medium)
            .fontColor($r('app.color.demo_label'))
            .padding({ left: 18, right: 18, top: 12, bottom: 12 })
            .margin({ right: 8, bottom: 8 })
            .borderRadius(20)
            .backgroundColor(card.accent)
        }, (card: LayoutCard) => card.title.id.toString())
      }
      .width('100%')
    }
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  StackLayout() {
    Scroll(this.contentScrollers[6]) {
      Column({ space: CARD_GAP }) {
        ForEach(CARDS, (card: LayoutCard) => {
          Stack({ alignContent: Alignment.Bottom }) {
            Row()
              .width('100%')
              .height(STACK_HEIGHT)
              .borderRadius(14)
              .backgroundColor(card.accent)

            Column({ space: 4 }) {
              Text(card.title)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.demo_label'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Text(card.description)
                .fontSize(13)
                .fontColor($r('app.color.demo_desc'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .width('100%')
            .padding(12)
            .backgroundColor($r('app.color.surface'))
          }
          .width('100%')
          .height(STACK_HEIGHT)
        }, (card: LayoutCard) => card.title.id.toString())
      }
      .width('100%')
    }
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  RelativeLayout() {
    Scroll(this.contentScrollers[7]) {
      Column({ space: CARD_GAP }) {
        ForEach(CARDS, (card: LayoutCard) => {
          RelativeContainer() {
            Row()
              .id('accent')
              .width(ACCENT_WIDTH)
              .height('100%')
              .borderRadius(10)
              .backgroundColor(card.accent)

            Column({ space: 4 }) {
              Text(card.title)
                .fontSize(16)
                .fontWeight(FontWeight.Medium)
                .fontColor($r('app.color.demo_label'))
                .maxLines(1)
                .textOverflow({ overflow: TextOverflow.Ellipsis })

              Text(card.description)
                .fontSize(13)
                .fontColor($r('app.color.demo_desc'))
                .maxLines(2)
                .textOverflow({ overflow: TextOverflow.Ellipsis })
            }
            .alignItems(HorizontalAlign.Start)
            .alignRules({
              left: { anchor: 'accent', align: HorizontalAlign.End },
              right: { anchor: '__container__', align: HorizontalAlign.End },
              top: { anchor: 'accent', align: VerticalAlign.Top },
              bottom: { anchor: '__container__', align: VerticalAlign.Bottom }
            })
            .margin({ left: 12 })
          }
          .width('100%')
          .height(RELATIVE_HEIGHT)
          .padding(12)
          .borderRadius(14)
          .backgroundColor($r('app.color.surface'))
        }, (card: LayoutCard) => card.title.id.toString())
      }
      .width('100%')
    }
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  GroupHeader(label: Resource) {
    Text(label)
      .width('100%')
      .fontSize(14)
      .fontWeight(FontWeight.Bold)
      .fontColor($r('app.color.demo_label'))
      .padding({ top: 8, bottom: 8 })
      .backgroundColor($r('app.color.demo_page_bg'))
  }

  @Builder
  StickyLayout() {
    List({ space: CARD_GAP, scroller: this.contentScrollers[8] }) {
      ListItemGroup({
        header: this.GroupHeader($r('app.string.layout_sticky_group_first'))
      }) {
        ForEach(CARDS.slice(0, stickyGroupSplit(CARDS.length)), (card: LayoutCard) => {
          ListItem() {
            this.Card(card, CARD_HEIGHT)
          }
        }, (card: LayoutCard) => card.title.id.toString())
      }

      ListItemGroup({
        header: this.GroupHeader($r('app.string.layout_sticky_group_second'))
      }) {
        ForEach(CARDS.slice(stickyGroupSplit(CARDS.length)), (card: LayoutCard) => {
          ListItem() {
            this.Card(card, CARD_HEIGHT)
          }
        }, (card: LayoutCard) => card.title.id.toString())
      }
    }
    .sticky(StickyStyle.Header)
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  @Builder
  HorizontalCardsLayout() {
    Scroll(this.contentScrollers[9]) {
      Row({ space: CARD_GAP }) {
        ForEach(CARDS, (card: LayoutCard) => {
          Column() {
            this.Card(card, CARD_HEIGHT)
          }
          .width(horizontalCardWidth(this.windowWidth - 2 * PAGE_INSET))
        }, (card: LayoutCard) => card.title.id.toString())
      }
      .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
    }
    .scrollable(ScrollDirection.Horizontal)
    .scrollBar(BarState.Off)
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
  }

  @Builder
  SidebarList() {
    Scroll(this.contentScrollers[10]) {
      Column({ space: 6 }) {
        ForEach(CARDS, (card: LayoutCard, index: number) => {
          Button({ type: ButtonType.Normal }) {
            Text(card.title)
              .width('100%')
              .fontSize(15)
              .fontWeight(this.selectedCard === index ? FontWeight.Bold : FontWeight.Medium)
              .fontColor(this.selectedCard === index ?
                $r('app.color.selected_text') : $r('app.color.demo_label'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
          }
          .width('100%')
          .height(48)
          .padding({ left: 12, right: 12 })
          .borderRadius(9)
          .backgroundColor(this.selectedCard === index ?
            $r('app.color.selected_background') : $r('app.color.surface'))
          .accessibilityText(card.title)
          .accessibilitySelected(this.selectedCard === index)
          .onClick(() => {
            this.selectedCard = index;
          })
        }, (card: LayoutCard) => card.title.id.toString())
      }
      .width('100%')
      .padding(8)
    }
    .align(Alignment.TopStart)
    .width('100%')
    .height('100%')
  }

  @Builder
  SidebarLayout() {
    SideBarContainer(SideBarContainerType.AUTO) {
      Column() {
        this.SidebarList()
      }
      .width('100%')
      .height('100%')
      .backgroundColor($r('app.color.surface'))

      Scroll(this.contentScrollers[11]) {
        Column() {
          this.SplitDetail()
        }
        .width('100%')
        .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
      }
      .align(Alignment.TopStart)
      .width('100%')
      .height('100%')
    }
    .showSideBar(this.showSideBar)
    .sideBarWidth(240)
    .minContentWidth(Math.min(this.windowWidth, WIDE_WIDTH - 240))
    .onChange((value: boolean) => {
      this.showSideBar = value;
    })
    .width('100%')
    .height('100%')
  }

  @Builder
  TimelineRow(card: LayoutCard, index: number) {
    ListItem() {
      Row() {
        Column() {
          Row()
            .width(8)
            .height(8)
            .borderRadius(4)
            .backgroundColor($r('app.color.demo_label'))
          if (index < CARDS.length - 1) {
            Row()
              .width(2)
              .layoutWeight(1)
              .backgroundColor($r('app.color.demo_desc'))
          }
        }
        .width(TIMELINE_RAIL_WIDTH)
        .height(index < CARDS.length - 1 ? CARD_HEIGHT + CARD_GAP : CARD_HEIGHT)
        .alignItems(HorizontalAlign.Center)

        Column() {
          this.Card(card, CARD_HEIGHT)
        }
        .layoutWeight(1)
      }
      .alignItems(VerticalAlign.Top)
      .width('100%')
      .padding({ bottom: index < CARDS.length - 1 ? CARD_GAP : 0 })
    }
  }

  @Builder
  TimelineLayout() {
    List({ scroller: this.contentScrollers[12] }) {
      ForEach(CARDS, (card: LayoutCard, index: number) => {
        this.TimelineRow(card, index)
      }, (card: LayoutCard) => card.title.id.toString())
    }
    .width('100%')
    .height('100%')
    .padding({ left: PAGE_INSET, right: PAGE_INSET, bottom: PAGE_INSET })
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor($r('app.color.demo_page_bg'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])

      Column({ space: CARD_GAP }) {
        Column({ space: CARD_GAP }) {
          Text($r('app.string.demo_page_title'))
            .fontSize(26)
            .fontWeight(FontWeight.Bold)
            .fontColor($r('app.color.demo_label'))

          this.LayoutSwitcher()
        }
        .alignItems(HorizontalAlign.Start)
        .width('100%')
        .padding({ top: 12, left: PAGE_INSET, right: PAGE_INSET })

        Column() {
          if (!isValidWidth(this.windowWidth)) {
            this.ListLayout(0)
          } else if (this.activeLayout < 2) {
            this.ListLayout(this.activeLayout)
          } else if (this.activeLayout === 2) {
            this.WaterfallLayout()
          } else if (this.activeLayout === 3) {
            this.GridLayout()
          } else if (this.activeLayout === 4) {
            this.SplitLayout()
          } else if (this.activeLayout === 5) {
            this.WrapLayout()
          } else if (this.activeLayout === 6) {
            this.StackLayout()
          } else if (this.activeLayout === 7) {
            this.RelativeLayout()
          } else if (this.activeLayout === 8) {
            this.StickyLayout()
          } else if (this.activeLayout === 9) {
            this.HorizontalCardsLayout()
          } else if (this.activeLayout === 10) {
            this.SidebarLayout()
          } else {
            this.TimelineLayout()
          }
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .onSizeChange((_oldSize: SizeOptions, newSize: SizeOptions) => {
        const width = Number(newSize.width);
        if (isValidWidth(width)) {
          this.lastValidWidth = width;
          this.windowWidth = width;
        } else if (!isValidWidth(this.windowWidth) && isValidWidth(this.lastValidWidth)) {
          this.windowWidth = this.lastValidWidth;
        }
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.demo_page_bg'))
  }
}
