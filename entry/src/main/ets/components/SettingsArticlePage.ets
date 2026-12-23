import { SettingsPageLayout } from './SettingsPageLayout';

export interface SettingsArticleItem {
  key: string;
  title: Resource;
  detail: Resource;
  actionLabel?: Resource;
  onAction?: () => void;
}

/** 只读说明类设置页通用骨架：标题 + 卡片列表（与 NotesSettingsPage 卡片同款视觉），可选卡片操作按钮。 */
@Component
export struct SettingsArticlePage {
  @Prop title: Resource = $r('app.string.settings_title');
  items: SettingsArticleItem[] = [];

  @Builder
  articleCard(item: SettingsArticleItem) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(item.title)
          .layoutWeight(1)
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))

        if (item.actionLabel && item.onAction) {
          Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
            Text(item.actionLabel)
              .fontSize(13)
              .fontColor($r('sys.color.icon_emphasize'))
          }
          .height(28)
          .padding({ left: 10, right: 10 })
          .onClick(() => {
            item.onAction?.();
          })
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(item.detail)
        .width('100%')
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
  }

  @Builder
  articleList() {
    ForEach(this.items, (item: SettingsArticleItem): void => {
      ListItem() {
        this.articleCard(item)
      }
    }, (item: SettingsArticleItem): string => item.key)
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: this.title,
        listContent: (): void => this.articleList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
