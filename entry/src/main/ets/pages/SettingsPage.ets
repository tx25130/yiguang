import { common } from '@kit.AbilityKit';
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
import { SettingsPageLayout } from '../components/SettingsPageLayout';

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
  }
}
