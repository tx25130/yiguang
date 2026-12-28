import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { TimeLetter, loadLetters, saveLettersSnapshot } from './TimeLetter';
import { isFirstLaunchGuideShown } from './FirstLaunchGuide';

const PREF_NAME: string = 'my_app_settings';
export const KEY_FIRST_LAUNCH_LETTER_DELIVERED: string = 'firstLaunchLetterDelivered';
export const KEY_FIRST_LAUNCH_OPEN_MAILBOX: string = 'firstLaunchOpenMailbox';
export const FIRST_LAUNCH_LETTER_ID: string = 'letter_first_launch_known_issues_v1';

/** 首次说明信只插入一次；已存在同 ID 信件时保持原顺序不变。 */
export function mergeFirstLaunchLetter(letters: TimeLetter[], letter: TimeLetter): TimeLetter[] {
  if (letters.some((item: TimeLetter): boolean => item.id === letter.id)) {
    return letters;
  }
  return [letter, ...letters];
}

function readResourceText(context: common.UIAbilityContext, res: Resource): string {
  try {
    return context.resourceManager.getStringSync(res.id);
  } catch {
    return '';
  }
}

export function buildFirstLaunchLetterContent(context: common.UIAbilityContext): string {
  return readResourceText(context, $r('app.string.first_launch_letter_content'));
}

/** 构造首次启动说明信：已抵达、未读，复用现有掉落动画与置顶卡（支持长按删除）。 */
export function buildFirstLaunchLetter(context: common.UIAbilityContext, now: number = Date.now()): TimeLetter {
  return {
    id: FIRST_LAUNCH_LETTER_ID,
    title: readResourceText(context, $r('app.string.first_launch_letter_title')),
    content: buildFirstLaunchLetterContent(context),
    status: 'arrived',
    createdAt: now,
    arriveAt: now,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'gentle',
    isRead: false
  };
}

/** 首次说明信是否已完成发放判断（含已有用户跳过与发放成功）。 */
export function isFirstLaunchLetterDelivered(context: common.UIAbilityContext): boolean {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const stored: preferences.ValueType = pref.getSync(KEY_FIRST_LAUNCH_LETTER_DELIVERED, false);
    return typeof stored === 'boolean' && stored;
  } catch {
    return false;
  }
}

export function markFirstLaunchLetterDelivered(context: common.UIAbilityContext): void {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_FIRST_LAUNCH_LETTER_DELIVERED, true);
    pref.flush();
  } catch {
    // 写入失败不影响本次展示；下次启动按同 ID 去重补写标记。
  }
}

/**
 * 仅首次安装启动（引导页尚未完成）发放一封已抵达说明信；已有用户升级不补发。
 * 返回是否成功写入；已存在同 ID 信件时补齐标记并返回 false（不重复插入）。
 */
export async function seedFirstLaunchLetterIfNeeded(context: common.UIAbilityContext): Promise<boolean> {
  if (isFirstLaunchLetterDelivered(context) || isFirstLaunchGuideShown(context)) {
    return false;
  }
  try {
    const letters: TimeLetter[] = await loadLetters(context);
    if (letters.some((item: TimeLetter): boolean => item.id === FIRST_LAUNCH_LETTER_ID)) {
      markFirstLaunchLetterDelivered(context);
      return false;
    }
    const letter: TimeLetter = buildFirstLaunchLetter(context);
    const saved: TimeLetter[] | undefined = await saveLettersSnapshot(context,
      mergeFirstLaunchLetter(letters, letter));
    if (saved === undefined) {
      return false;
    }
    markFirstLaunchLetterDelivered(context);
    return true;
  } catch (err) {
    console.error('Failed to seed first launch letter: ' + JSON.stringify(err));
    return false;
  }
}

/** 引导页点「开始使用」后请求首页切到时光页信箱并播放首信掉落动画。 */
export function requestOpenFirstLaunchLetter(): void {
  AppStorage.setOrCreate<boolean>(KEY_FIRST_LAUNCH_OPEN_MAILBOX, true);
}

/** Index 启动时消费一次切页请求，避免重建页面时重复跳转。 */
export function consumeOpenFirstLaunchLetter(): boolean {
  const pending: boolean = AppStorage.get<boolean>(KEY_FIRST_LAUNCH_OPEN_MAILBOX) ?? false;
  if (pending) {
    AppStorage.setOrCreate<boolean>(KEY_FIRST_LAUNCH_OPEN_MAILBOX, false);
  }
  return pending;
}
