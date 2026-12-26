import { common } from '@kit.AbilityKit';
import { uiMaterial } from '@kit.ArkUI';
import { HdsListItemCard, PrefixCustomBuilder, SuffixArrow, SuffixSwitch } from '@kit.UIDesignKit';
import {
  HDS_LEVEL_OPTIONS, IMMERSIVE_STYLE_OPTIONS, KEY_HDS_LEVEL, KEY_STYLE, MaterialLevelOption
} from '../common/BottomBarMaterial';
import { DEFAULT_TITLE_OPTIONS, DefaultTitleOption, KEY_DEFAULT_TITLE } from '../common/DefaultTitle';
import {
  getPreviewBackdropOptions, KEY_PREVIEW_BACKDROP, PreviewBackdropOption
} from '../common/PreviewBackdrop';
import {
  DEFAULT_SHOW_DISCOVER_TAB, KEY_SHOW_DISCOVER_TAB, saveShowDiscoverTabSetting
} from '../common/ShowDiscoverTab';
import {
  KEY_MAILBOX_NAME, MAILBOX_NAME_MAX_LENGTH, normalizeMailboxName, saveMailboxNameSetting
} from '../common/MailboxName';
import { formatDateTime } from '../common/TimeLetter';
import {
  BackupPhase, BackupRestoreSession, applyBackupRestore, backupPhaseLabel,
  chooseAndPrepareBackupRestore, describeBackupScope, discardBackupRestore, restartApplication
} from '../common/LocalBackup';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { immersiveCapsuleMaterial } from '../components/GlassCapsule';

export interface MaterialSettingsRouteParams {
  settingKey: string;
}

@Entry
@Component
struct SettingsPage {
  @StorageLink(KEY_HDS_LEVEL) hdsLevel: string = 'system';
  @StorageLink(KEY_STYLE) styleKey: string = 'ultra_thin';
  @StorageLink(KEY_DEFAULT_TITLE) defaultTitleKey: string = 'place';
  @StorageLink(KEY_PREVIEW_BACKDROP) previewBackdropKey: string = 'none';
  @StorageLink(KEY_SHOW_DISCOVER_TAB) showDiscoverTab: boolean = DEFAULT_SHOW_DISCOVER_TAB;
  @StorageLink(KEY_MAILBOX_NAME) mailboxName: string = '';
  @State private mailboxNameSheetVisible: boolean = false;
  @State private mailboxNameDraft: string = '';
  @State private backupRunning: boolean = false;
  @State private backupPhase: Resource = $r('app.string.backup_phase_preparing');

