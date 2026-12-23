import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';

const PREF_NAME: string = 'my_app_settings';
const KEY_MAILBOX_REVEAL_SEEN: string = 'mailboxRevealSeen';
const MAX_SEEN_COUNT: number = 300;

/** 读取已播放过「新信掉落」动画的信件 ID 列表。 */
export function loadMailboxRevealSeen(context: common.UIAbilityContext): string[] {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const raw = pref.getSync(KEY_MAILBOX_REVEAL_SEEN, '[]') as string;
    const parsed: string[] = JSON.parse(raw) as string[];
    if (!Array.isArray(parsed)) {
      return [];
    }
    const result: string[] = [];
    for (const item of parsed) {
      if (typeof item === 'string' && item.length > 0) {
        result.push(item);
      }
    }
    return result;
  } catch {
    return [];
  }
}

/** 保存已播放过「新信掉落」动画的信件 ID 列表（有限长度，避免无限增长）。 */
export function saveMailboxRevealSeen(context: common.UIAbilityContext, ids: string[]): void {
  try {
    const trimmed = ids.length > MAX_SEEN_COUNT ? ids.slice(ids.length - MAX_SEEN_COUNT) : ids;
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_MAILBOX_REVEAL_SEEN, JSON.stringify(trimmed));
    pref.flush();
  } catch {
    // 写入失败不影响本次展示，下次进入最多重播一次。
  }
}
