import { SettingsArticleItem, SettingsArticlePage } from '../components/SettingsArticlePage';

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
      key: 'calendar',
      title: $r('app.string.settings_features_calendar_title'),
      detail: $r('app.string.settings_features_calendar_detail')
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
}
