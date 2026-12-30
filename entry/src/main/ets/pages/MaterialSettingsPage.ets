import { common } from '@kit.AbilityKit';
import { HdsListItemCard, SuffixSwitch } from '@kit.UIDesignKit';
import {
  DEFAULT_HDS_LEVEL, DEFAULT_STYLE, HDS_LEVEL_OPTIONS, IMMERSIVE_STYLE_OPTIONS,
  KEY_HDS_LEVEL, KEY_STYLE, MaterialLevelOption, saveBottomBarSetting
} from '../common/BottomBarMaterial';
import {
  KEY_DEFAULT_TITLE, DEFAULT_TITLE_OPTIONS, saveDefaultTitleSetting, DefaultTitleOption
} from '../common/DefaultTitle';
import {
  DEFAULT_PREVIEW_BACKDROP, KEY_PREVIEW_BACKDROP, getPreviewBackdropOptions,
  savePreviewBackdropSetting, PreviewBackdropOption,
  DEFAULT_PREVIEW_LONG_TAKE, KEY_PREVIEW_LONG_TAKE, savePreviewLongTakeSetting
} from '../common/PreviewBackdrop';
import {
  CONFIRM_DIALOG_STYLE_OPTIONS, DEFAULT_CONFIRM_DIALOG_STYLE, DEFAULT_SHEET_STYLE,
  KEY_CONFIRM_DIALOG_STYLE, KEY_SHEET_STYLE, SHEET_STYLE_OPTIONS,
  saveConfirmDialogMaterialSetting, saveSheetMaterialSetting
} from '../common/SheetMaterial';
import {
  COLLECTION_TAB_FOOTPRINTS, COLLECTION_TAB_LETTERS, DEFAULT_COLLECTION_TAB,
  KEY_COLLECTION_DEFAULT_TAB, saveCollectionDefaultTab
} from '../common/CollectionDefault';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import type { MaterialSettingsRouteParams } from './SettingsPage';

