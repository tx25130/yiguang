import { common } from '@kit.AbilityKit';
import { HdsListItemCard, PrefixCustomBuilder, SuffixArrow, SuffixSwitch } from '@kit.UIDesignKit';
import {
  DEFAULT_HDS_LEVEL, DEFAULT_STYLE, HDS_LEVEL_OPTIONS, IMMERSIVE_STYLE_OPTIONS, KEY_HDS_LEVEL, KEY_STYLE,
  MaterialLevelOption, saveBottomBarSetting
} from '../common/BottomBarMaterial';
import {
  DEFAULT_SHOW_DISCOVER_TAB, KEY_SHOW_DISCOVER_TAB, saveShowDiscoverTabSetting
} from '../common/ShowDiscoverTab';
import {
  CONFIRM_DIALOG_STYLE_OPTIONS, DEFAULT_CONFIRM_DIALOG_STYLE,
  DEFAULT_SHEET_STYLE, KEY_CONFIRM_DIALOG_STYLE, KEY_SHEET_STYLE, saveConfirmDialogMaterialSetting,
  saveSheetMaterialSetting, SHEET_STYLE_OPTIONS
} from '../common/SheetMaterial';
import {
  DEFAULT_AGENT_REMINDER_ENABLED, KEY_AGENT_REMINDER_ENABLED, saveAgentReminderSetting, syncAgentReminders
} from '../common/AgentReminder';
import {
  BackupPhase, BackupRestoreSession, backupPhaseLabel,
  chooseAndPrepareBackupRestore, clearPendingBackupRestoreSession,
  discardBackupRestore, setPendingBackupRestoreSession
} from '../common/LocalBackup';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { GlassCapsule } from '../components/GlassCapsule';

export interface MaterialSettingsRouteParams {
  settingKey: string;
}

@Entry
@Component
struct SettingsPage {
  @StorageLink(KEY_HDS_LEVEL) hdsLevel: string = 'system';
  @StorageLink(KEY_STYLE) styleKey: string = DEFAULT_STYLE;
  @StorageLink(KEY_SHEET_STYLE) sheetStyleKey: string = DEFAULT_SHEET_STYLE;
  @StorageLink(KEY_CONFIRM_DIALOG_STYLE) confirmDialogStyleKey: string = DEFAULT_CONFIRM_DIALOG_STYLE;
  @StorageLink(KEY_SHOW_DISCOVER_TAB) showDiscoverTab: boolean = DEFAULT_SHOW_DISCOVER_TAB;
  @StorageLink(KEY_AGENT_REMINDER_ENABLED) agentReminderEnabled: boolean = DEFAULT_AGENT_REMINDER_ENABLED;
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

