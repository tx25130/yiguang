import { SettingsArticleItem, SettingsArticlePage } from '../components/SettingsArticlePage';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';

@Entry
@Component
struct FeatureSettingsPage {
  private items: SettingsArticleItem[] = [
    {
      key: 'library',
      title: $r('app.string.settings_features_library_title'),
      detail: $r('app.string.settings_features_library_detail')
    },
    {
      key: 'discover',
      title: $r('app.string.settings_features_discover_title'),
      detail: $r('app.string.settings_features_discover_detail')
    },
    {
      key: 'time',
      title: $r('app.string.settings_features_time_title'),
      detail: $r('app.string.settings_features_time_detail')
    },
    {
      key: 'mine',
      title: $r('app.string.settings_features_mine_title'),
      detail: $r('app.string.settings_features_mine_detail')
    }
  ];

  build() {
    Column() {
      SettingsArticlePage({
        title: $r('app.string.settings_about_features'),
        items: this.items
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
