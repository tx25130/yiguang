import { common } from '@kit.AbilityKit';
import { HdsListItemCard, PrefixCustomBuilder, SuffixSwitch } from '@kit.UIDesignKit';
import {
  BackupExportSummary, BackupPhase, BackupScope, backupPhaseLabel, exportLocalBackup
} from '../common/LocalBackup';
import { SettingsPageLayout } from '../components/SettingsPageLayout';

/**
 * 「导出本地备份」二级页：勾选要写入 .yiguang 备份包的内容（设置 / 信件 / 信件附图 / 旅行影像库），
 * 再选择保存位置导出。信件附图依赖信件：关闭信件会同步关闭附图，打开附图会同步包含信件。
 */
@Entry
@Component
struct BackupExportPage {
  @State private includeSettings: boolean = true;
  @State private includeLetters: boolean = true;
  @State private includeLetterPhotos: boolean = true;
  @State private includeTravelLibrary: boolean = true;
  @State private exporting: boolean = false;
  @State private backupPhase: Resource = $r('app.string.backup_phase_preparing');

  private currentScope(): BackupScope {
    const letters: boolean = this.includeLetters;
    return {
      settings: this.includeSettings,
      letters: letters,
      letterPhotos: letters && this.includeLetterPhotos,
      travelLibrary: this.includeTravelLibrary
    };
  }

  private hasSelection(): boolean {
    return this.includeSettings || this.includeLetters || this.includeTravelLibrary;
  }

  private toast(message: Resource): void {
    try {
      this.getUIContext().getPromptAction().showToast({ message: message });
    } catch (error) {
      // Toast 不可用时忽略。
    }
  }

  private onLettersChange(isOn: boolean): void {
    this.includeLetters = isOn;
    if (!isOn) {
      this.includeLetterPhotos = false;
    }
  }

  private onLetterPhotosChange(isOn: boolean): void {
    this.includeLetterPhotos = isOn;
    if (isOn) {
      this.includeLetters = true;
    }
  }

  private async exportBackup(): Promise<void> {
    if (this.exporting) {
      return;
    }
    if (!this.hasSelection()) {
      this.toast($r('app.string.backup_export_none_selected'));
      return;
    }
    const context: common.UIAbilityContext | undefined =
      this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (!context) {
      this.toast($r('app.string.backup_export_failed'));
      return;
    }
    this.exporting = true;
    this.backupPhase = backupPhaseLabel('preparing');
    try {
      const result: BackupExportSummary =
        await exportLocalBackup(context, this.currentScope(), (phase: BackupPhase): void => {
          this.backupPhase = backupPhaseLabel(phase);
        });
      if (result.saved) {
        this.toast($r('app.string.backup_export_success', result.fileName));
      }
    } catch (error) {
      this.toast($r('app.string.backup_export_failed'));
    } finally {
      this.exporting = false;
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
      Text($r('app.string.backup_export_scope_intro'))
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
          secondaryText: { text: $r('app.string.backup_item_settings_desc') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeSettings,
          onChange: (checked: boolean): void => {
            if (!this.exporting) {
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
    .opacity(this.exporting ? 0.5 : 1)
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
          secondaryText: { text: $r('app.string.backup_item_letters_desc') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeLetters,
          onChange: (checked: boolean): void => {
            if (!this.exporting) {
              this.onLettersChange(checked);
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
    .opacity(this.exporting ? 0.5 : 1)
  }

  @Builder
  letterPhotosOption() {
    ListItem() {
      HdsListItemCard({
        prefixItem: new PrefixCustomBuilder(() => {
          this.entryIcon($r('sys.symbol.picture_fill'));
        }),
        textItem: {
          primaryText: { text: $r('app.string.backup_item_letter_photos') },
          secondaryText: { text: $r('app.string.backup_item_letter_photos_desc') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeLetterPhotos,
          onChange: (checked: boolean): void => {
            if (!this.exporting) {
              this.onLetterPhotosChange(checked);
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
    .opacity(this.exporting ? 0.5 : 1)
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
          secondaryText: { text: $r('app.string.backup_item_travel_library_desc') }
        },
        suffixItem: new SuffixSwitch({
          isCheck: this.includeTravelLibrary,
          onChange: (checked: boolean): void => {
            if (!this.exporting) {
              this.includeTravelLibrary = checked;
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
    .opacity(this.exporting ? 0.5 : 1)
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
  exportAction() {
    ListItem() {
      Button($r('app.string.backup_export_action'))
        .type(ButtonType.Capsule)
        .buttonStyle(ButtonStyleMode.EMPHASIZED)
        .width('100%')
        .height(48)
        .fontSize(16)
        .enabled(!this.exporting && this.hasSelection())
        .onClick(() => {
          this.exportBackup().catch((): void => {});
        })
    }
    .width('100%')
    .padding({ top: 4 })
  }

  @Builder
  contentList() {
    this.groupHeader($r('app.string.backup_export_scope_title'))
    this.introNote()
    this.settingsOption()
    this.lettersOption()
    this.letterPhotosOption()
    this.travelLibraryOption()
    if (this.exporting) {
      this.busyRow()
    }
    this.exportAction()
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_backup_export'),
        listContent: (): void => this.contentList()
      })
    }
    .width('100%')
    .height('100%')
  }
}
