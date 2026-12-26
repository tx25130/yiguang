import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';

/** 信件状态 */
export type LetterStatus = 'waiting' | 'arrived' | 'draft';

/** 信件数据模型 */
export interface TimeLetter {
  id: string;
  title: string;
  content: string;
  status: LetterStatus;
  createdAt: number;
  arriveAt: number;
  isFavorited: boolean;
  isReplied: boolean;
  paperId: string;
  moodId: string;
  /** 旧版单张附图路径（兼容读取，写入时同步为 photoPaths 首项）。 */
  photoPath?: string;
  /** 信件附图列表（写信页可添加多张，指向信件独立副本）。 */
  photoPaths?: string[];
  /** 与 photoPaths 对齐的首页影像库照片 ID（仅用于写信页回显勾选，不用于读取首页文件）。 */
  photoSourceIds?: string[];
  quickMinute?: boolean;
  isRead?: boolean;
}

/** 心情选项 */
export interface TimeMood {
  id: string;
  name: Resource;
  icon: Resource;
}

/** 信箱统计 */
export interface TimeMailboxStats {
  total: number;
  waiting: number;
  arrived: number;
  draft: number;
}

/** 信箱筛选类型 */
export type TimeMailboxFilter = 'waiting' | 'arrived' | 'draft';

const PREFS_NAME: string = 'my_app_settings';
const KEY_TIME_LETTERS: string = 'time_letters';

/** 获取心情列表 */
export function getTimeMoods(): TimeMood[] {
  const moods: TimeMood[] = [
    { id: 'happy', name: $r('app.string.time_mood_happy'), icon: $r('sys.symbol.sun_max_fill') },
    { id: 'calm', name: $r('app.string.time_mood_calm'), icon: $r('sys.symbol.leaf_fill') },
    { id: 'excited', name: $r('app.string.time_mood_excited'), icon: $r('sys.symbol.flag_fill') },
    { id: 'thoughtful', name: $r('app.string.time_mood_thoughtful'), icon: $r('sys.symbol.moon_fill') },
    { id: 'nostalgic', name: $r('app.string.time_mood_nostalgic'), icon: $r('sys.symbol.calendar_fill') },
    { id: 'grateful', name: $r('app.string.time_mood_grateful'), icon: $r('sys.symbol.person_badge_heart_fill') },
    { id: 'hopeful', name: $r('app.string.time_mood_hopeful'), icon: $r('sys.symbol.star_fill') },
    { id: 'gentle', name: $r('app.string.time_mood_gentle'), icon: $r('sys.symbol.heart_fill') },
    { id: 'healing', name: $r('app.string.time_mood_healing'), icon: $r('sys.symbol.flower') },
    { id: 'touched', name: $r('app.string.time_mood_touched'), icon: $r('sys.symbol.heart_circle_fill') },
    { id: 'missing', name: $r('app.string.time_mood_missing'), icon: $r('sys.symbol.paperplane_fill') },
    { id: 'relaxed', name: $r('app.string.time_mood_relaxed'), icon: $r('sys.symbol.cup_fill') }
  ];
  return moods;
}

/** 计算信箱统计 */
export function calculateMailboxStats(letters: TimeLetter[]): TimeMailboxStats {
  let waiting = 0;
  let arrived = 0;
  let draft = 0;
  for (const letter of letters) {
    if (letter.status === 'waiting') {
      waiting++;
    } else if (letter.status === 'arrived') {
      arrived++;
    } else if (letter.status === 'draft') {
      draft++;
    }
  }
  return { total: letters.length, waiting: waiting, arrived: arrived, draft: draft };
}

/** 筛选信件 */
export function filterLetters(letters: TimeLetter[], filter: TimeMailboxFilter): TimeLetter[] {
  return letters.filter(letter => letter.status === filter);
}

/** 检查信件是否已到达 */
export function isLetterArrived(letter: TimeLetter): boolean {
  return letter.status === 'waiting' && Date.now() >= letter.arriveAt;
}

