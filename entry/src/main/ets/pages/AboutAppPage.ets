import { common } from '@kit.AbilityKit';
import { bundleManager } from '@kit.AbilityKit';
import { HdsListItemCard, PrefixCustomBuilder, SuffixArrow } from '@kit.UIDesignKit';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { requestJson } from '../common/HttpClient';
import { compareVersionNames, normalizeVersionTag } from '../common/AppVersion';
import { currentConfirmDialogMaterial } from '../common/SheetMaterial';

const GITHUB_REPO_URL: string = 'https://github.com/tx25130/yiguang';
const GITHUB_RELEASES_URL: string = 'https://github.com/tx25130/yiguang/releases/latest';
const GITHUB_LATEST_API_URL: string =
  'https://api.github.com/repos/tx25130/yiguang/releases/latest';

interface GitHubReleaseInfo {
  tag_name?: string;
  html_url?: string;
}

/**
 * 「关于应用」二级页：版本信息 + 检查更新 + GitHub 仓库/Release 外链。
 * 不自动请求更新接口，仅在用户点击「检查更新」时请求 GitHub API。
 */
@Entry
@Component
struct AboutAppPage {
  @State private appVersion: string = '';
  @State private appVersionCode: number = 0;
  @State private checkingUpdate: boolean = false;

  aboutToAppear(): void {
    try {
      const bundleInfo = bundleManager.getBundleInfoForSelfSync(
        bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT
      );
      this.appVersion = bundleInfo.versionName;
      this.appVersionCode = bundleInfo.versionCode;
    } catch (error) {
      this.appVersion = '';
      this.appVersionCode = 0;
    }
  }

  private versionText(): ResourceStr {
    if (this.appVersion.length === 0) {
      return $r('app.string.settings_about_version_unknown');
    }
    return $r('app.string.about_app_version_value', this.appVersion, this.appVersionCode);
  }

  private checkUpdateSubtitle(): ResourceStr {
    return this.checkingUpdate ? $r('app.string.about_app_checking') :
      $r('app.string.about_app_check_subtitle');
  }

  private toast(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      // Toast 不可用时忽略。
    }
  }

  private openExternal(url: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      this.toast($r('app.string.about_app_open_failed'));
      return;
    }
    context.startAbility({
      action: 'ohos.want.action.viewData',
      entities: ['entity.system.browsable'],
      uri: url
    }).catch((): void => {
      this.toast($r('app.string.about_app_open_failed'));
    });
  }

  private showLatestDialog(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.about_app_latest_title'),
      message: $r('app.string.about_app_latest_message', this.appVersion),
      systemMaterial: currentConfirmDialogMaterial(),
      confirm: {
        value: $r('app.string.about_app_known'),
        action: (): void => {}
      }
    });
  }

  private showNewVersionDialog(tag: string, url: string): void {
    const targetUrl: string = url.length > 0 ? url : GITHUB_RELEASES_URL;
    this.getUIContext().showAlertDialog({
      title: $r('app.string.about_app_new_title'),
      message: $r('app.string.about_app_new_message', tag, this.appVersion),
      systemMaterial: currentConfirmDialogMaterial(),
      primaryButton: {
        value: $r('app.string.time_cancel'),
        action: (): void => {}
      },
      secondaryButton: {
        value: $r('app.string.about_app_view_release'),
        action: (): void => {
          this.openExternal(targetUrl);
        }
      }
    });
  }

  private async checkUpdate(): Promise<void> {
    if (this.checkingUpdate) {
      return;
    }
    this.checkingUpdate = true;
    try {
      const response = await requestJson(GITHUB_LATEST_API_URL, {
        headers: {
          'Accept': 'application/vnd.github+json',
          'User-Agent': 'yiguang-harmonyos'
        },
        connectTimeout: 6000,
        readTimeout: 6000
      });
      const info: GitHubReleaseInfo = response.json as GitHubReleaseInfo;
      const tag: string = typeof info.tag_name === 'string' ? info.tag_name : '';
      const latestVersion: string = normalizeVersionTag(tag);
      if (tag.length === 0 || latestVersion.length === 0) {
        this.toast($r('app.string.about_app_check_failed'));
        return;
      }
      if (compareVersionNames(latestVersion, this.appVersion) > 0) {
        const url: string = typeof info.html_url === 'string' ? info.html_url : '';
        this.showNewVersionDialog(tag, url);
      } else {
        this.showLatestDialog();
      }
    } catch (error) {
      this.toast($r('app.string.about_app_check_failed'));
    } finally {
      this.checkingUpdate = false;
    }
  }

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
  brandCard() {
    ListItem() {
      Column({ space: 8 }) {
        Image($r('app.media.startIcon'))
          .width(72)
          .height(72)
          .objectFit(ImageFit.Cover)
          .borderRadius(16)
        Text($r('app.string.EntryAbility_label'))
          .fontSize(20)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
        Text($r('app.string.guide_hero_subtitle'))
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .textAlign(TextAlign.Center)
        Text(this.versionText())
          .fontSize(13)
          .fontColor($r('sys.color.font_secondary'))
          .margin({ top: 2 })
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 22, bottom: 22 })
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Center)
    }
    .width('100%')
  }

  @Builder
  actionRow(icon: Resource, title: Resource, subtitle: ResourceStr, onClick: () => void) {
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
        onClick: onClick
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  aboutList() {
    this.brandCard()
    this.actionRow($r('sys.symbol.arrow_clockwise'), $r('app.string.about_app_check_update'),
      this.checkUpdateSubtitle(), (): void => {
        if (!this.checkingUpdate) {
          this.checkUpdate().catch((): void => {});
        }
      })
    this.actionRow($r('sys.symbol.link'), $r('app.string.about_app_repo_title'),
      $r('app.string.about_app_repo_subtitle'), (): void => {
        this.openExternal(GITHUB_REPO_URL);
      })
    this.actionRow($r('sys.symbol.arrow_down_circle'), $r('app.string.about_app_release_title'),
      $r('app.string.about_app_release_subtitle'), (): void => {
        this.openExternal(GITHUB_RELEASES_URL);
      })
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_about_app'),
        listContent: (): void => this.aboutList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
