import { SettingsArticleItem, SettingsArticlePage } from '../components/SettingsArticlePage';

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
}
