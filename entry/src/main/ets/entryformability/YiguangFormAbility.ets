import { FormExtensionAbility, formBindingData, formInfo, formProvider } from '@kit.FormKit';
import { Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  buildHomeCardBindingData, loadHomeCardWidth, refreshHomeCardForms, registerHomeCardFormId,
  removeHomeCardFormId, saveHomeCardWidth
} from '../common/HomeCard';
import { syncSchedulesFromCalendar } from '../common/ScheduleStore';

const DOMAIN: number = 0x0000;
const TAG: string = 'YiguangFormAbility';

/** 桌面卡片「驿光日程与信件」提供方：创建/刷新/删除卡片生命周期。 */
export default class YiguangFormAbility extends FormExtensionAbility {
  private calendarSyncing: boolean = false;

  /** 卡片定时刷新时先同步系统日历缓存，再重绘所有已注册卡片；不打开驿光也能收录系统日历新建日程。 */
  private syncCalendarAndRefreshForms(): void {
    if (this.calendarSyncing) {
      return;
    }
    this.calendarSyncing = true;
    syncSchedulesFromCalendar(this.context).then((synced: boolean): Promise<void> | void => {
      if (!synced) {
        return;
      }
      hilog.info(DOMAIN, TAG, 'calendar synced for forms');
      return refreshHomeCardForms(this.context);
    }).catch((err: Error) => {
      hilog.warn(DOMAIN, TAG, 'calendar sync for forms failed: %{public}s', JSON.stringify(err));
    }).finally(() => {
      this.calendarSyncing = false;
    });
  }
  private updateWithWidth(formId: string, widthVp: number): void {
    try {
      saveHomeCardWidth(this.context, formId, widthVp);
      registerHomeCardFormId(this.context, formId);
      const data: formBindingData.FormBindingData = buildHomeCardBindingData(this.context, widthVp);
      formProvider.updateForm(formId, data).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'updateForm failed: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'updateWithWidth failed: %{public}s', JSON.stringify(err));
    }
  }

  /** 获取卡片实际尺寸后重新生成数据，确保单行字数按真实宽度计算。 */
  private refreshWithRect(formId: string): void {
    if (formId.length === 0) {
      return;
    }
    try {
      formProvider.getFormRect(formId).then((rect: formInfo.Rect) => {
        if (rect.width > 0) {
          this.updateWithWidth(formId, rect.width);
        }
      }).catch((err: Error) => {
        hilog.warn(DOMAIN, TAG, 'getFormRect failed: %{public}s', JSON.stringify(err));
      });
    } catch (err) {
      hilog.warn(DOMAIN, TAG, 'getFormRect exception: %{public}s', JSON.stringify(err));
    }
  }

  onAddForm(want: Want): formBindingData.FormBindingData {
    let formId: string = '';
    try {
      const params = want.parameters;
      if (params !== undefined) {
        const idValue = params[formInfo.FormParam.IDENTITY_KEY];
        if (typeof idValue === 'string' && idValue.length > 0) {
          formId = idValue;
          registerHomeCardFormId(this.context, formId);
        }
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'register form id failed: %{public}s', JSON.stringify(err));
    }
    const widthVp: number = loadHomeCardWidth(this.context, formId);
    this.refreshWithRect(formId);
    this.syncCalendarAndRefreshForms();
    return buildHomeCardBindingData(this.context, widthVp);
  }

  onCastToNormalForm(formId: string): void {
    registerHomeCardFormId(this.context, formId);
    this.refreshWithRect(formId);
    this.syncCalendarAndRefreshForms();
  }

  onUpdateForm(formId: string): void {
    try {
      registerHomeCardFormId(this.context, formId);
      const widthVp: number = loadHomeCardWidth(this.context, formId);
      const data: formBindingData.FormBindingData = buildHomeCardBindingData(this.context, widthVp);
      formProvider.updateForm(formId, data).catch((err: Error) => {
        hilog.error(DOMAIN, TAG, 'updateForm failed: %{public}s', JSON.stringify(err));
      });
      this.refreshWithRect(formId);
      this.syncCalendarAndRefreshForms();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'onUpdateForm failed: %{public}s', JSON.stringify(err));
    }
  }

  onSizeChanged(formId: string, newDimension: formInfo.FormDimension, newRect: formInfo.Rect): void {
    if (newRect.width > 0) {
      this.updateWithWidth(formId, newRect.width);
    }
  }

  onRemoveForm(formId: string): void {
    removeHomeCardFormId(this.context, formId);
  }

  onAcquireFormState(want: Want): formInfo.FormState {
    return formInfo.FormState.READY;
  }
}