/** 更新信件到达状态 */
export function updateLetterArrival(letters: TimeLetter[]): TimeLetter[] {
  const now = Date.now();
  return letters.map((letter: TimeLetter): TimeLetter => {
    if (letter.status === 'waiting' && now >= letter.arriveAt) {
      const updated = copyLetter(letter);
      updated.status = 'arrived';
      return updated;
    }
    return letter;
  });
}

// 跨页面实例串行提交，重建页面时等退出前的最后一笔写入完成。
let mailboxWrite: Promise<TimeLetter[] | undefined> = Promise.resolve<TimeLetter[] | undefined>(undefined);

// 入队时复制操作，出队时从最新信箱合并。未指定信件时只写回到期状态。
export function saveLetters(context: common.UIAbilityContext, item?: TimeLetter, remove: boolean = false,
  existing: boolean = false, readOnlyChange: boolean = false): Promise<TimeLetter[] | undefined> {
  const change = item ? copyLetter(item) : undefined;
  mailboxWrite = mailboxWrite.then(() => writeLetters(context, change, remove, existing, readOnlyChange));
  return mailboxWrite;
}

async function writeLetters(context: common.UIAbilityContext, change: TimeLetter | undefined,
  remove: boolean, existing: boolean, readOnlyChange: boolean): Promise<TimeLetter[] | undefined> {
  try {
    const pref = await preferences.getPreferences(context, PREFS_NAME);
    const previous = await pref.get(KEY_TIME_LETTERS, '[]');
    const letters = updateLetterArrival(parseLetters(previous));
    if (change) {
      const index = letters.findIndex((entry: TimeLetter) => entry.id === change.id);
      if (remove) {
        if (index >= 0) letters.splice(index, 1);
      } else if (index < 0) {
        if (existing || change.status === 'arrived') return undefined;
        letters.unshift(change);
      } else if (letters[index].status === 'draft' && change.status !== 'arrived') {
        letters[index] = change;
      } else if (letters[index].status === 'arrived' && change.status === 'arrived') {
        letters[index].isRead = letters[index].isRead || change.isRead;
        if (!readOnlyChange) letters[index].isFavorited = change.isFavorited;
      } else {
        return undefined;
      }
    }
    const lettersJson = JSON.stringify(letters);
    try {
      await pref.put(KEY_TIME_LETTERS, lettersJson);
      await pref.flush();
    } catch {
      // flush 失败时同步恢复首选项缓存，避免其它设置刷新时写入未确认的封存。
      await pref.put(KEY_TIME_LETTERS, previous);
      return undefined;
    }
    return letters;
  } catch (err) {
    console.error('Failed to save time letters:', err);
    return undefined;
  }
}

export function parseLetters(lettersJson: preferences.ValueType): TimeLetter[] {
  if (typeof lettersJson !== 'string') throw new Error('Invalid mailbox');
  const letters: TimeLetter[] = JSON.parse(lettersJson);
  if (!Array.isArray(letters)) throw new Error('Invalid mailbox');
  const ids = new Set<string>();
  for (const item of letters) {
    if (!item || typeof item.id !== 'string' || !item.id.trim() || ids.has(item.id) ||
      typeof item.title !== 'string' || typeof item.content !== 'string' ||
      !['waiting', 'draft', 'arrived'].includes(item.status) ||
      !Number.isFinite(item.createdAt) || !Number.isFinite(item.arriveAt) ||
      typeof item.isFavorited !== 'boolean' || typeof item.isReplied !== 'boolean' ||
      typeof item.paperId !== 'string' || typeof item.moodId !== 'string' ||
      (item.photoPath !== undefined && typeof item.photoPath !== 'string') ||
      (item.photoPaths !== undefined && (!Array.isArray(item.photoPaths) ||
        (item.photoPaths as string[]).some((p: string): boolean => typeof p !== 'string'))) ||
      (item.photoSourceIds !== undefined && (!Array.isArray(item.photoSourceIds) ||
        (item.photoSourceIds as string[]).some((p: string): boolean => typeof p !== 'string'))) ||
      (item.quickMinute !== undefined && typeof item.quickMinute !== 'boolean') ||
      (item.isRead !== undefined && typeof item.isRead !== 'boolean')) {
      throw new Error('Invalid mailbox');
    }
    ids.add(item.id);
  }
  return letters;
}

