const TITLE_HEIGHT: number = 56;
const UNDERLINE_WIDTH: number = 24;
const CAPSULE_HEIGHT: number = 36;
const PAGE_DURATION: number = 280;

enum TitleMotion {
  Underline,
  LabelFade,
  Capsule
}

interface PreviewTab {
  title: Resource;
  firstCard: Resource;
  secondCard: Resource;
}

@Entry
@Component
struct TopTabMotionPage {
  @State private motion: TitleMotion = TitleMotion.Underline;
  @State private selectedTab: number = 0;
  @State private indicatorTab: number = 0;
  @State private previewWidth: number = 0;
  private readonly controller: SwiperController = new SwiperController();
  private readonly tabs: PreviewTab[] = [
    {
      title: $r('app.string.demo_motion_column_one'),
      firstCard: $r('app.string.demo_motion_grid_first'),
      secondCard: $r('app.string.demo_motion_grid_second')
    },
    {
      title: $r('app.string.demo_motion_column_two'),
      firstCard: $r('app.string.demo_motion_list_first'),
      secondCard: $r('app.string.demo_motion_list_second')
    },
    {
      title: $r('app.string.demo_motion_column_three'),
      firstCard: $r('app.string.demo_motion_feature_first'),
      secondCard: $r('app.string.demo_motion_feature_second')
    }
  ];

  private indicatorOffset(width: number): number {
    const tabWidth = this.previewWidth / this.tabs.length;
    return (this.indicatorTab + 0.5) * tabWidth - width / 2;
  }

  private capsuleWidth(): number {
    return Math.max(0, Math.min(104, this.previewWidth / this.tabs.length - 8));
  }

  private followSwipe(index: number, event: SwiperAnimationEvent): void {
    if (this.motion === TitleMotion.Underline && this.previewWidth > 0) {
      const progress = index - event.currentOffset / this.previewWidth;
      this.indicatorTab = Math.max(0, Math.min(this.tabs.length - 1, progress));
    }
  }

  private animateSelection(index: number): void {
    this.getUIContext().animateTo({ duration: PAGE_DURATION, curve: Curve.EaseOut }, () => {
      this.selectedTab = index;
      this.indicatorTab = index;
    });
  }

  @Builder
  motionOption(motion: TitleMotion, label: Resource) {
    Text(label)
      .height(40)
      .layoutWeight(1)
      .fontSize(13)
      .fontWeight(FontWeight.Medium)
      .textAlign(TextAlign.Center)
      .fontColor(this.motion === motion ? $r('sys.color.font_emphasize') : $r('app.color.demo_label'))
      .borderRadius(12)
      .backgroundColor(this.motion === motion ? $r('app.color.demo_motion_selection') : $r('app.color.demo_motion_card'))
      .onClick(() => {
        this.motion = motion;
      })
  }

  @Builder
  titleBar() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.motion === TitleMotion.Underline) {
        Row() {}
          .width(UNDERLINE_WIDTH)
          .height(3)
          .borderRadius(2)
          .backgroundColor($r('sys.color.font_emphasize'))
          .position({ x: 0, y: TITLE_HEIGHT - 7 })
          .translate({ x: this.indicatorOffset(UNDERLINE_WIDTH) })
      } else if (this.motion === TitleMotion.Capsule) {
        Row() {}
          .width(this.capsuleWidth())
          .height(CAPSULE_HEIGHT)
          .borderRadius(CAPSULE_HEIGHT / 2)
          .backgroundColor($r('app.color.demo_motion_selection'))
          .position({ x: 0, y: (TITLE_HEIGHT - CAPSULE_HEIGHT) / 2 })
          .translate({ x: this.indicatorOffset(this.capsuleWidth()) })
      }

      Row() {
        ForEach(this.tabs, (tab: PreviewTab, index: number) => {
          Text(tab.title)
            .height('100%')
            .layoutWeight(1)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .textAlign(TextAlign.Center)
            .fontColor(this.selectedTab === index ? $r('sys.color.font_emphasize') : $r('app.color.demo_label'))
            .opacity(this.motion === TitleMotion.LabelFade && this.selectedTab !== index ? 0.58 : 1)
            .scale({
              x: this.motion === TitleMotion.LabelFade && this.selectedTab === index ? 1.1 : 1,
              y: this.motion === TitleMotion.LabelFade && this.selectedTab === index ? 1.1 : 1
            })
            .onClick(() => {
              this.controller.changeIndex(index, true);
            })
        }, (tab: PreviewTab) => tab.title.id.toString())
      }
      .width('100%')
      .height('100%')
    }
    .width('100%')
    .height(TITLE_HEIGHT)
    .onAreaChange((_oldArea: Area, newArea: Area) => {
      this.previewWidth = newArea.width as number;
    })
  }

  @Builder
  previewCard(label: Resource) {
    Text(label)
      .fontSize(18)
      .fontWeight(FontWeight.Medium)
      .fontColor($r('app.color.demo_label'))
      .width('100%')
      .constraintSize({ minHeight: 112 })
      .padding(16)
      .borderRadius(16)
      .backgroundColor($r('app.color.demo_motion_card'))
  }

  @Builder
  previewPage(tab: PreviewTab) {
    Scroll() {
      Column({ space: 12 }) {
        this.previewCard(tab.firstCard)
        this.previewCard(tab.secondCard)
      }
      .width('100%')
      .padding({ top: 12, bottom: 16 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
  }

  build() {
    Column({ space: 8 }) {
      Text($r('app.string.demo_page_title'))
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor($r('app.color.demo_label'))
        .width('100%')

      Row({ space: 8 }) {
        this.motionOption(TitleMotion.Underline, $r('app.string.demo_motion_underline'))
        this.motionOption(TitleMotion.LabelFade, $r('app.string.demo_motion_fade'))
        this.motionOption(TitleMotion.Capsule, $r('app.string.demo_motion_capsule'))
      }
      .width('100%')

      Text($r('app.string.demo_motion_hint'))
        .fontSize(14)
        .fontColor($r('app.color.demo_desc'))
        .width('100%')

      this.titleBar()

      Swiper(this.controller) {
        ForEach(this.tabs, (tab: PreviewTab) => {
          this.previewPage(tab)
        }, (tab: PreviewTab) => tab.title.id.toString())
      }
      .width('100%')
      .layoutWeight(1)
      .vertical(false)
      .duration(PAGE_DURATION)
      .curve(Curve.EaseOut)
      .effectMode(EdgeEffect.None)
      .loop(false)
      .indicator(false)
      .onGestureSwipe((index: number, event: SwiperAnimationEvent) => {
        this.followSwipe(index, event);
      })
      .onAnimationStart((_index: number, targetIndex: number) => {
        this.animateSelection(targetIndex);
      })
      .onAnimationEnd((index: number) => {
        this.selectedTab = index;
        this.indicatorTab = index;
      })
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor($r('app.color.demo_page_bg'))
  }
}
