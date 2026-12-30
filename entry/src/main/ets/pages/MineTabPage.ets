import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { HdsListItemCard, PrefixCustomBuilder, SuffixArrow } from '@kit.UIDesignKit';
import { BlurredTitlePage, CONTENT_MAX_WIDTH, PAGE_SIDE_PADDING, TITLE_LIST_START_OFFSET } from '../components/BlurredTitlePage';
import { GlassCapsule } from '../components/GlassCapsule';
import { saveThemeMode } from '../common/ThemeMode';
import {
  KEY_USER_ACCOUNT_AVATAR_URI,
  KEY_USER_ACCOUNT_LOGGED_IN,
  KEY_USER_ACCOUNT_NICK_NAME
} from '../common/UserAccount';
import { loadUserAvatarPixelMap } from '../common/UserAvatar';

/**
 * 「我的」页（底栏第 4 页签）：右上角玻璃胶囊（主题三态循环 + 设置入口，自时光页原样迁移）；
 * 正文顶部为「用户」入口（未登录或显示华为账号昵称/头像），下方分「了解驿光」「帮助与反馈」「关于」三组
 * （功能特性/已知问题/反馈建议/作者说明/感谢，均为只读二级页）；主题三态循环也只在本页右上角胶囊，
 * 其余设置项全部在设置页（SettingsPage，四组六入口：外观/首页/发现/时光），两页不重复。
 * 与 HomePage/MinePage 同为普通 @Component（非 @Entry，不登记 main_pages.json），由 Index 作为 TabContent 使用。
 */
@Component
export struct MineTabPage {
  @Prop bottomInset: number = 0;
  @StorageLink('themeMode') themeMode: string = 'system';
  @StorageProp(KEY_USER_ACCOUNT_LOGGED_IN) userLoggedIn: boolean = false;
  @StorageProp(KEY_USER_ACCOUNT_NICK_NAME) userNickName: string = '';
  @StorageProp(KEY_USER_ACCOUNT_AVATAR_URI) @Watch('onUserAvatarUriChange') userAvatarUri: string = '';
  @State userAvatarLoadFailed: boolean = false;
  @State private userAvatarPixelMap: image.PixelMap | undefined = undefined;

  private pageScroller: Scroller = new Scroller();

  aboutToAppear(): void {
    this.loadUserAvatar();
  }

  private loadUserAvatar(): void {
    const uri: string = this.userAvatarUri;
    if (!this.userLoggedIn || uri.length === 0) {
      this.userAvatarPixelMap = undefined;
      return;
    }
    loadUserAvatarPixelMap(uri).then((pixelMap: image.PixelMap | null): void => {
      if (this.userLoggedIn && this.userAvatarUri === uri && pixelMap !== null) {
        this.userAvatarPixelMap = pixelMap;
      }
    }).catch((): void => {
      // 下载/解码失败时回退到远程 Image 加载。
    });
  }

  private onUserAvatarUriChange(): void {
    this.userAvatarLoadFailed = false;
    this.userAvatarPixelMap = undefined;
    this.loadUserAvatar();
  }

  private userPrimaryText(): ResourceStr {
    if (!this.userLoggedIn) {
      return $r('app.string.settings_about_user_not_logged');
    }
    return this.userNickName.length > 0 ? this.userNickName : $r('app.string.settings_user_default_nickname');
  }

  private userSecondaryText(): Resource {
    return this.userLoggedIn ? $r('app.string.mine_user_logged_in_subtitle') :
      $r('app.string.mine_user_logged_out_subtitle');
  }

  private async setThemeMode(mode: string): Promise<void> {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
    if (!context) {
      return;
    }
    await saveThemeMode(context, mode);
  }

  private themeIcon(): Resource {
    if (this.themeMode === 'dark') {
      return $r('sys.symbol.moon_fill');
    }
    if (this.themeMode === 'light') {
      return $r('sys.symbol.sun_max_fill');
    }
    return $r('sys.symbol.circle_lefthalf_inset_filled');
  }

  private nextThemeMode(): string {
    if (this.themeMode === 'system') {
      return 'dark';
    }
    if (this.themeMode === 'dark') {
      return 'light';
    }
    return 'system';
  }

  private themeActionLabel(): Resource {
    const nextMode: string = this.nextThemeMode();
    if (nextMode === 'dark') {
      return $r('app.string.mine_theme_to_dark');
    }
    if (nextMode === 'light') {
      return $r('app.string.mine_theme_to_light');
    }
    return $r('app.string.mine_theme_to_system');
  }

