import { AbilityConstant, Configuration, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { window } from '@kit.ArkUI';
import { loadBottomBarSettings } from '../common/BottomBarMaterial';
import { initTheme, isDarkModeActive, syncThemeConfiguration, updateStatusBarColor } from '../common/ThemeMode';
import { loadPhotos } from '../common/TravelLibrary';
import { PhotoPreloader } from '../common/PhotoPreloader';
import { loadDefaultTitleSetting } from '../common/DefaultTitle';
import { loadHeroSwitchSetting } from '../common/HeroSwitchAnimation';
import { loadPreviewBackdropSetting } from '../common/PreviewBackdrop';
import { loadShowDiscoverTabSetting } from '../common/ShowDiscoverTab';
import { loadUserAccount, verifyHuaweiIdState } from '../common/UserAccount';
import { isFirstLaunchGuideShown } from '../common/FirstLaunchGuide';
import { enqueueSharedImportUris } from '../common/ShareImport';
import { loadLettersWithPhotoMigration } from '../common/LetterPhotoStore';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainContentLoaded: boolean = false;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      initTheme(this.context);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    this.captureSharedImages(want);
  }

  /** 已运行时再次从图库/其他应用分享图片到驿光：解析 URI 入队，交给首页导入。 */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.captureSharedImages(want);
  }

  /** 从系统分享 Want 解析图片记录 URI；普通启动/非分享 Want 解析失败时静默忽略。 */
  private captureSharedImages(want: Want): void {
    systemShare.getSharedData(want).then((data: systemShare.SharedData): void => {
      const uris: string[] = [];
      for (const record of data.getRecords()) {
        if (record.uri !== undefined && record.uri !== '') {
          uris.push(record.uri);
        }
      }
      if (uris.length > 0) {
        hilog.info(DOMAIN, 'testTag', 'Shared images received: %{public}d', uris.length);
        enqueueSharedImportUris(uris);
      }
    }).catch(() => {
      // 非系统分享启动时没有可解析分享数据，属正常路径。
    });
  }

  onDestroy(): void {
    // 释放预解码缓存
    PhotoPreloader.getInstance().clear();
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onDestroy');
  }

  async onWindowStageCreate(windowStage: window.WindowStage): Promise<void> {
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageCreate');
    await loadBottomBarSettings(this.context);
    // 同步「默认打开标题栏」设置到 AppStorage，供首页初始维度读取
    loadDefaultTitleSetting(this.context);
    // 同步「图片切换动画」设置到 AppStorage，供发现页顶部图片使用
    loadHeroSwitchSetting(this.context);
    // 同步「图片预览背景」设置到 AppStorage，供首页与信件预览背景层读取
    loadPreviewBackdropSetting(this.context);
    // 同步「底部导航栏显示发现页」设置到 AppStorage，供 Index 决定是否渲染发现页签
    loadShowDiscoverTabSetting(this.context);
    // 加载华为账号登录态并静默校验，供「我的」页与用户页显示
    loadUserAccount(this.context);
    verifyHuaweiIdState(this.context).catch(() => {
      // 校验异常不影响启动
    });

    // 启动时预解码照片（并行，不阻塞 loadContent）
    loadPhotos(this.context).then((photos) => {
      PhotoPreloader.getInstance().preload(photos, 50);
    }).catch(() => {
      // 预解码失败不影响启动
    });

    // 旧版信件附图仍指向首页旅行影像库：应用首屏前先复制到各信件独立目录，避免首页删图波及旧信。
    try {
      await loadLettersWithPhotoMigration(this.context);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to migrate letter photos. Cause: %{public}s', JSON.stringify(err));
    }

    // 首次启动先进入引导页，点击「开始使用」写入标记后再进入主页。
    const startPage: string = isFirstLaunchGuideShown(this.context) ? 'pages/Index' : 'pages/GuidePage';
    windowStage.loadContent(startPage, (err) => {
      if (err.code) {
        hilog.error(DOMAIN, 'testTag', 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, 'testTag', 'Succeeded in loading the content.');
      this.mainContentLoaded = true;
      updateStatusBarColor(this.context, isDarkModeActive());
      try {
        windowStage.getMainWindowSync().setWindowDecorVisible(false);
      } catch (err) {
        hilog.error(DOMAIN, 'testTag', 'Failed to hide window decor. Cause: %{public}s', JSON.stringify(err));
      }
    });
  }

  onWindowStageDestroy(): void {
    this.mainContentLoaded = false;
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }

  onConfigurationUpdate(newConfig: Configuration): void {
    // 跟随系统：仅 themeMode==='system' 时更新实际深浅，并刷新状态栏字色
    syncThemeConfiguration(this.context, newConfig.colorMode);
    if (this.mainContentLoaded) {
      updateStatusBarColor(this.context, isDarkModeActive());
    }
  }
}
