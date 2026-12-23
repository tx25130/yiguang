import { SettingsArticleItem, SettingsArticlePage } from '../components/SettingsArticlePage';

@Entry
@Component
struct ThanksSettingsPage {
  private items: SettingsArticleItem[] = [
    {
      key: 'use',
      title: $r('app.string.settings_thanks_use_title'),
      detail: $r('app.string.settings_thanks_use_detail')
    },
    {
      key: 'credits',
      title: $r('app.string.settings_thanks_credits_title'),
      detail: $r('app.string.settings_thanks_credits_detail')
    }
  ];

  build() {
    Column() {
      SettingsArticlePage({
        title: $r('app.string.settings_about_thanks'),
        items: this.items
      })
    }
    .width('100%')
    .height('100%')
  }
}