@Entry
@Component
struct MaterialSettingsPage {
  @StorageLink(KEY_HDS_LEVEL) hdsLevel: string = DEFAULT_HDS_LEVEL;
  @StorageLink(KEY_STYLE) styleKey: string = DEFAULT_STYLE;
  @StorageLink(KEY_DEFAULT_TITLE) defaultTitleKey: string = 'place';
  @StorageLink(KEY_PREVIEW_BACKDROP) previewBackdropKey: string = DEFAULT_PREVIEW_BACKDROP;
  @StorageLink(KEY_PREVIEW_LONG_TAKE) previewLongTake: boolean = DEFAULT_PREVIEW_LONG_TAKE;
  @StorageLink(KEY_SHEET_STYLE) sheetStyleKey: string = DEFAULT_SHEET_STYLE;
  @StorageLink(KEY_CONFIRM_DIALOG_STYLE) confirmDialogStyleKey: string = DEFAULT_CONFIRM_DIALOG_STYLE;
  @StorageLink(KEY_COLLECTION_DEFAULT_TAB) collectionDefaultTab: string = DEFAULT_COLLECTION_TAB;
  @State private settingType: string = '';

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as MaterialSettingsRouteParams | undefined;
    this.settingType = params?.settingKey ?? '';
  }

  private isImmersiveStyle(): boolean {
    return this.settingType === KEY_STYLE;
  }

  private isDefaultTitle(): boolean {
    return this.settingType === KEY_DEFAULT_TITLE;
  }

  private isPreviewBackdrop(): boolean {
    return this.settingType === KEY_PREVIEW_BACKDROP;
  }

  private isPreviewLongTake(): boolean {
    return this.settingType === KEY_PREVIEW_LONG_TAKE;
  }

  private isSheetMaterial(): boolean {
    return this.settingType === KEY_SHEET_STYLE;
  }

  private isConfirmDialogMaterial(): boolean {
    return this.settingType === KEY_CONFIRM_DIALOG_STYLE;
  }

  private isCollectionDefaultTab(): boolean {
    return this.settingType === KEY_COLLECTION_DEFAULT_TAB;
  }

  private setValue(value: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      if (this.isDefaultTitle()) {
        saveDefaultTitleSetting(context, value);
      } else if (this.isPreviewBackdrop()) {
        savePreviewBackdropSetting(context, value);
      } else if (this.isSheetMaterial()) {
        saveSheetMaterialSetting(context, value);
      } else if (this.isConfirmDialogMaterial()) {
        saveConfirmDialogMaterialSetting(context, value);
      } else if (this.isCollectionDefaultTab()) {
        saveCollectionDefaultTab(context, value);
      } else {
        saveBottomBarSetting(context, this.isImmersiveStyle() ? KEY_STYLE : KEY_HDS_LEVEL, value);
      }
    } else {
      let targetKey: string = KEY_HDS_LEVEL;
      if (this.isDefaultTitle()) {
        targetKey = KEY_DEFAULT_TITLE;
      } else if (this.isPreviewBackdrop()) {
        targetKey = KEY_PREVIEW_BACKDROP;
      } else if (this.isSheetMaterial()) {
        targetKey = KEY_SHEET_STYLE;
      } else if (this.isConfirmDialogMaterial()) {
        targetKey = KEY_CONFIRM_DIALOG_STYLE;
      } else if (this.isCollectionDefaultTab()) {
        targetKey = KEY_COLLECTION_DEFAULT_TAB;
      } else if (this.isImmersiveStyle()) {
        targetKey = KEY_STYLE;
      }
      AppStorage.setOrCreate(targetKey, value);
    }
  }

  private getOptionDescription(key: string): ResourceStr {
    if (this.isCollectionDefaultTab()) {
      return key === COLLECTION_TAB_FOOTPRINTS ?
        $r('app.string.time_collection_default_footprints_desc') :
        $r('app.string.time_collection_default_letters_desc');
    }
    if (this.isPreviewBackdrop()) {
      const option: PreviewBackdropOption | undefined = getPreviewBackdropOptions().find(
        (item: PreviewBackdropOption): boolean => item.key === key);
      return option ? option.description : '';
    }
    if (this.isDefaultTitle()) {
      if (key === 'time') {
        return $r('app.string.settings_default_title_time_desc');
      }
      if (key === 'theme') {
        return $r('app.string.settings_default_title_theme_desc');
      }
      return $r('app.string.settings_default_title_place_desc');
    }
    if (this.isImmersiveStyle() || this.isSheetMaterial() || this.isConfirmDialogMaterial()) {
      if (key === 'ultra_thin') {
        return $r('app.string.settings_immersive_style_ultra_thin_desc');
      }
      if (key === 'thin') {
        return $r('app.string.settings_immersive_style_thin_desc');
      }
      if (key === 'thick') {
        return $r('app.string.settings_immersive_style_thick_desc');
      }
      if (key === 'ultra_thick') {
        return $r('app.string.settings_immersive_style_ultra_thick_desc');
      }
      return $r('app.string.settings_immersive_style_regular_desc');
    }
    if (key === 'exquisite') {
      return $r('app.string.settings_bottom_bar_material_exquisite_desc');
    }
    if (key === 'gentle') {
      return $r('app.string.settings_bottom_bar_material_gentle_desc');
    }
    if (key === 'smooth') {
      return $r('app.string.settings_bottom_bar_material_smooth_desc');
    }
    return $r('app.string.settings_bottom_bar_material_system_desc');
  }

  @Builder
  optionRow(option: MaterialLevelOption) {
    Column({ space: 4 }) {
      Row() {
        Text(option.label)
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Blank()
        if (option.key === this.getCurrentValue()) {
          SymbolGlyph($r('sys.symbol.checkmark'))
            .fontSize(18)
            .fontColor([$r('sys.color.icon_emphasize')])
        }
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Text(this.getOptionDescription(option.key))
        .width('100%')
        .fontSize(12)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .constraintSize({ minHeight: 56 })
    .padding({ left: 16, right: 16, top: 10, bottom: 10 })
    .alignItems(HorizontalAlign.Start)
    .accessibilityGroup(true)
    .accessibilitySelected(option.key === this.getCurrentValue())
    .focusable(true)
    .onClick((): void => {
      this.setValue(option.key);
    })
  }

  private getCurrentValue(): string {
    if (this.isDefaultTitle()) {
      return this.defaultTitleKey;
    }
    if (this.isPreviewBackdrop()) {
      return this.previewBackdropKey;
    }
    if (this.isSheetMaterial()) {
      return this.sheetStyleKey;
    }
    if (this.isConfirmDialogMaterial()) {
      return this.confirmDialogStyleKey;
    }
    if (this.isCollectionDefaultTab()) {
      return this.collectionDefaultTab;
    }
    return this.isImmersiveStyle() ? this.styleKey : this.hdsLevel;
  }

  private setPreviewLongTake(enabled: boolean): void {
    if (enabled === this.previewLongTake) return;
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      savePreviewLongTakeSetting(context, enabled);
    } else {
      this.previewLongTake = enabled;
    }
  }

  @Builder
  materialOptions() {
    ListItem() {
      Text(this.getTitleDetail())
        .width('100%')
        .padding({ left: 0, right: 0 })
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
    }
    ListItem() {
      Column() {
        if (this.isPreviewLongTake()) {
          HdsListItemCard({
            textItem: { primaryText: { text: $r('app.string.home_preview_long_take') } },
            suffixItem: new SuffixSwitch({
              isCheck: this.previewLongTake,
              onChange: (enabled: boolean): void => this.setPreviewLongTake(enabled)
            }),
            cardHeight: 56,
            cardBackgroundColor: Color.Transparent,
            cardPrefixMargin: 0,
            cardSuffixMargin: 0
          })
          .width('100%')
        } else {
          ForEach(this.getOptions(),
            (option: MaterialLevelOption): void => {
              this.optionRow(option)
            }, (option: MaterialLevelOption): string => option.key)
        }
      }
      .width('100%')
      // 系统开关卡片自带 8vp 留白，补齐到普通选项行的 16vp。
      .padding(this.isPreviewLongTake() ? { left: 8, right: 8 } : 0)
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
    }
  }

  private getTitleDetail(): Resource {
    if (this.isPreviewLongTake()) {
      return $r('app.string.home_preview_long_take_detail');
    }
    if (this.isDefaultTitle()) {
      return $r('app.string.settings_default_title_detail');
    }
    if (this.isPreviewBackdrop()) {
      return $r('app.string.settings_preview_backdrop_detail');
    }
    if (this.isSheetMaterial()) {
      return $r('app.string.settings_sheet_material_detail');
    }
    if (this.isConfirmDialogMaterial()) {
      return $r('app.string.settings_confirm_dialog_detail');
    }
    if (this.isCollectionDefaultTab()) {
      return $r('app.string.time_collection_default_view_detail');
    }
    return this.isImmersiveStyle() ? $r('app.string.settings_immersive_style_detail') :
      $r('app.string.settings_bottom_bar_material_detail');
  }

  private getOptions(): MaterialLevelOption[] {
    if (this.isCollectionDefaultTab()) {
      return [
        { key: COLLECTION_TAB_FOOTPRINTS, label: $r('app.string.time_collection_footprints') },
        { key: COLLECTION_TAB_LETTERS, label: $r('app.string.time_album') }
      ];
    }
    if (this.isDefaultTitle()) {
      return DEFAULT_TITLE_OPTIONS.map((opt: DefaultTitleOption): MaterialLevelOption => {
        return { key: opt.key, label: opt.label };
      });
    }
    if (this.isPreviewBackdrop()) {
      return getPreviewBackdropOptions().map((opt: PreviewBackdropOption): MaterialLevelOption => {
        return { key: opt.key, label: opt.label };
      });
    }
    if (this.isSheetMaterial()) {
      return SHEET_STYLE_OPTIONS;
    }
    if (this.isConfirmDialogMaterial()) {
      return CONFIRM_DIALOG_STYLE_OPTIONS;
    }
    return this.isImmersiveStyle() ? IMMERSIVE_STYLE_OPTIONS : HDS_LEVEL_OPTIONS;
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: this.getTitle(),
        listContent: (): void => this.materialOptions()
      })
    }
    .width('100%')
    .height('100%')
  }

  private getTitle(): Resource {
    if (this.isCollectionDefaultTab()) {
      return $r('app.string.time_collection_default_view');
    }
    if (this.isPreviewLongTake()) {
      return $r('app.string.home_preview_long_take');
    }
    if (this.isDefaultTitle()) {
      return $r('app.string.settings_default_title');
    }
    if (this.isPreviewBackdrop()) {
      return $r('app.string.settings_preview_backdrop');
    }
    if (this.isSheetMaterial()) {
      return $r('app.string.settings_sheet_material');
    }
    if (this.isConfirmDialogMaterial()) {
      return $r('app.string.settings_confirm_dialog');
    }
    return this.isImmersiveStyle() ? $r('app.string.settings_immersive_style') :
      $r('app.string.settings_bottom_bar_material');
  }
}
