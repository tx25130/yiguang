import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { currentConfirmDialogMaterial } from '../common/SheetMaterial';
import { loadUserAvatarPixelMap } from '../common/UserAvatar';
import {
  clearUserAccount,
  KEY_USER_ACCOUNT_AVATAR_URI,
  KEY_USER_ACCOUNT_LOGGED_IN,
  KEY_USER_ACCOUNT_NICK_NAME,
  loadUserAccount,
  loginWithHuaweiAccount,
  verifyHuaweiIdState
} from '../common/UserAccount';

@Entry
@Component
struct UserSettingsPage {
  @StorageProp(KEY_USER_ACCOUNT_LOGGED_IN) loggedIn: boolean = false;
  @StorageProp(KEY_USER_ACCOUNT_NICK_NAME) nickName: string = '';
  @StorageProp(KEY_USER_ACCOUNT_AVATAR_URI) @Watch('onAvatarUriChange') avatarUri: string = '';
  @State loggingIn: boolean = false;
  @State avatarLoadFailed: boolean = false;
  @State private avatarPixelMap: image.PixelMap | undefined = undefined;

  aboutToAppear(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      return;
    }
    loadUserAccount(context);
    verifyHuaweiIdState(context);
    this.loadAvatar();
  }

  private loadAvatar(): void {
    const uri: string = this.avatarUri;
    if (!this.loggedIn || uri.length === 0) {
      this.avatarPixelMap = undefined;
      return;
    }
    loadUserAvatarPixelMap(uri).then((pixelMap: image.PixelMap | null): void => {
      if (this.loggedIn && this.avatarUri === uri && pixelMap !== null) {
        this.avatarPixelMap = pixelMap;
      }
    }).catch((): void => {
      // 下载/解码失败时回退到远程 Image 加载。
    });
  }

  private onAvatarUriChange(): void {
    this.avatarLoadFailed = false;
    this.avatarPixelMap = undefined;
    this.loadAvatar();
  }

  private displayName(): ResourceStr {
    if (!this.loggedIn) {
      return $r('app.string.settings_about_user_not_logged');
    }
    return this.nickName.length > 0 ? this.nickName : $r('app.string.settings_user_default_nickname');
  }

  private async login(): Promise<void> {
    if (this.loggingIn) {
      return;
    }
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.settings_user_login_failed')
      });
      return;
    }
    this.loggingIn = true;
    try {
      const result = await loginWithHuaweiAccount(context);
      if (!result.ok && !result.cancelled) {
        this.getUIContext().getPromptAction().showToast({
          message: $r('app.string.settings_user_login_failed')
        });
      }
    } finally {
      this.loggingIn = false;
    }
  }

  private confirmLogout(): void {
    this.getUIContext().showAlertDialog({
      title: $r('app.string.settings_user_logout_confirm_title'),
      message: $r('app.string.settings_user_logout_confirm_message'),
      systemMaterial: currentConfirmDialogMaterial(),
      primaryButton: {
        value: $r('app.string.settings_user_logout_cancel'),
        action: (): void => {}
      },
      secondaryButton: {
        value: $r('app.string.settings_user_logout_confirm'),
        fontColor: $r('sys.color.warning'),
        action: (): void => {
          const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
          if (context) {
            clearUserAccount(context);
          }
        }
      }
    });
  }

  @Builder
  avatarView() {
    if (this.loggedIn && this.avatarUri.length > 0 && !this.avatarLoadFailed) {
      Image(this.avatarPixelMap ?? this.avatarUri)
        .width(64)
        .height(64)
        .borderRadius(32)
        .objectFit(ImageFit.Cover)
        .draggable(false)
        .syncLoad(this.avatarPixelMap === undefined)
        .onError(() => {
          this.avatarLoadFailed = true;
        })
    } else {
      SymbolGlyph($r('sys.symbol.person_crop_circle_fill'))
        .fontSize(64)
        .fontColor([this.loggedIn ? $r('sys.color.icon_emphasize') : $r('sys.color.icon_fourth')])
    }
  }

  @Builder
  accountCard() {
    ListItem() {
      Column({ space: 16 }) {
        Row({ space: 14 }) {
          this.avatarView()
          Column({ space: 6 }) {
            Text(this.displayName())
              .fontSize(20)
              .fontWeight(FontWeight.Medium)
              .fontColor($r('app.color.floating_card_text'))
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(this.loggedIn ? $r('app.string.settings_user_logged_in_status') :
              $r('app.string.settings_user_not_logged_hint'))
              .fontSize(13)
              .fontColor($r('sys.color.font_secondary'))
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        if (this.loggedIn) {
          Button($r('app.string.settings_user_logout_action'))
            .type(ButtonType.Capsule)
            .buttonStyle(ButtonStyleMode.NORMAL)
            .fontColor($r('sys.color.warning'))
            .width('100%')
            .height(40)
            .onClick(() => {
              this.confirmLogout();
            })
        } else {
          Button(this.loggingIn ? $r('app.string.settings_user_login_pending') :
            $r('app.string.settings_user_login_action'))
            .type(ButtonType.Capsule)
            .buttonStyle(ButtonStyleMode.EMPHASIZED)
            .width('100%')
            .height(40)
            .enabled(!this.loggingIn)
            .onClick(() => {
              this.login();
            })
        }
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)
      .padding(16)
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
    }
  }

  @Builder
  accountInfoCard() {
    ListItem() {
      Column({ space: 6 }) {
        Text($r('app.string.settings_user_account_title'))
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Text($r('app.string.settings_user_account_detail'))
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
  }

  @Builder
  userList() {
    this.accountCard()
    this.accountInfoCard()
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_about_user'),
        listContent: (): void => this.userList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
