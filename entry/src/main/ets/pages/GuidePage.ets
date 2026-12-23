import { common } from '@kit.AbilityKit';
import {
  BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_BAR_HEIGHT, TITLE_LIST_START_OFFSET
} from '../components/BlurredTitlePage';
import { markFirstLaunchGuideShown } from '../common/FirstLaunchGuide';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';

const GUIDE_BOTTOM_INSET: number = 32;
const HERO_ICON_SIZE: number = 84;
const HERO_ICON_FONT_SIZE: number = 36;
const CARD_PADDING: number = 16;
const AUTHOR_MESSAGE_LINE_HEIGHT: number = 24;

/**
 * 首次启动引导页：首次启动（preferences 无 firstLaunchGuideShown 标记）由 EntryAbility 加载；
 * 展示欢迎标题与「作者想说的话」，点击「开始使用」写入标记并 replaceUrl 进入 pages/Index。
 */
@Entry
@Component
struct GuidePage {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  private pageScroller: Scroller = new Scroller();
  private starting: boolean = false;

  private startExperience(): void {
    if (this.starting) {
      return;
    }
    this.starting = true;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (context) {
      markFirstLaunchGuideShown(context);
    }
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/Index' }).catch(() => {
      this.starting = false;
    });
  }

  @Builder
  titleRow() {
    // 左上角不显示标题文字，仅保留标题栏高度占位以维持整页沉浸布局。
    Row()
      .height(TITLE_BAR_HEIGHT)
      .width('100%')
  }

  @Builder
  heroSection() {
    Column({ space: 10 }) {
      Stack() {
        SymbolGlyph($r('sys.symbol.envelope_fill'))
          .fontSize(HERO_ICON_FONT_SIZE)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(HERO_ICON_SIZE)
      .height(HERO_ICON_SIZE)
      .borderRadius(HERO_ICON_SIZE / 2)
      .backgroundColor($r('app.color.home_grid_icon_bg'))

      Text($r('app.string.guide_hero_title'))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))

      Text($r('app.string.guide_hero_subtitle'))
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
        .textAlign(TextAlign.Center)
    }
    .width('100%')
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 20, bottom: 12 })
  }

  @Builder
  authorCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        SymbolGlyph($r('sys.symbol.heart_fill'))
          .fontSize(18)
          .fontColor([$r('sys.color.icon_emphasize')])
        Text($r('app.string.guide_author_title'))
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.guide_author_message'))
        .width('100%')
        .fontSize(14)
        .lineHeight(AUTHOR_MESSAGE_LINE_HEIGHT)
        .fontColor($r('app.color.floating_card_text'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(CARD_PADDING)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
  }

  @Builder
  startAction() {
    Button($r('app.string.guide_start_action'))
      .type(ButtonType.Capsule)
      .buttonStyle(ButtonStyleMode.EMPHASIZED)
      .width('100%')
      .height(48)
      .fontSize(16)
      .enabled(!this.starting)
      .onClick(() => {
        this.startExperience();
      })
  }

  @Builder
  pageBody() {
    List({ space: 12, scroller: this.pageScroller }) {
      ListItem() {
        this.heroSection()
      }
      ListItem() {
        this.authorCard()
      }
      ListItem() {
        this.startAction()
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_LIST_START_OFFSET)
    .contentEndOffset(GUIDE_BOTTOM_INSET)
    .scrollBar(BarState.Off)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Column() {
      BlurredTitlePage({
        scrollers: [this.pageScroller],
        statusBarContentColor: this.isDarkMode ? '#FFFFFFFF' : '#FF000000',
        titleContent: (): void => this.titleRow(),
        pageContent: (): void => this.pageBody()
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
  }

  pageTransition() {
    // 未指定路由类型（如 replaceUrl）时两端同时淡入淡出；Push/Pop 只让顶层页面做透明度，减少整页合成。
    PageTransitionEnter({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionEnter({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionEnter({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionExit({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
  }
}
