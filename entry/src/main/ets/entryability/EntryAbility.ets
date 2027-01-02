import { AbilityConstant, Configuration, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { systemShare } from '@kit.ShareKit';
import { window } from '@kit.ArkUI';
import { loadBottomBarSettings } from '../common/BottomBarMaterial';
import { loadConfirmDialogMaterialSetting, loadSheetMaterialSetting } from '../common/SheetMaterial';
import { initTheme, isDarkModeActive, syncThemeConfiguration, updateStatusBarColor } from '../common/ThemeMode';
import { PhotoPreloader } from '../common/PhotoPreloader';
import { loadDefaultTitleSetting } from '../common/DefaultTitle';
import { loadHeroSwitchSetting } from '../common/HeroSwitchAnimation';
import { loadPreviewBackdropSetting, loadPreviewLongTakeSetting } from '../common/PreviewBackdrop';
import { loadShowDiscoverTabSetting } from '../common/ShowDiscoverTab';
import { loadMailboxNameSetting } from '../common/MailboxName';
import { loadUserAccount, verifyHuaweiIdState } from '../common/UserAccount';
import { isFirstLaunchGuideShown } from '../common/FirstLaunchGuide';
import { enqueueSharedImportUris } from '../common/ShareImport';
import { loadLettersWithPhotoMigration } from '../common/LetterPhotoStore';
import { refreshHomeCardForms } from '../common/HomeCard';
import { syncSchedulesFromCalendar } from '../common/ScheduleStore';
import { isTimeCalendarWidgetWant, notifyOpenTimeCalendar } from '../common/WidgetRoute';
import {
  isTimeMailboxReminderWant, notifyOpenTimeMailbox, notifyOpenWritingReminder,
  writingReminderDate, writingReminderRecommendationId
} from '../common/ReminderRoute';
import { loadAgentReminderSetting, registerAgentReminderTask } from '../common/AgentReminder';
import { letterAgentReminderTask } from '../common/LetterReminder';
import {
  syncWritingRecommendationReminders, writingRecommendationReminderTask
} from '../common/WritingRecommendationReminder';
import { loadCollectionDefaultTab } from '../common/CollectionDefault';
import {
  enqueueOpenFileImport, OPEN_FILE_ACTION_VIEW_DATA, OPEN_FILE_CUSTOM_TYPE
} from '../common/OpenFileImport';

const DOMAIN = 0x0000;

export default class EntryAbility extends UIAbility {
  private mainContentLoaded: boolean = false;
  private mainWindowStage?: window.WindowStage;

  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      initTheme(this.context);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }
    loadAgentReminderSetting(this.context);
    registerAgentReminderTask(letterAgentReminderTask);
    registerAgentReminderTask(writingRecommendationReminderTask);
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onCreate');
    this.captureSharedImages(want);
    this.handleOpenFileWant(want);
    this.handleWidgetWant(want);
    this.handleReminderWant(want);
  }

  /** 已运行时再次从图库/其他应用分享图片到驿光：解析 URI 入队，交给首页导入；同时处理卡片点击跳转。 */
  onNewWant(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    this.captureSharedImages(want);
    this.handleOpenFileWant(want);
    this.handleWidgetWant(want);
    this.handleReminderWant(want);
  }

  /** 文件管理器「打开方式」传入 .yiguangbackup / .yiguang / .yiguangletter：入队交给时光页导入或备份恢复。 */
  private handleOpenFileWant(want: Want): void {
    const uri: string = typeof want.uri === 'string' ? want.uri : '';
    if (uri.length === 0) {
      return;
    }
    const type: string = typeof want.type === 'string' ? want.type : '';
    if (want.action !== OPEN_FILE_ACTION_VIEW_DATA && type !== OPEN_FILE_CUSTOM_TYPE) {
      return;
    }
    hilog.info(DOMAIN, 'testTag', 'Open file request received: %{public}s', type);
    enqueueOpenFileImport(uri, type);
  }

  /** 点击桌面卡片：通知 UI 切到时光页日历栏；若当前覆盖着二级页则返回首页根页面。 */
  private handleWidgetWant(want: Want): void {
    if (!isTimeCalendarWidgetWant(want)) {
      return;
    }
    notifyOpenTimeCalendar();
    this.returnToIndexRoot();
  }

  /** 点击信件到达代理通知：切到「时光 → 信箱」；若当前覆盖着二级页则返回首页根页面。 */
  private handleReminderWant(want: Want): void {
    const date: string = writingReminderDate(want.parameters);
    if (date.length > 0) {
      hilog.info(DOMAIN, 'testTag', 'Writing reminder clicked, open composer');
      notifyOpenWritingReminder(date, writingReminderRecommendationId(want.parameters));
      this.returnToIndexRoot();
      return;
    }
    if (!isTimeMailboxReminderWant(want)) {
      return;
    }
    hilog.info(DOMAIN, 'testTag', 'Reminder notification clicked, open mailbox');
    notifyOpenTimeMailbox();
    this.returnToIndexRoot();
  }

  /** 从设置/日程编辑等二级页返回 pages/Index（根页面时不做任何事）。 */
  private returnToIndexRoot(): void {
    if (!this.mainContentLoaded || this.mainWindowStage === undefined) {
      return;
    }
    try {
      const router = this.mainWindowStage.getMainWindowSync().getUIContext().getRouter();
      if (router.getState().index > 1) {
        router.back({ url: 'pages/Index' });
      }
    } catch (err) {
      hilog.warn(DOMAIN, 'testTag', 'Failed to return to Index from widget. Cause: %{public}s', JSON.stringify(err));
    }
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
    this.mainWindowStage = windowStage;
    await loadBottomBarSettings(this.context);
    // 同步弹窗与确认弹窗材质设置到 AppStorage，供各面板/确认弹窗读取
    loadSheetMaterialSetting(this.context);
    loadConfirmDialogMaterialSetting(this.context);
    // 同步「默认打开标题栏」设置到 AppStorage，供首页初始维度读取
    loadDefaultTitleSetting(this.context);
    // 同步「图片切换动画」设置到 AppStorage，供发现页顶部图片使用
    loadHeroSwitchSetting(this.context);
    // 同步「图片预览背景」设置到 AppStorage，供首页与信件预览背景层读取
    loadPreviewBackdropSetting(this.context);
    loadPreviewLongTakeSetting(this.context);
    // 同步「底部导航栏显示发现页」设置到 AppStorage，供 Index 决定是否渲染发现页签
    loadShowDiscoverTabSetting(this.context);
    // 同步信箱邮箱名称到 AppStorage，供时光页信箱封面读取
    loadMailboxNameSetting(this.context);
    // 加载收藏页默认视图（收藏信 / 足迹，默认足迹）
    loadCollectionDefaultTab(this.context);
    // 加载华为账号登录态并静默校验，供「我的」页与用户页显示
    loadUserAccount(this.context);
    verifyHuaweiIdState(this.context).catch(() => {
      // 校验异常不影响启动
    });

    // 旧版信件附图仍指向首页旅行影像库：应用首屏前先复制到各信件独立目录，避免首页删图波及旧信。
    try {
      await loadLettersWithPhotoMigration(this.context);
    } catch (err) {
      hilog.error(DOMAIN, 'testTag', 'Failed to migrate letter photos. Cause: %{public}s', JSON.stringify(err));
    }

    // 刷新桌面卡片（信件/日程缓存）并同步本应用在系统日历中创建的日程。
    refreshHomeCardForms(this.context).catch((): void => {});
    syncSchedulesFromCalendar(this.context).then((synced: boolean): void => {
      if (synced) {
        refreshHomeCardForms(this.context).catch((): void => {});
      }
    }).catch((): void => {});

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
    this.mainWindowStage = undefined;
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
    syncWritingRecommendationReminders(this.context);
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
