import { common } from '@kit.AbilityKit';
import { HdsListItemCard, SuffixArrow, SuffixSwitch } from '@kit.UIDesignKit';
import { KEY_HDS_LEVEL, KEY_STYLE } from '../common/BottomBarMaterial';
import { KEY_PHOTO_LOADING_ANIMATION } from '../common/PhotoLoadingAnimation';
import { KEY_DEFAULT_TITLE } from '../common/DefaultTitle';
import { KEY_HERO_SWITCH_ANIMATION } from '../common/HeroSwitchAnimation';
import {
  DEFAULT_SHOW_DISCOVER_TAB, KEY_SHOW_DISCOVER_TAB, saveShowDiscoverTabSetting
} from '../common/ShowDiscoverTab';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';

export interface MaterialSettingsRouteParams {
  settingKey: string;
}

@Entry
@Component
struct SettingsPage {
  @StorageLink(KEY_SHOW_DISCOVER_TAB) showDiscoverTab: boolean = DEFAULT_SHOW_DISCOVER_TAB;

  private setShowDiscoverTab(isOn: boolean): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      saveShowDiscoverTabSetting(context, isOn);
    } else {
      AppStorage.setOrCreate(KEY_SHOW_DISCOVER_TAB, isOn);
    }
  }

  @Builder
  showDiscoverEntry() {
    ListItem() {
      HdsListItemCard({
        textItem: { primaryText: { text: $r('app.string.settings_show_discover_tab') } },
        suffixItem: new SuffixSwitch({
          isCheck: this.showDiscoverTab,
          onChange: (isOn: boolean): void => {
            this.setShowDiscoverTab(isOn);
          }
        }),
        cardHeight: 56,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  materialEntry(title: Resource, settingKey: string) {
    ListItem() {
      HdsListItemCard({
        textItem: { primaryText: { text: title } },
        suffixItem: new SuffixArrow({ color: $r('sys.color.icon_fourth') }),
        cardHeight: 56,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        onClick: (): void => {
          const params: MaterialSettingsRouteParams = { settingKey: settingKey };
          this.getUIContext().getRouter().pushUrl({ url: 'pages/MaterialSettingsPage', params: params });
        }
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  groupHeader(title: Resource) {
    ListItem() {
      Text(title)
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
        .width('100%')
        .padding({ left: 0, top: 8, bottom: 8 })
    }
    .width('100%')
  }

  @Builder
  materialEntries() {
    // 外观：底栏材质 / 沉浸样式（主题循环只在「我的」页右上角胶囊，不设列表入口）。
    this.groupHeader($r('app.string.settings_group_appearance'))
    this.materialEntry($r('app.string.settings_bottom_bar_material'), KEY_HDS_LEVEL)
    this.materialEntry($r('app.string.settings_immersive_style'), KEY_STYLE)
    this.showDiscoverEntry()
    // 首页：默认打开标题栏 / 照片加载动画。
    this.groupHeader($r('app.string.settings_group_home'))
    this.materialEntry($r('app.string.settings_default_title'), KEY_DEFAULT_TITLE)
    this.materialEntry($r('app.string.settings_photo_loading_animation'), KEY_PHOTO_LOADING_ANIMATION)
    // 发现：图片切换动画。
    this.groupHeader($r('app.string.settings_group_discover'))
    this.materialEntry($r('app.string.settings_hero_switch_animation'), KEY_HERO_SWITCH_ANIMATION)
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_title'),
        listContent: (): void => this.materialEntries()
      })
    }
    .width('100%')
    .height('100%')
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
