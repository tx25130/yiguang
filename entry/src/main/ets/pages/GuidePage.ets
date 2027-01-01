import { common } from '@kit.AbilityKit';
import {
  BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_BAR_HEIGHT, TITLE_LIST_START_OFFSET
} from '../components/BlurredTitlePage';
import { markFirstLaunchGuideShown } from '../common/FirstLaunchGuide';
import {
  isFirstLaunchLetterDelivered, requestOpenFirstLaunchLetter, seedFirstLaunchLetterIfNeeded
} from '../common/FirstLaunchLetter';

const GUIDE_BOTTOM_INSET: number = 32;
const HERO_ICON_SIZE: number = 84;
const HERO_ICON_FONT_SIZE: number = 36;
const CARD_PADDING: number = 16;
const AUTHOR_MESSAGE_LINE_HEIGHT: number = 24;
const FEATURE_SLIDE_HEIGHT: number = 320;

/** 首次启动功能特性轮播的一屏内容；四条能力按「每个特性条目一屏」拆分展示。 */
interface GuideFeatureSlide {
  section: Resource;
  title: Resource;
  detail: Resource;
  icon: Resource;
}

/**
 * 首次启动引导页：首次启动（preferences 无 firstLaunchGuideShown 标记）由 EntryAbility 加载；
 * 先展示四屏「功能特性介绍」轮播，再进入欢迎页与「作者想说的话」；
 * 点击「开始使用」沿用既有逻辑写入标记并 replaceUrl 进入 pages/Index。
 */
@Entry
@Component
struct GuidePage {
  @StorageProp('isDarkMode') isDarkMode: boolean = false;
  private pageScroller: Scroller = new Scroller();
  private featureSwiperController: SwiperController = new SwiperController();
  private starting: boolean = false;
  @State private showFeatureIntro: boolean = true;
  @State private featureIndex: number = 0;
  private features: GuideFeatureSlide[] = [
    {
      section: $r('app.string.guide_features_home'),
      title: $r('app.string.guide_features_import_title'),
      detail: $r('app.string.guide_features_import_detail'),
      icon: $r('sys.symbol.picture')
    },
    {
      section: $r('app.string.guide_features_time'),
      title: $r('app.string.guide_features_letter_title'),
      detail: $r('app.string.guide_features_letter_detail'),
      icon: $r('sys.symbol.paperplane_fill')
    },
    {
      section: $r('app.string.guide_features_time'),
      title: $r('app.string.guide_features_schedule_title'),
      detail: $r('app.string.guide_features_schedule_detail'),
      icon: $r('sys.symbol.calendar_fill')
    },
    {
      section: $r('app.string.guide_features_time'),
      title: $r('app.string.guide_features_card_title'),
      detail: $r('app.string.guide_features_card_detail'),
      icon: $r('sys.symbol.rectangle_grid_1x2')
    }
  ];

  private async startExperience(): Promise<void> {
    if (this.starting) {
      return;
    }
    this.starting = true;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (context) {
      await seedFirstLaunchLetterIfNeeded(context);
      markFirstLaunchGuideShown(context);
      if (isFirstLaunchLetterDelivered(context)) {
        requestOpenFirstLaunchLetter();
      }
    }
    this.getUIContext().getRouter().replaceUrl({ url: 'pages/Index' }).catch(() => {
      this.starting = false;
    });
  }

  private nextFeature(): void {
    if (this.featureIndex < this.features.length - 1) {
      this.featureSwiperController.showNext();
      return;
    }
    this.showFeatureIntro = false;
    setTimeout((): void => {
      try {
        this.pageScroller.scrollTo({ xOffset: 0, yOffset: -TITLE_LIST_START_OFFSET, animation: false });
      } catch {
        // 页面切换瞬间列表尚未挂载时忽略回到顶部。
      }
    }, 0);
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
  featureHeader() {
    Column({ space: 6 }) {
      Text($r('app.string.guide_features_title'))
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))
      Text($r('app.string.guide_features_subtitle'))
        .fontSize(13)
        .lineHeight(19)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding({ top: 20, bottom: 8 })
  }

  @Builder
  featureSlide(slide: GuideFeatureSlide) {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        SymbolGlyph(slide.icon)
          .fontSize(20)
          .fontColor([$r('sys.color.icon_emphasize')])
        Text(slide.section)
          .fontSize(13)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('sys.color.font_secondary'))
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(slide.title)
        .width('100%')
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.floating_card_text'))

      Text(slide.detail)
        .width('100%')
        .fontSize(15)
        .lineHeight(24)
        .fontColor($r('app.color.floating_card_text'))
    }
    .width('100%')
    .height('100%')
    .padding(CARD_PADDING)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .accessibilityGroup(true)
  }

  @Builder
  featureCarousel() {
    Swiper(this.featureSwiperController) {
      ForEach(this.features, (slide: GuideFeatureSlide, index: number) => {
        this.featureSlide(slide)
      }, (_slide: GuideFeatureSlide, index: number): string => index.toString())
    }
    .width('100%')
    .height(FEATURE_SLIDE_HEIGHT)
    .indicator(false)
    .loop(false)
    .cachedCount(1)
    .onChange((index: number | string): void => {
      this.featureIndex = typeof index === 'number' ? index : Number(index);
    })
  }

  @Builder
  featureIndicator() {
    Row({ space: 8 }) {
      Row({ space: 6 }) {
        ForEach(this.features, (_slide: GuideFeatureSlide, index: number) => {
          Row()
            .width(index === this.featureIndex ? 18 : 6)
            .height(6)
            .borderRadius(3)
            .backgroundColor(index === this.featureIndex ?
              $r('sys.color.icon_emphasize') : $r('sys.color.icon_secondary'))
        }, (_slide: GuideFeatureSlide, index: number): string => index.toString())
      }
      .alignItems(VerticalAlign.Center)

      Text($r('app.string.guide_features_indicator', this.featureIndex + 1, this.features.length))
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(VerticalAlign.Center)
  }

  @Builder
  featureNextAction() {
    Button($r('app.string.guide_features_next'))
      .type(ButtonType.Capsule)
      .buttonStyle(ButtonStyleMode.EMPHASIZED)
      .width('100%')
      .height(48)
      .fontSize(16)
      .enabled(!this.starting)
      .onClick((): void => {
        this.nextFeature();
      })
  }

  @Builder
  featureIntroBody() {
    List({ space: 12, scroller: this.pageScroller }) {
      ListItem() {
        this.featureHeader()
      }
      ListItem() {
        this.featureCarousel()
      }
      ListItem() {
        this.featureIndicator()
      }
      ListItem() {
        this.featureNextAction()
      }
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_LIST_START_OFFSET)
    .contentEndOffset(GUIDE_BOTTOM_INSET)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  guideContent() {
    if (this.showFeatureIntro) {
      this.featureIntroBody()
    } else {
      this.pageBody()
    }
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
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  build() {
    Column() {
      BlurredTitlePage({
        scrollers: [this.pageScroller],
        statusBarContentColor: this.isDarkMode ? '#FFFFFFFF' : '#FF000000',
        titleContent: (): void => this.titleRow(),
        pageContent: (): void => this.guideContent()
      })
    }
    .width('100%')
    .height('100%')
    .backgroundColor($r('app.color.floating_page_bg'))
  }
}
