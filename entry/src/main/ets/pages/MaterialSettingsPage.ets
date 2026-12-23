import { common } from '@kit.AbilityKit';
import {
  DEFAULT_HDS_LEVEL, DEFAULT_STYLE, HDS_LEVEL_OPTIONS, IMMERSIVE_STYLE_OPTIONS,
  KEY_HDS_LEVEL, KEY_STYLE, MaterialLevelOption, saveBottomBarSetting
} from '../common/BottomBarMaterial';
import {
  DEFAULT_PHOTO_LOADING_ANIMATION, PHOTO_LOADING_OPTIONS, KEY_PHOTO_LOADING_ANIMATION, savePhotoLoadingSetting, PhotoLoadingOption
} from '../common/PhotoLoadingAnimation';
import {
  KEY_DEFAULT_TITLE, DEFAULT_TITLE_OPTIONS, saveDefaultTitleSetting, DefaultTitleOption
} from '../common/DefaultTitle';
import {
  KEY_HERO_SWITCH_ANIMATION, DEFAULT_HERO_SWITCH_ANIMATION, HERO_SWITCH_OPTIONS,
  saveHeroSwitchSetting, HeroSwitchOption
} from '../common/HeroSwitchAnimation';
import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';
import type { MaterialSettingsRouteParams } from './SettingsPage';

@Entry
@Component
struct MaterialSettingsPage {
  @StorageLink(KEY_HDS_LEVEL) hdsLevel: string = DEFAULT_HDS_LEVEL;
  @StorageLink(KEY_STYLE) styleKey: string = DEFAULT_STYLE;
  @StorageLink(KEY_PHOTO_LOADING_ANIMATION) photoLoadingAnimation: string = DEFAULT_PHOTO_LOADING_ANIMATION;
  @StorageLink(KEY_DEFAULT_TITLE) defaultTitleKey: string = 'place';
  @StorageLink(KEY_HERO_SWITCH_ANIMATION) heroSwitchKey: string = DEFAULT_HERO_SWITCH_ANIMATION;
  @State private settingType: string = '';

  aboutToAppear(): void {
    const params = this.getUIContext().getRouter().getParams() as MaterialSettingsRouteParams | undefined;
    this.settingType = params?.settingKey ?? '';
  }

  private isImmersiveStyle(): boolean {
    return this.settingType === KEY_STYLE;
  }

  private isPhotoLoading(): boolean {
    return this.settingType === KEY_PHOTO_LOADING_ANIMATION;
  }

  private isDefaultTitle(): boolean {
    return this.settingType === KEY_DEFAULT_TITLE;
  }

  private isHeroSwitch(): boolean {
    return this.settingType === KEY_HERO_SWITCH_ANIMATION;
  }

  private setValue(value: string): void {
    const context = this.getUIContext().getHostContext() as common.UIAbilityContext | undefined;
    if (context) {
      if (this.isPhotoLoading()) {
        savePhotoLoadingSetting(context, value);
      } else if (this.isDefaultTitle()) {
        saveDefaultTitleSetting(context, value);
      } else if (this.isHeroSwitch()) {
        saveHeroSwitchSetting(context, value);
      } else {
        saveBottomBarSetting(context, this.isImmersiveStyle() ? KEY_STYLE : KEY_HDS_LEVEL, value);
      }
    } else {
      let targetKey: string = KEY_HDS_LEVEL;
      if (this.isPhotoLoading()) {
        targetKey = KEY_PHOTO_LOADING_ANIMATION;
      } else if (this.isDefaultTitle()) {
        targetKey = KEY_DEFAULT_TITLE;
      } else if (this.isHeroSwitch()) {
        targetKey = KEY_HERO_SWITCH_ANIMATION;
      } else if (this.isImmersiveStyle()) {
        targetKey = KEY_STYLE;
      }
      AppStorage.setOrCreate(targetKey, value);
    }
  }

  @Builder
  optionRow(option: MaterialLevelOption) {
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
    .constraintSize({ minHeight: 50 })
    .padding({ left: 16, right: 16 })
    .accessibilityGroup(true)
    .accessibilitySelected(option.key === this.getCurrentValue())
    .focusable(true)
    .onClick((): void => {
      this.setValue(option.key);
    })
  }

  private getCurrentValue(): string {
    if (this.isPhotoLoading()) {
      return this.photoLoadingAnimation;
    }
    if (this.isDefaultTitle()) {
      return this.defaultTitleKey;
    }
    if (this.isHeroSwitch()) {
      return this.heroSwitchKey;
    }
    return this.isImmersiveStyle() ? this.styleKey : this.hdsLevel;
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
        ForEach(this.getOptions(),
          (option: MaterialLevelOption): void => {
            this.optionRow(option)
          }, (option: MaterialLevelOption): string => option.key)
      }
      .width('100%')
      .borderRadius($r('sys.float.corner_radius_level8'))
      .backgroundColor($r('app.color.floating_card_bg'))
    }
  }

  private getTitleDetail(): Resource {
    if (this.isPhotoLoading()) {
      return $r('app.string.settings_photo_loading_animation_detail');
    }
    if (this.isDefaultTitle()) {
      return $r('app.string.settings_default_title_detail');
    }
    if (this.isHeroSwitch()) {
      return $r('app.string.settings_hero_switch_animation_detail');
    }
    return this.isImmersiveStyle() ? $r('app.string.settings_immersive_style_detail') :
      $r('app.string.settings_bottom_bar_material_detail');
  }

  private getOptions(): MaterialLevelOption[] {
    if (this.isPhotoLoading()) {
      return PHOTO_LOADING_OPTIONS.map((opt: PhotoLoadingOption): MaterialLevelOption => {
        return { key: opt.key, label: opt.label };
      });
    }
    if (this.isDefaultTitle()) {
      return DEFAULT_TITLE_OPTIONS.map((opt: DefaultTitleOption): MaterialLevelOption => {
        return { key: opt.key, label: opt.label };
      });
    }
    if (this.isHeroSwitch()) {
      return HERO_SWITCH_OPTIONS.map((opt: HeroSwitchOption): MaterialLevelOption => {
        return { key: opt.key, label: opt.label };
      });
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
    if (this.isPhotoLoading()) {
      return $r('app.string.settings_photo_loading_animation');
    }
    if (this.isDefaultTitle()) {
      return $r('app.string.settings_default_title');
    }
    if (this.isHeroSwitch()) {
      return $r('app.string.settings_hero_switch_animation');
    }
    return this.isImmersiveStyle() ? $r('app.string.settings_immersive_style') :
      $r('app.string.settings_bottom_bar_material');
  }

  pageTransition() {
    // 未指定路由类型（如 replaceUrl）时两端同时淡入淡出；Push/Pop 只让顶层页面做透明度，减少整页合成。
    PageTransitionEnter({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionEnter({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionEnter({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionExit({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
  }
}
