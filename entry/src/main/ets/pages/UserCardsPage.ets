import { HdsListItemCard, PrefixCustomBuilder, SuffixArrow } from '@kit.UIDesignKit';
import { SettingsPageLayout } from '../components/SettingsPageLayout';

/**
 * 「用户卡片」子页：从「我的 → 用户信息 → 用户卡片」进入，集中展示个人卡片入口；
 * 当前提供「本人卡片」（进入 pages/SelfCardSettingsPage），后续其他个人卡片在此追加。
 */
@Entry
@Component
struct UserCardsPage {
  @Builder
  cardEntryIcon() {
    Column() {
      SymbolGlyph($r('sys.symbol.person_badge_heart_fill'))
        .fontSize(20)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width(24)
    .height(24)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  selfCardEntryCard() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.cardEntryIcon();
        }),
        textItem: {
          primaryText: { text: $r('app.string.settings_self_card_title') },
          secondaryText: { text: $r('app.string.settings_self_card_hint') }
        },
        suffixItem: new SuffixArrow({ color: $r('sys.color.icon_fourth') }),
        cardHeight: 68,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        onClick: (): void => { this.getUIContext().getRouter().pushUrl({ url: 'pages/SelfCardSettingsPage' }); }
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  cardList() {
    this.selfCardEntryCard()
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.user_cards_title'),
        listContent: (): void => this.cardList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
