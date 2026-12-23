import { SettingsArticleItem, SettingsArticlePage } from '../components/SettingsArticlePage';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';

@Entry
@Component
struct ProjectSettingsPage {
  private items: SettingsArticleItem[] = [
    {
      key: 'author',
      title: $r('app.string.settings_project_author_title'),
      detail: $r('app.string.settings_project_author_detail')
    }
  ];

  build() {
    Column() {
      SettingsArticlePage({
        title: $r('app.string.settings_about_project'),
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