/** 从本地存储加载信件 */
export async function loadLetters(context: common.UIAbilityContext): Promise<TimeLetter[]> {
  try {
    const pref = await preferences.getPreferences(context, PREFS_NAME);
    const precedingWrite = mailboxWrite;
    await precedingWrite;
    const lettersJson = await pref.get(KEY_TIME_LETTERS, '[]');
    const letters = parseLetters(lettersJson);
    if (precedingWrite !== mailboxWrite) return loadLetters(context);
    return letters;
  } catch (err) {
    console.error('Failed to load time letters:', err);
    throw new Error('Mailbox unavailable');
  }
}

/** 创建新信件 */
export function createTimeLetter(
  title: string,
  content: string,
  arriveAt: number,
  paperId: string,
  moodId: string,
  photoPath?: string
): TimeLetter {
  const id = `letter_${Date.now()}_${Math.random().toString(36).substring(2, 11)}`;
  return {
    id: id,
    title: title,
    content: content,
    status: 'waiting',
    createdAt: Date.now(),
    arriveAt: arriveAt,
    isFavorited: false,
    isReplied: false,
    paperId: paperId,
    moodId: moodId,
    photoPath: photoPath
  };
}

/** 创建草稿 */
export function createDraft(
  title: string,
  content: string,
  arriveAt: number,
  paperId: string,
  moodId: string,
  photoPath?: string
): TimeLetter {
  const letter = createTimeLetter(title, content, arriveAt, paperId, moodId, photoPath);
  letter.status = 'draft';
  return letter;
}

/** 读取信件附图：优先多图 photoPaths，旧数据回退单图 photoPath。 */
export function getLetterPhotoPaths(letter: TimeLetter): string[] {
  if (Array.isArray(letter.photoPaths)) {
    return letter.photoPaths.filter((p: string): boolean => typeof p === 'string' && p.length > 0);
  }
  return typeof letter.photoPath === 'string' && letter.photoPath.length > 0 ? [letter.photoPath] : [];
}

/** 读取与附图列表对齐的首页来源照片 ID；缺省/旧数据用空串占位。 */
export function getLetterPhotoSourceIds(letter: TimeLetter): string[] {
  const paths: string[] = getLetterPhotoPaths(letter);
  const raw: string[] = Array.isArray(letter.photoSourceIds) ? letter.photoSourceIds : [];
  const result: string[] = [];
  for (let i: number = 0; i < paths.length; i++) {
    const source: string | undefined = raw[i];
    result.push(typeof source === 'string' ? source : '');
  }
  return result;
}

/** 写回信件附图（同步 photoPaths/photoPath/photoSourceIds，空列表清空三个字段）。 */
export function applyLetterPhotoSelection(letter: TimeLetter, paths: string[], sourceIds: string[]): void {
  const nextPaths: string[] = [];
  const nextSources: string[] = [];
  for (let i: number = 0; i < paths.length; i++) {
    const path: string = paths[i];
    if (typeof path !== 'string' || path.length === 0) {
      continue;
    }
    nextPaths.push(path);
    const source: string | undefined = sourceIds[i];
    nextSources.push(typeof source === 'string' ? source : '');
  }
  if (nextPaths.length === 0) {
    letter.photoPaths = undefined;
    letter.photoPath = undefined;
    letter.photoSourceIds = undefined;
    return;
  }
  letter.photoPaths = nextPaths;
  letter.photoPath = nextPaths[0];
  letter.photoSourceIds = nextSources.some((id: string): boolean => id.length > 0) ? nextSources : undefined;
}

