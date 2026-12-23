import { BusinessError, pasteboard } from '@kit.BasicServicesKit';
import { SettingsArticleItem, SettingsArticlePage } from '../components/SettingsArticlePage';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';

const FEEDBACK_EMAIL: string = 't15031882831@petalmail.com';

@Entry
@Component
struct FeedbackSettingsPage {
  private copyEmail(): void {
    try {
      const pasteboardData: pasteboard.PasteData = pasteboard.createData(pasteboard.MIMETYPE_TEXT_PLAIN, FEEDBACK_EMAIL);
      const systemPasteboard = pasteboard.getSystemPasteboard();
      systemPasteboard.setData(pasteboardData).then(() => {
        this.getUIContext().getPromptAction().showToast({
          message: $r('app.string.settings_feedback_email_copied')
        });
      }).catch((error: BusinessError) => {
        this.getUIContext().getPromptAction().showToast({
          message: $r('app.string.settings_feedback_email_copy_failed')
        });
        console.error(`[FeedbackSettingsPage] copy email failed: ${error.code}, ${error.message}`);
      });
    } catch (err) {
      const error: BusinessError = err as BusinessError;
      this.getUIContext().getPromptAction().showToast({
        message: $r('app.string.settings_feedback_email_copy_failed')
      });
      console.error(`[FeedbackSettingsPage] pasteboard error: ${error.code}, ${error.message}`);
    }
  }

  private items: SettingsArticleItem[] = [
    {
      key: 'channel',
      title: $r('app.string.settings_feedback_channel_title'),
      detail: $r('app.string.settings_feedback_channel_detail')
    },
    {
      key: 'troubleshoot',
      title: $r('app.string.settings_feedback_troubleshoot_title'),
      detail: $r('app.string.settings_feedback_troubleshoot_detail')
    },
    {
      key: 'email',
      title: $r('app.string.settings_feedback_email_title'),
      detail: $r('app.string.settings_feedback_email_detail'),
      actionLabel: $r('app.string.settings_feedback_email_action'),
      onAction: (): void => this.copyEmail()
    }
  ];

  build() {
    Column() {
      SettingsArticlePage({
        title: $r('app.string.settings_about_feedback'),
        items: this.items
      })
    }
    .width('100%')
    .height('100%')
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
