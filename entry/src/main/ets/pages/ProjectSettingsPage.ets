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
    PageTransitionEnter({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
  }
}
