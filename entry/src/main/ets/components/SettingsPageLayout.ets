import { BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_BAR_HEIGHT } from './BlurredTitlePage';

const SETTINGS_CARD_GAP: number = 12;
const SETTINGS_BOTTOM_INSET: number = 24;

@Component
export struct SettingsPageLayout {
  @Prop title: Resource = $r('app.string.settings_title');
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  @BuilderParam listContent: () => void;
  @BuilderParam titleAction: () => void = this.defaultTitleAction;
  private pageScroller: Scroller = new Scroller();

  @Builder
  defaultTitleAction() {}

  @Builder
  titleRow() {
    Row() {
      Text(this.title)
        .fontSize(20)
        .fontWeight(FontWeight.Medium)
        .fontColor($r('app.color.floating_card_text'))
      Blank()
      this.titleAction()
    }
    .height(TITLE_BAR_HEIGHT)
    .width('100%')
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  settingsList() {
    List({ space: SETTINGS_CARD_GAP, scroller: this.pageScroller }) {
      this.listContent()
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_BAR_HEIGHT + SETTINGS_CARD_GAP)
    .contentEndOffset(SETTINGS_BOTTOM_INSET)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    BlurredTitlePage({
      scrollers: [this.pageScroller],
      statusBarContentColor: this.isDarkMode ? '#FFFFFFFF' : '#FF000000',
      titleContent: (): void => this.titleRow(),
      pageContent: (): void => this.settingsList()
    })
  }
}
