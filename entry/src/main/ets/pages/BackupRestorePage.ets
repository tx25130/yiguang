import { common } from '@kit.AbilityKit';
import { HdsListItemCard, PrefixCustomBuilder, SuffixSwitch } from '@kit.UIDesignKit';
import {
  BackupManifest, BackupPhase, BackupRestoreSession, applyBackupRestore, backupPhaseLabel,
  buildRestoreScope, clearPendingBackupRestoreSession, describeBackupScope, discardBackupRestore,
  getPendingBackupRestoreSession, restartApplication
} from '../common/LocalBackup';
import { formatDateTime } from '../common/TimeLetter';
import { SettingsPageLayout } from '../components/SettingsPageLayout';

/**
 * 「恢复本地备份」二级页：展示已校验的备份信息，勾选要恢复的内容（仅列出备份中包含的类别）。
 * 设置覆盖；信件与影像库增量补入，不删除当前已有信件与照片文件。
 */
@Entry
@Component
struct BackupRestorePage {
  @State private availableSettings: boolean = false;
  @State private availableLetters: boolean = false;
  @State private availableTravelLibrary: boolean = false;
  @State private includeSettings: boolean = false;
  @State private includeLetters: boolean = false;
  @State private includeTravelLibrary: boolean = false;
  @State private letterCount: number = 0;
  @State private letterPhotoCount: number = 0;
  @State private travelPhotoCount: number = 0;
  @State private infoText: string = '';
  @State private restoring: boolean = false;
  @State private backupPhase: Resource = backupPhaseLabel('preparing');
  private session: BackupRestoreSession | undefined = undefined;
  private finished: boolean = false;

  aboutToAppear(): void {
    const session: BackupRestoreSession | undefined = getPendingBackupRestoreSession();
    if (session === undefined) {
      this.toast($r('app.string.backup_restore_invalid'));
      this.getUIContext().getRouter().back();
      return;
    }
    this.session = session;
    const scope = session.manifest.included;
    this.availableSettings = scope.settings;
    this.availableLetters = scope.letters;
    this.availableTravelLibrary = scope.travelLibrary;
    this.includeSettings = scope.settings;
    this.includeLetters = scope.letters;
    this.includeTravelLibrary = scope.travelLibrary;
    this.letterCount = session.manifest.letterCount;
    this.letterPhotoCount = session.manifest.letterPhotoCount;
    this.travelPhotoCount = session.manifest.travelPhotoCount;
    this.infoText = this.buildInfoText(session);
  }

  aboutToDisappear(): void {
    if (!this.finished && this.session !== undefined) {
      const session: BackupRestoreSession = this.session;
      this.session = undefined;
      clearPendingBackupRestoreSession();
      discardBackupRestore(session).catch((): void => {});
    }
  }

  onBackPress(): boolean {
    return this.restoring;
  }

  private buildInfoText(session: BackupRestoreSession): string {
    try {
      const context = this.getUIContext().getHostContext() as common.UIAbilityContext;
      return context.resourceManager.getStringSync($r('app.string.backup_restore_info').id,
        formatDateTime(session.manifest.exportedAt), session.manifest.appVersion,
        describeBackupScope(context, session.manifest));
    } catch (error) {
      return '';
    }
  }

  private hasSelection(): boolean {
    return (this.availableSettings && this.includeSettings) ||
      (this.availableLetters && this.includeLetters) ||
      (this.availableTravelLibrary && this.includeTravelLibrary);
  }

