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
    PageTransitionEnter({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
  }
}