  private setShowDiscoverTab(isOn: boolean): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      saveShowDiscoverTabSetting(context, isOn);
    } else {
      AppStorage.setOrCreate(KEY_SHOW_DISCOVER_TAB, isOn);
    }
  }

  private labelText(value: ResourceStr): string {
    if (typeof value === 'string') {
      return value;
    }
    try {
      const context = this.getUIContext().getHostContext();
      return context ? context.resourceManager.getStringSync(value.id) : '';
    } catch (error) {
      return '';
    }
  }

  private hdsLabel(): string {
    const option: MaterialLevelOption | undefined = HDS_LEVEL_OPTIONS.find(
      (item: MaterialLevelOption): boolean => item.key === this.hdsLevel);
    return option ? this.labelText(option.label) : '';
  }

  private immersiveLabel(): string {
    const option: MaterialLevelOption | undefined = IMMERSIVE_STYLE_OPTIONS.find(
      (item: MaterialLevelOption): boolean => item.key === this.styleKey);
    return option ? this.labelText(option.label) : '';
  }

  private defaultTitleLabel(): string {
    const option: DefaultTitleOption | undefined = DEFAULT_TITLE_OPTIONS.find(
      (item: DefaultTitleOption): boolean => item.key === this.defaultTitleKey);
    return option ? option.label : '';
  }

  private previewBackdropLabel(): string {
    const option: PreviewBackdropOption | undefined = getPreviewBackdropOptions().find(
      (item: PreviewBackdropOption): boolean => item.key === this.previewBackdropKey);
    return option ? this.labelText(option.label) : '';
  }

  private currentValueSubtitle(value: string): ResourceStr {
    return $r('app.string.settings_current_value', value.length > 0 ? value : '-');
  }

  private mailboxDisplayName(): string {
    return this.mailboxName.length > 0 ? this.mailboxName : this.labelText($r('app.string.time_mailbox_title'));
  }

  // 半模态材质只建一次并复用：与写信页底部工具条弹窗同源（GlassCapsule 共享工厂 THICK 档），
  // 避免 bindSheet options 每次重算导致面板材质重绘抖动。
  private mailboxSheetMaterialCache: uiMaterial.Material | undefined = undefined;

  private mailboxSheetMaterial(): uiMaterial.Material {
    if (this.mailboxSheetMaterialCache === undefined) {
      this.mailboxSheetMaterialCache = immersiveCapsuleMaterial(undefined, uiMaterial.ImmersiveStyle.THICK, false);
    }
    return this.mailboxSheetMaterialCache;
  }

  private openMailboxNameEditor(): void {
    this.mailboxNameDraft = this.mailboxDisplayName();
    this.mailboxNameSheetVisible = true;
  }

  private saveMailboxName(): void {
    const context = this.hostContext();
    if (context) {
      saveMailboxNameSetting(context, this.mailboxNameDraft);
    } else {
      AppStorage.setOrCreate(KEY_MAILBOX_NAME, normalizeMailboxName(this.mailboxNameDraft));
    }
    this.mailboxNameSheetVisible = false;
    this.toast($r('app.string.settings_mailbox_name_saved'));
  }

  private toast(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      // Toast 不可用时忽略。
    }
  }

  private hostContext(): common.UIAbilityContext | undefined {
    return this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
  }

  private async startRestoreBackup(): Promise<void> {
    if (this.backupRunning) {
      return;
    }
    const context: common.UIAbilityContext | undefined = this.hostContext();
    if (!context) {
      this.toast($r('app.string.backup_restore_invalid'));
      return;
    }
    this.backupRunning = true;
    this.backupPhase = backupPhaseLabel('reading');
    let session: BackupRestoreSession | undefined = undefined;
    try {
      session = await chooseAndPrepareBackupRestore(context, (phase: BackupPhase): void => {
        this.backupPhase = backupPhaseLabel(phase);
      });
    } catch (error) {
      this.backupRunning = false;
      this.toast($r('app.string.backup_restore_invalid'));
      return;
    }
    this.backupRunning = false;
    if (session === undefined) {
      return;
    }
    this.showRestoreConfirm(context, session);
  }

  private showRestoreConfirm(context: common.UIAbilityContext, session: BackupRestoreSession): void {
    let message: string = '';
    try {
      message = context.resourceManager.getStringSync(
        $r('app.string.backup_restore_confirm_message').id,
        formatDateTime(session.manifest.exportedAt),
        session.manifest.appVersion,
        describeBackupScope(context, session.manifest));
    } catch (error) {
      message = '';
    }
    this.getUIContext().showAlertDialog({
      title: $r('app.string.backup_restore_confirm_title'),
      message: message,
      autoCancel: false,
      primaryButton: {
        value: $r('app.string.time_cancel'),
        action: (): void => {
          discardBackupRestore(session).catch((): void => {});
        }
      },
      secondaryButton: {
        value: $r('app.string.backup_restore_confirm_action'),
        action: (): void => {
          this.confirmRestore(session).catch((): void => {});
        }
      }
    });
  }

  private async confirmRestore(session: BackupRestoreSession): Promise<void> {
    const context: common.UIAbilityContext | undefined = this.hostContext();
    if (!context) {
      await discardBackupRestore(session);
      this.toast($r('app.string.backup_restore_failed'));
      return;
    }
    this.backupRunning = true;
    this.backupPhase = backupPhaseLabel('restoring');
    try {
      await applyBackupRestore(context, session, (phase: BackupPhase): void => {
        this.backupPhase = backupPhaseLabel(phase);
      });
      if (!restartApplication(context)) {
        this.backupRunning = false;
        this.toast($r('app.string.backup_restore_restart_failed'));
      }
    } catch (error) {
      this.backupRunning = false;
      this.toast($r('app.string.backup_restore_failed'));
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
  showDiscoverEntry() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.compass'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.settings_show_discover_tab') },
          secondaryText: { text: $r('app.string.settings_show_discover_tab_detail') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.showDiscoverTab,
          onChange: (isOn: boolean): void => {
            this.setShowDiscoverTab(isOn);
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
  }

  @Builder
  materialEntry(icon: Resource, title: Resource, subtitle: ResourceStr, settingKey: string) {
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
          const params: MaterialSettingsRouteParams = { settingKey: settingKey };
          this.getUIContext().getRouter().pushUrl({ url: 'pages/MaterialSettingsPage', params: params });
        }
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  mailboxNameEntry() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.envelope_fill'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.settings_mailbox_name') },
          secondaryText: { text: this.currentValueSubtitle(this.mailboxDisplayName()) }
        },
        suffixItem: new SuffixArrow({ color: $r('sys.color.icon_fourth') }),
        cardHeight: 68,
        cardBorderRadius: $r('sys.float.corner_radius_level8'),
        cardBackgroundColor: $r('app.color.floating_card_bg'),
        cardPrefixMargin: 0,
        cardSuffixMargin: 0,
        onClick: (): void => {
          this.openMailboxNameEditor();
        }
      })
      .width('100%')
    }
    .width('100%')
  }

  @Builder
  mailboxNameEditorSheet() {
    Column({ space: 14 }) {
      Column({ space: 6 }) {
        Text($r('app.string.settings_mailbox_name_edit_title'))
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor($r('app.color.floating_card_text'))
          .width('100%')
        Text($r('app.string.settings_mailbox_name_edit_detail'))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
      .width('100%')
      .alignItems(HorizontalAlign.Start)

      Column({ space: 6 }) {
        TextInput({ text: this.mailboxNameDraft, placeholder: $r('app.string.time_mailbox_title') })
          .maxLength(MAILBOX_NAME_MAX_LENGTH)
          .height(48)
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
          .placeholderColor($r('sys.color.font_secondary'))
          .backgroundColor(Color.Transparent)
          .borderRadius(0)
          .padding(0)
          .width('100%')
          .onChange((value: string): void => {
            this.mailboxNameDraft = value;
          })
        Text($r('app.string.settings_mailbox_name_hint', this.labelText($r('app.string.time_mailbox_title'))))
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
          .width('100%')
      }
      .width('100%')
      .padding(16)
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
      .alignItems(HorizontalAlign.Start)

      Row({ space: 10 }) {
        Button($r('app.string.time_cancel'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.TEXTUAL)
          .layoutWeight(1)
          .height(44)
          .onClick((): void => {
            this.mailboxNameSheetVisible = false;
          })
        Button($r('app.string.settings_mailbox_name_save'))
          .type(ButtonType.Capsule)
          .buttonStyle(ButtonStyleMode.EMPHASIZED)
          .layoutWeight(1)
          .height(44)
          .onClick((): void => {
            this.saveMailboxName();
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 8, bottom: 24 })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  backupEntry(icon: Resource, title: Resource, subtitle: Resource, action: () => void) {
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
          if (!this.backupRunning) {
            action();
          }
        }
      })
      .width('100%')
    }
    .width('100%')
    .opacity(this.backupRunning ? 0.5 : 1)
  }

  @Builder
  backupBusyRow() {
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
  backupNote() {
    ListItem() {
      Text($r('app.string.settings_backup_note'))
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
  materialEntries() {
    // 外观：底栏材质 / 沉浸样式（主题循环只在「我的」页右上角胶囊，不设列表入口）。
    this.groupHeader($r('app.string.settings_group_appearance'))
    this.materialEntry($r('sys.symbol.layer'), $r('app.string.settings_bottom_bar_material'),
      this.currentValueSubtitle(this.hdsLabel()), KEY_HDS_LEVEL)
    this.materialEntry($r('sys.symbol.rectangle_stack'), $r('app.string.settings_immersive_style'),
      this.currentValueSubtitle(this.immersiveLabel()), KEY_STYLE)
    // 首页：默认页签 / 图片预览背景。
    this.groupHeader($r('app.string.settings_group_home'))
    this.materialEntry($r('sys.symbol.rectangle_grid_1x2'), $r('app.string.settings_default_title'),
      this.currentValueSubtitle(this.defaultTitleLabel()), KEY_DEFAULT_TITLE)
    this.materialEntry($r('sys.symbol.picture_fill'), $r('app.string.settings_preview_backdrop'),
      this.currentValueSubtitle(this.previewBackdropLabel()), KEY_PREVIEW_BACKDROP)
    // 发现：底部导航栏显示发现页（首页预览/发现页图片切换动画已固定为方向滑入与上下浮动淡入）。
    this.groupHeader($r('app.string.settings_group_discover'))
    this.showDiscoverEntry()
    // 时光：信箱页邮箱名称。
    this.groupHeader($r('app.string.settings_group_time'))
    this.mailboxNameEntry()
    // 数据：本地备份导出/恢复（备份包经系统文件选择器保存与读取）。
    this.groupHeader($r('app.string.settings_group_data'))
    this.backupEntry($r('sys.symbol.arrow_up_to_line'), $r('app.string.settings_backup_export'),
      $r('app.string.settings_backup_export_detail'), (): void => {
        this.getUIContext().getRouter().pushUrl({ url: 'pages/BackupExportPage' }).catch((): void => {});
      })
    this.backupEntry($r('sys.symbol.arrow_down_to_line'), $r('app.string.settings_backup_restore'),
      $r('app.string.settings_backup_restore_detail'), (): void => {
        this.startRestoreBackup().catch((): void => {});
      })
    if (this.backupRunning) {
      this.backupBusyRow()
    }
    this.backupNote()
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_title'),
        listContent: (): void => this.materialEntries()
      })
    }
    .width('100%')
    .height('100%')
    .bindSheet($$this.mailboxNameSheetVisible, this.mailboxNameEditorSheet(), {
      height: SheetSize.FIT_CONTENT,
      dragBar: true,
      showClose: false,
      systemMaterial: this.mailboxSheetMaterial()
    })
  }
}