  private toast(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      // Toast 不可用时忽略。
    }
  }

  private async restoreSelected(): Promise<void> {
    if (this.restoring) {
      return;
    }
    const session: BackupRestoreSession | undefined = this.session;
    if (session === undefined) {
      this.toast($r('app.string.backup_restore_invalid'));
      return;
    }
    if (!this.hasSelection()) {
      this.toast($r('app.string.backup_restore_none_selected'));
      return;
    }
    const context: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      this.toast($r('app.string.backup_restore_failed'));
      return;
    }
    this.restoring = true;
    const manifest: BackupManifest = session.manifest;
    const scope = buildRestoreScope(manifest.included, this.includeSettings,
      this.includeLetters, this.includeTravelLibrary);
    const effectiveManifest: BackupManifest = {
      formatVersion: manifest.formatVersion,
      appVersion: manifest.appVersion,
      versionCode: manifest.versionCode,
      exportedAt: manifest.exportedAt,
      letterCount: manifest.letterCount,
      travelPhotoCount: manifest.travelPhotoCount,
      letterPhotoCount: manifest.letterPhotoCount,
      included: scope,
      files: manifest.files
    };
    const effectiveSession: BackupRestoreSession = {
      workspaceDir: session.workspaceDir,
      extractedDir: session.extractedDir,
      manifest: effectiveManifest,
      preferences: session.preferences
    };
    try {
      await applyBackupRestore(context, effectiveSession, (phase: BackupPhase): void => {
        this.backupPhase = backupPhaseLabel(phase);
      });
      this.finished = true;
      this.session = undefined;
      clearPendingBackupRestoreSession();
      if (!restartApplication(context)) {
        this.restoring = false;
        this.toast($r('app.string.backup_restore_restart_failed'));
      }
    } catch (error) {
      this.finished = true;
      this.session = undefined;
      this.restoring = false;
      clearPendingBackupRestoreSession();
      this.toast($r('app.string.backup_restore_failed'));
      this.getUIContext().getRouter().back();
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

  @Builder
  introNote() {
    ListItem() {
      Text(this.infoText)
        .width('100%')
        .fontSize(12)
        .lineHeight(18)
        .fontColor($r('sys.color.font_secondary'))
        .padding({ left: 16, right: 16, top: 12, bottom: 12 })
        .borderRadius($r('sys.float.corner_radius_level8'))
        .backgroundColor($r('app.color.floating_card_bg'))
    }
    .width('100%')
  }

  @Builder
  settingsOption() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.gearshape'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.backup_item_settings') },
          secondaryText: { text: $r('app.string.backup_restore_item_settings_desc') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeSettings,
          onChange: (checked: boolean): void => {
            if (!this.restoring) {
              this.includeSettings = checked;
            }
          }
        }),
        cardHeight: 68,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0
      })
      .width('100%')
    }
    .width('100%')
    .opacity(this.restoring ? 0.5 : 1)
  }

  @Builder
  lettersOption() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.envelope_fill'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.backup_item_letters') },
          secondaryText: {
            text: $r('app.string.backup_restore_letters_summary', this.letterCount, this.letterPhotoCount)
          }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeLetters,
          onChange: (checked: boolean): void => {
            if (!this.restoring) {
              this.includeLetters = checked;
            }
          }
        }),
        cardHeight: 84,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0
      })
      .width('100%')
    }
    .width('100%')
    .opacity(this.restoring ? 0.5 : 1)
  }

  @Builder
  travelLibraryOption() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.rectangle_stack'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.backup_item_travel_library') },
          secondaryText: {
            text: $r('app.string.backup_restore_travel_summary', this.travelPhotoCount)
          }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeTravelLibrary,
          onChange: (checked: boolean): void => {
            if (!this.restoring) {
              this.includeTravelLibrary = checked;
            }
          }
        }),
        cardHeight: 84,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0
      })
      .width('100%')
    }
    .width('100%')
    .opacity(this.restoring ? 0.5 : 1)
  }

  @Builder
  busyRow() {
    ListItem() {
      Row({ space: 10 }) {
        LoadingProgress()
          .width(22)
          .height(22)
          .color($r('sys.color.icon_emphasize'))
        Text(this.backupPhase)
          .fontSize(14)
          .fontColor($r('app.color.floating_card_text'))
          .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 14 })
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
    }
    .width('100%')
  }

  @Builder
  restoreAction() {
    ListItem() {
      Button($r('app.string.backup_restore_action'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.EMPHASIZED)
        .width('100%')
        .height(48)
        .fontSize(16)
        .enabled(!this.restoring && this.hasSelection())
        .onClick(() => {
          this.restoreSelected().catch((): void => {});
        })
    }
    .width('100%')
    .padding({ top: 4 })
  }

  @Builder
  contentList() {
    this.groupHeader($r('app.string.backup_restore_options_title'))
    this.introNote()
    if (this.availableSettings) {
      this.settingsOption()
    }
    if (this.availableLetters) {
      this.lettersOption()
    }
    if (this.availableTravelLibrary) {
      this.travelLibraryOption()
    }
    if (this.restoring) {
      this.busyRow()
    }
    this.restoreAction()
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.backup_restore_confirm_title'),
        listContent: (): void => this.contentList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