/** 用完整信件快照覆盖存储（仅供旧附图迁移等整体校正使用，仍走串行写入队列）。 */
export function saveLettersSnapshot(context: common.UIAbilityContext,
  letters: TimeLetter[]): Promise<TimeLetter[] | undefined> {
  let snapshot: string = '[]';
  try {
    snapshot = JSON.stringify(letters);
  } catch (err) {
    console.error('Failed to serialize time letters snapshot:', err);
    return Promise.resolve<TimeLetter[] | undefined>(undefined);
  }
  const run: Promise<TimeLetter[] | undefined> = mailboxWrite.then(async () => {
    try {
      const parsed: TimeLetter[] = parseLetters(snapshot);
      const pref = await preferences.getPreferences(context, PREFS_NAME);
      const previous = await pref.get(KEY_TIME_LETTERS, '[]');
      try {
        await pref.put(KEY_TIME_LETTERS, snapshot);
        await pref.flush();
      } catch {
        await pref.put(KEY_TIME_LETTERS, previous);
        return undefined;
      }
      return parsed;
    } catch (err) {
      console.error('Failed to save time letters snapshot:', err);
      return undefined;
    }
  });
  mailboxWrite = run;
  return run;
}

export function createReplyDraft(original: TimeLetter): TimeLetter {
  const draft: TimeLetter = createDraft(original.title, '', getMinimumArriveTime(), original.paperId, 'calm');
  draft.quickMinute = true;
  return draft;
}

export function copyLetter(letter: TimeLetter): TimeLetter {
  return JSON.parse(JSON.stringify(letter)) as TimeLetter;
}

/** 格式化倒计时 */
export function formatCountdown(targetTime: number, now: number): ResourceStr {
  const seconds = Math.max(0, Math.ceil((targetTime - now) / 1000));
  if (seconds >= 86400) {
    return $r('app.string.time_left', Math.floor(seconds / 86400), Math.floor(seconds / 3600) % 24);
  }
  return [Math.floor(seconds / 3600), Math.floor(seconds / 60) % 60, seconds % 60]
    .map((n: number) => n.toString().padStart(2, '0')).join(':');
}

/** 格式化日期时间 */
export function formatDateTime(timestamp: number): string {
  const date = new Date(timestamp);
  const year = date.getFullYear();
  const month = date.getMonth() + 1;
  const day = date.getDate();
  const hour = date.getHours();
  const minute = date.getMinutes();
  return `${year}-${month.toString().padStart(2, '0')}-${day.toString().padStart(2, '0')} ${hour.toString().padStart(2, '0')}:${minute.toString().padStart(2, '0')}`;
}

/** 检查是否为未来时间 */
export function isFutureTime(timestamp: number): boolean {
  return timestamp > Date.now();
}

/** 计算最短等待时间（至少1分钟后） */
export function getMinimumArriveTime(): number {
  return Date.now() + 60 * 1000;
}

/** 获取足迹统计（已读信件数） */
export function getFootprints(letters: TimeLetter[]): number {
  return letters.filter(letter => letter.status === 'arrived' && letter.isRead === true).length;
}

/** 获取集邮预览（已收藏信件） */
export function getStampPreview(letters: TimeLetter[]): TimeLetter[] {
  return letters.filter(letter => letter.isFavorited && letter.status === 'arrived');
}

/** 获取已读抵达信件的足迹列表（按抵达时间从新到旧，同时间按写信时间倒序）。 */
export function getFootprintLetters(letters: TimeLetter[]): TimeLetter[] {
  return letters
    .filter((letter: TimeLetter): boolean => letter.status === 'arrived' && letter.isRead === true)
    .slice()
    .sort((a: TimeLetter, b: TimeLetter): number => {
      if (b.arriveAt !== a.arriveAt) return b.arriveAt - a.arriveAt;
      return b.createdAt - a.createdAt;
    });
}