  private setAgentReminderEnabled(isOn: boolean): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    this.agentReminderEnabled = isOn;
    if (context) {
      saveAgentReminderSetting(context, isOn);
      syncAgentReminders(context, isOn).catch((err: Error): void => {
        console.error('[SettingsPage] syncAgentReminders failed: ' + JSON.stringify(err));
      });
    } else {
      AppStorage.setOrCreate(KEY_AGENT_REMINDER_ENABLED, isOn);
    }
  }

  /** 一键恢复设置页内选项的默认值（不影响主题、首页/时光设置、信件、照片与账号）。 */
  private resetSettingsDefaults(): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      saveBottomBarSetting(context, KEY_HDS_LEVEL, DEFAULT_HDS_LEVEL);
      saveBottomBarSetting(context, KEY_STYLE, DEFAULT_STYLE);
      saveSheetMaterialSetting(context, DEFAULT_SHEET_STYLE);
      saveConfirmDialogMaterialSetting(context, DEFAULT_CONFIRM_DIALOG_STYLE);
      saveShowDiscoverTabSetting(context, DEFAULT_SHOW_DISCOVER_TAB);
      saveAgentReminderSetting(context, DEFAULT_AGENT_REMINDER_ENABLED);
      syncAgentReminders(context, false).catch((err: Error): void => {
        console.error('[SettingsPage] reset syncAgentReminders failed: ' + JSON.stringify(err));
      });
    } else {
      AppStorage.setOrCreate(KEY_HDS_LEVEL, DEFAULT_HDS_LEVEL);
      AppStorage.setOrCreate(KEY_STYLE, DEFAULT_STYLE);
      AppStorage.setOrCreate(KEY_SHEET_STYLE, DEFAULT_SHEET_STYLE);
      AppStorage.setOrCreate(KEY_CONFIRM_DIALOG_STYLE, DEFAULT_CONFIRM_DIALOG_STYLE);
      AppStorage.setOrCreate(KEY_SHOW_DISCOVER_TAB, DEFAULT_SHOW_DISCOVER_TAB);
      AppStorage.setOrCreate(KEY_AGENT_REMINDER_ENABLED, DEFAULT_AGENT_REMINDER_ENABLED);
    }
    this.toast($r('app.string.settings_reset_defaults_done'));
  }

  @Builder
  resetDefaultsAction() {
    Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
      SymbolGlyph($r('sys.symbol.arrow_counterclockwise'))
        .fontSize(20)
        .fontColor([$r('sys.color.icon_emphasize')])
    }
    .width(40)
    .height(40)
    .padding(0)
    .accessibilityText($r('app.string.settings_reset_defaults'))
    .onClick((): void => {
      this.resetSettingsDefaults();
    })
  }

  @Builder
  resetDefaultsButton() {
    GlassCapsule({
      capsuleWidth: 40,
      capsuleHeight: 40,
      content: (): void => { this.resetDefaultsAction(); }
    })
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

  private sheetStyleLabel(): string {
    const option: MaterialLevelOption | undefined = SHEET_STYLE_OPTIONS.find(
      (item: MaterialLevelOption): boolean => item.key === this.sheetStyleKey);
    return option ? this.labelText(option.label) : '';
  }

  private confirmDialogStyleLabel(): string {
    const option: MaterialLevelOption | undefined = CONFIRM_DIALOG_STYLE_OPTIONS.find(
      (item: MaterialLevelOption): boolean => item.key === this.confirmDialogStyleKey);
    return option ? this.labelText(option.label) : '';
  }

  private currentValueSubtitle(value: string): ResourceStr {
    return $r('app.string.settings_current_value', value.length > 0 ? value : '-');
  }

  /** 外观入口副标题：在构建时直接读取状态，避免 @Builder 传值不随设置变更刷新。 */
  private materialSubtitle(settingKey: string): ResourceStr {
    if (settingKey === KEY_HDS_LEVEL) {
      return this.currentValueSubtitle(this.hdsLabel());
    }
    if (settingKey === KEY_STYLE) {
      return this.currentValueSubtitle(this.immersiveLabel());
    }
    if (settingKey === KEY_SHEET_STYLE) {
      return this.currentValueSubtitle(this.sheetStyleLabel());
    }
    if (settingKey === KEY_CONFIRM_DIALOG_STYLE) {
      return this.currentValueSubtitle(this.confirmDialogStyleLabel());
    }
    return '';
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
    setPendingBackupRestoreSession(session);
    try {
      await this.getUIContext().getRouter().pushUrl({ url: 'pages/BackupRestorePage' });
    } catch (error) {
      clearPendingBackupRestoreSession();
      await discardBackupRestore(session);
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
  agentReminderEntry() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.clock'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.settings_agent_reminder') },
          secondaryText: { text: $r('app.string.settings_agent_reminder_detail') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.agentReminderEnabled,
          onChange: (isOn: boolean): void => {
            this.setAgentReminderEnabled(isOn);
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
  materialEntry(icon: Resource, title: Resource, settingKey: string) {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon(icon);
        }),
        textItem: {
          primaryText: { text: title },
          secondaryText: { text: this.materialSubtitle(settingKey) }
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
    this.materialEntry($r('sys.symbol.layer'), $r('app.string.settings_bottom_bar_material'), KEY_HDS_LEVEL)
    this.materialEntry($r('sys.symbol.rectangle_stack'), $r('app.string.settings_immersive_style'), KEY_STYLE)
    this.materialEntry($r('sys.symbol.doc_text'), $r('app.string.settings_sheet_material'), KEY_SHEET_STYLE)
    this.materialEntry($r('sys.symbol.checkmark_circle_fill'), $r('app.string.settings_confirm_dialog'),
      KEY_CONFIRM_DIALOG_STYLE)
    // 首页设置（默认页签 / 图片预览背景）已移至首页右上角更多菜单，设置页不再重复提供。
    // 发现：底部导航栏显示发现页（首页预览/发现页图片切换动画已固定为方向滑入与上下浮动淡入）。
    this.groupHeader($r('app.string.settings_group_discover'))
    this.showDiscoverEntry()
    // 提醒：代理提醒总开关（当前用于待开启信件抵达提醒，后续功能统一接入 AgentReminderTask）。
    this.groupHeader($r('app.string.settings_group_reminders'))
    this.agentReminderEntry()
    // 时光设置（邮箱名称）已移至时光页右上角更多菜单，设置页不再重复提供。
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
        titleAction: (): void => this.resetDefaultsButton(),
        listContent: (): void => this.materialEntries()
      })
    }
    .width('100%')
    .height('100%')
  }
}