  @Builder
  capsuleActions() {
    Row() {
      Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        SymbolGlyph(this.themeIcon())
          .fontSize(20)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(40)
      .height(40)
      .padding(0)
      .accessibilityText(this.themeActionLabel())
      .onClick(() => {
        this.setThemeMode(this.nextThemeMode());
      })

      Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
        SymbolGlyph($r('sys.symbol.gearshape'))
          .fontSize(20)
          .fontColor([$r('sys.color.icon_emphasize')])
      }
      .width(40)
      .height(40)
      .padding(0)
      .accessibilityText($r('app.string.mine_settings'))
      .onClick(() => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/SettingsPage' });
      })
    }
    .height('100%')
    .alignItems(VerticalAlign.Center)
    .padding({ left: 0, right: 0 })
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

  /** 入口行与 SettingsPage.materialEntry 同源样式（HdsListItemCard + SuffixArrow），增加系统图标与副标题。 */
  @Builder
  entryIcon(icon: Resource) {
    Column() {
      SymbolGlyph(icon)
        .fontSize(20)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width(24)
    .height(24)
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
  }

  @Builder
  entryRow(icon: Resource, title: Resource, subtitle: Resource, url: string) {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon(icon);
        }),
        textItem: {
          primaryText: { text: title },
          secondaryText: { text: subtitle }
        },
        suffixItem: new SuffixArrow({ color: $r('sys.color.icon_fourth') }),
        cardHeight: 68,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        onClick: (): void => {
          this.getUIContext().getRouter().pushUrl({ url: url });
        }
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  userEntryAvatar() {
    if (this.userLoggedIn && this.userAvatarUri.length > 0 && !this.userAvatarLoadFailed) {
      Image(this.userAvatarPixelMap ?? this.userAvatarUri)
        .width(36)
        .height(36)
        .borderRadius(18)
        .objectFit(ImageFit.Cover)
        .draggable(false)
        .syncLoad(this.userAvatarPixelMap === undefined)
        .onError(() => {
          this.userAvatarLoadFailed = true;
        })
    } else {
      SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
        .fontSize(36)
        .fontColor([this.userLoggedIn ? $r('sys.color.icon_emphasize') : $r('sys.color.icon_fourth')])
    }
  }

  /** 顶部「用户」入口：未登录显示「未登录」，已登录显示华为账号昵称/头像。 */
  @Builder
  userEntries() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.userEntryAvatar();
        }),
        textItem: {
          primaryText: { text: this.userPrimaryText() },
          secondaryText: { text: this.userSecondaryText() }
        },
        suffixItem: new SuffixArrow({ color: $r('sys.color.icon_fourth') }),
        cardHeight: 72,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        onClick: (): void => {
          this.getUIContext().getRouter().pushUrl({ url: 'pages/UserSettingsPage' });
        }
      })
      .width('100%')
    }
    .width('100%')
  }

  /** 了解驿光组：功能特性独立成组。 */
  @Builder
  featureEntries() {
    this.groupHeader($r('app.string.mine_group_features'))
    this.entryRow($r('sys.symbol.lightbulb'), $r('app.string.settings_about_features'),
      $r('app.string.mine_entry_features_subtitle'), 'pages/FeatureSettingsPage')
  }

  /** 帮助与反馈组：已知问题 / 反馈建议。 */
  @Builder
  helpEntries() {
    this.groupHeader($r('app.string.mine_group_help'))
    this.entryRow($r('sys.symbol.exclamationmark_circle'), $r('app.string.settings_notes'),
      $r('app.string.mine_entry_issues_subtitle'), 'pages/NotesSettingsPage')
    this.entryRow($r('sys.symbol.envelope'), $r('app.string.settings_about_feedback'),
      $r('app.string.mine_entry_feedback_subtitle'), 'pages/FeedbackSettingsPage')
  }

  /** 关于组：关于应用 / 作者说明 / 感谢。 */
  @Builder
  aboutEntries() {
    this.groupHeader($r('app.string.settings_group_about'))
    this.entryRow($r('sys.symbol.info_circle'), $r('app.string.settings_about_app'),
      $r('app.string.mine_entry_about_app_subtitle'), 'pages/AboutAppPage')
    this.entryRow($r('sys.symbol.person'), $r('app.string.settings_about_project'),
      $r('app.string.mine_entry_author_subtitle'), 'pages/ProjectSettingsPage')
    this.entryRow($r('sys.symbol.heart'), $r('app.string.settings_about_thanks'),
      $r('app.string.mine_entry_thanks_subtitle'), 'pages/ThanksSettingsPage')
  }

  /** 正文：顶部用户占位入口 + 关于组列表。宽度上限/横向留白/滚动绑定渐变模糊与 SettingsPageLayout 同款；
   *  必须抽成 @Builder 方法引用，不可在 pageContent 箭头函数里内联组件链——
   *  BlurredTitlePage 的 pageContent 是 @BuilderParam，内联组件链会 jscrash
   *  （TypeError: Cannot read property width of undefined，实机归因）。 */
  @Builder
  pageBody() {
    List({ space: 12, scroller: this.pageScroller }) {
      this.userEntries()
      this.featureEntries()
      this.helpEntries()
      this.aboutEntries()
    }
    .width('100%')
    .height('100%')
    .constraintSize({ maxWidth: CONTENT_MAX_WIDTH })
    .padding({ left: PAGE_SIDE_PADDING, right: PAGE_SIDE_PADDING })
    .contentStartOffset(TITLE_LIST_START_OFFSET)
    .contentEndOffset(this.bottomInset)
    .scrollBar(BarState.Off)
    .edgeEffect(EdgeEffect.Spring, { alwaysEnabled: true })
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
  }

  @Builder
  titleRow() {
    Row() {
      Blank()
      GlassCapsule({
        capsuleWidth: 80,
        capsuleHeight: 40,
        content: (): void => { this.capsuleActions(); }
      })
    }
    .width('100%')
    .height('100%')
  }

  build() {
    BlurredTitlePage({
      scrollers: [this.pageScroller],
      titleContent: (): void => this.titleRow(),
      pageContent: (): void => this.pageBody()
    })
  }
}