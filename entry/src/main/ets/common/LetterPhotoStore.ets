import { common } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { TravelPhoto, loadPhotos } from './TravelLibrary';
import {
  TimeLetter, applyLetterPhotoSelection, copyLetter, getLetterPhotoPaths, getLetterPhotoSourceIds,
  loadLetters, saveLettersSnapshot
} from './TimeLetter';

/** 信件附图独立存档根目录（位于应用沙箱 filesDir 下）。 */
export const LETTER_PHOTO_DIR_NAME: string = 'letter_photos';

function shortHash(text: string): string {
  let hash: number = 0x811c9dc5;
  for (let i: number = 0; i < text.length; i++) {
    hash ^= text.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return (hash >>> 0).toString(16).padStart(8, '0');
}

/** 把信件 ID 转为无碰撞风险的安全目录名：仅保留字母数字，其余字符转 _HEX_ 编码。 */
export function sanitizeLetterDirName(letterId: string): string {
  const raw: string = letterId.trim();
  let result: string = '';
  for (let i: number = 0; i < raw.length; i++) {
    const ch: string = raw.charAt(i);
    const code: number = ch.charCodeAt(0);
    const keep: boolean = (code >= 48 && code <= 57) || (code >= 65 && code <= 90) ||
      (code >= 97 && code <= 122);
    result += keep ? ch : '_' + code.toString(16) + '_';
  }
  if (result === '' || result === '.' || result === '..' || result === 'letter') {
    return 'letter_' + shortHash(raw);
  }
  if (result.length > 120) {
    return result.substring(0, 110) + '_' + shortHash(raw);
  }
  return result;
}

export function letterPhotoRootForFilesDir(filesDir: string): string {
  return filesDir + '/' + LETTER_PHOTO_DIR_NAME;
}

export function letterPhotoDirForFilesDir(filesDir: string, letterId: string): string {
  return letterPhotoRootForFilesDir(filesDir) + '/' + sanitizeLetterDirName(letterId);
}

export function isLetterPhotoPathForFilesDir(filesDir: string, path: string): boolean {
  return path.startsWith(letterPhotoRootForFilesDir(filesDir) + '/');
}

function photoExtension(path: string): string {
  const slash: number = path.lastIndexOf('/');
  const dot: number = path.lastIndexOf('.');
  if (dot <= slash) {
    return 'jpg';
  }
  const suffix: string = path.substring(dot + 1);
  return /^[a-zA-Z0-9]+$/.test(suffix) ? suffix : 'jpg';
}

/** 为信件生成唯一副本路径并确保其目录存在（路径确定后、复制完成前可用作清理保护）。 */
export async function allocateLetterPhotoPath(context: common.UIAbilityContext, letterId: string,
  sourcePath: string): Promise<string> {
  const dir: string = letterPhotoDirForFilesDir(context.filesDir, letterId);
  if (!(await fileIo.access(dir))) {
    await fileIo.mkdir(dir, true);
  }
  const ext: string = photoExtension(sourcePath);
  let candidate: string = '';
  for (let attempt: number = 0; attempt < 6; attempt++) {
    candidate = dir + '/' + Date.now().toString() + '_' +
      Math.floor(Math.random() * 1000000).toString() + '_' + attempt.toString() + '.' + ext;
    if (!(await fileIo.access(candidate))) {
      return candidate;
    }
  }
  return candidate;
}

/** 复制沙箱内源文件到目标副本路径（失败时调用方负责清理半成品）。 */
export async function copyPhotoToPath(sourcePath: string, destPath: string): Promise<void> {
  const src: fileIo.File = await fileIo.open(sourcePath, fileIo.OpenMode.READ_ONLY);
  try {
    await fileIo.copyFile(src.fd, destPath);
  } finally {
    await fileIo.close(src);
  }
}

export async function deleteFileQuietly(path: string): Promise<void> {
  if (path === '') {
    return;
  }
  try {
    if (await fileIo.access(path)) {
      await fileIo.unlink(path);
    }
  } catch {
    // 清理失败不阻断主流程。
  }
}

/** 复制系统图库 URI 指向的照片到目标副本路径（失败时调用方负责清理半成品）。 */
export async function copyUriToPath(uri: string, destPath: string): Promise<void> {
  const src: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
  try {
    await fileIo.copyFile(src.fd, destPath);
  } finally {
    await fileIo.close(src);
  }
}

/** 复制源照片到信件独立目录并返回副本路径；失败时清理残留副本。 */
export async function copyPhotoToLetterDir(context: common.UIAbilityContext, letterId: string,
  sourcePath: string): Promise<string> {
  let dest: string = '';
  try {
    dest = await allocateLetterPhotoPath(context, letterId, sourcePath);
    await copyPhotoToPath(sourcePath, dest);
    return dest;
  } catch {
    if (dest !== '') {
      await deleteFileQuietly(dest);
    }
    throw new Error('Letter photo copy failed');
  }
}

/** 递归清理文件或目录（失败静默，供清理孤立副本使用）。 */
async function removePathQuietly(path: string): Promise<void> {
  try {
    if (!(await fileIo.access(path))) {
      return;
    }
    const info: fileIo.Stat = await fileIo.stat(path);
    if (info.isDirectory()) {
      const names: string[] = await fileIo.listFile(path);
      for (const name of names) {
        await removePathQuietly(path + '/' + name);
      }
      await fileIo.rmdir(path);
    } else {
      await fileIo.unlink(path);
    }
  } catch {
    // 清理失败不阻断主流程，后续加载再尝试。
  }
}

/** 删除某封信件的整个附图目录（含目录内残留副本；信件本身删除后调用）。 */
export async function removeLetterPhotoDir(context: common.UIAbilityContext, letterId: string): Promise<void> {
  const dir: string = letterPhotoDirForFilesDir(context.filesDir, letterId);
  await removePathQuietly(dir);
}

export type LetterPhotoPathGuard = (path: string) => boolean;

/** 删除信件目录下不再被该信件引用的副本文件；guard 在逐个删除前现取，避免误删并发新增的副本。 */
export async function cleanupLetterPhotoDir(context: common.UIAbilityContext, letterId: string,
  keepPaths: Set<string>, guard?: LetterPhotoPathGuard): Promise<void> {
  const dir: string = letterPhotoDirForFilesDir(context.filesDir, letterId);
  try {
    if (!(await fileIo.access(dir))) {
      return;
    }
    const names: string[] = await fileIo.listFile(dir);
    for (const name of names) {
      const fullPath: string = dir + '/' + name;
      const protectedNow: boolean = keepPaths.has(fullPath) || (guard !== undefined && guard(fullPath));
      if (!protectedNow) {
        await removePathQuietly(fullPath);
      }
    }
  } catch {
    // 清理失败不影响当前编辑流程，后续加载会再次清理。
  }
}

function sameStringArray(a: string[], b: string[]): boolean {
  if (a.length !== b.length) {
    return false;
  }
  for (let i: number = 0; i < a.length; i++) {
    if (a[i] !== b[i]) {
      return false;
    }
  }
  return true;
}

/**
 * 把旧版仍指向首页影像库（或其它外部路径）的信件附图复制为信件独立副本，并回写路径。
 * 已位于 letter_photos 下的路径保持不动；单张复制失败时保留原路径，下次加载再重试。
 */
export async function migrateLoadedLetterPhotos(context: common.UIAbilityContext,
  letters: TimeLetter[]): Promise<TimeLetter[]> {
  let homePhotos: TravelPhoto[] = [];
  try {
    homePhotos = await loadPhotos(context);
  } catch {
    // 读取首页索引失败不阻断迁移：仅无法回填来源 ID，副本仍按原路径复制。
  }
  const homeIdByPath: Map<string, string> = new Map<string, string>();
  for (const photo of homePhotos) {
    homeIdByPath.set(photo.path, photo.id);
  }
  const createdPaths: string[] = [];
  let changed: boolean = false;
  // 在副本上迁移：快照写入失败时原入参保持旧路径，避免返回已清理副本的新路径。
  const working: TimeLetter[] = letters.map((letter: TimeLetter): TimeLetter => copyLetter(letter));
  for (const letter of working) {
    const paths: string[] = getLetterPhotoPaths(letter);
    if (paths.length === 0) {
      continue;
    }
    const sources: string[] = getLetterPhotoSourceIds(letter);
    const nextPaths: string[] = [];
    const nextSources: string[] = [];
    for (let i: number = 0; i < paths.length; i++) {
      const path: string = paths[i];
      let source: string = sources[i] ?? '';
      if (source === '' && homeIdByPath.has(path)) {
        source = homeIdByPath.get(path) ?? '';
      }
      if (isLetterPhotoPathForFilesDir(context.filesDir, path)) {
        nextPaths.push(path);
        nextSources.push(source);
        continue;
      }
      try {
        const dest: string = await copyPhotoToLetterDir(context, letter.id, path);
        createdPaths.push(dest);
        nextPaths.push(dest);
        nextSources.push(source);
      } catch {
        nextPaths.push(path);
        nextSources.push(source);
      }
    }
    const currentPaths: string[] = getLetterPhotoPaths(letter);
    const currentSources: string[] = getLetterPhotoSourceIds(letter);
    const desiredPhotoPath: string | undefined = nextPaths.length > 0 ? nextPaths[0] : undefined;
    if (!sameStringArray(currentPaths, nextPaths) || !sameStringArray(currentSources, nextSources) ||
      letter.photoPath !== desiredPhotoPath) {
      applyLetterPhotoSelection(letter, nextPaths, nextSources);
      changed = true;
    }
  }
  if (!changed) {
    return letters;
  }
  const saved: TimeLetter[] | undefined = await saveLettersSnapshot(context, working);
  if (saved === undefined) {
    for (const path of createdPaths) {
      await deleteFileQuietly(path);
    }
    throw new Error('Failed to persist migrated letter photos');
  }
  return saved;
}

async function cleanupLetterPhotoStorage(context: common.UIAbilityContext, letters: TimeLetter[]): Promise<void> {
  const root: string = letterPhotoRootForFilesDir(context.filesDir);
  try {
    if (!(await fileIo.access(root))) {
      return;
    }
    const validDirs: Set<string> = new Set<string>();
    for (const letter of letters) {
      const dirName: string = sanitizeLetterDirName(letter.id);
      validDirs.add(dirName);
      await cleanupLetterPhotoDir(context, letter.id, new Set<string>(getLetterPhotoPaths(letter)));
    }
    const entries: string[] = await fileIo.listFile(root);
    for (const entry of entries) {
      if (!validDirs.has(entry)) {
        await removePathQuietly(root + '/' + entry);
      }
    }
  } catch {
    // 孤儿副本清理属于维护动作，失败不阻塞加载。
  }
}

// 迁移/清理按加载顺序串行，避免启动与页面重载并发复制产生重复副本或旧快照覆盖。
let letterPhotoQueue: Promise<void> = Promise.resolve<void>(undefined);

/** 加载信件并完成旧附图复制迁移与孤儿副本清理；供启动流程及「我的」页重载使用。 */
export function loadLettersWithPhotoMigration(context: common.UIAbilityContext): Promise<TimeLetter[]> {
  const run: Promise<TimeLetter[]> = letterPhotoQueue.then(async (): Promise<TimeLetter[]> => {
    const letters: TimeLetter[] = await loadLetters(context);
    let result: TimeLetter[] = letters;
    try {
      result = await migrateLoadedLetterPhotos(context, letters);
    } catch (err) {
      // 迁移失败保留旧信件路径，下次加载重试；失败前创建的副本已由迁移逻辑清理。
      console.error('Failed to migrate letter photos:', JSON.stringify(err));
      result = letters;
    }
    await cleanupLetterPhotoStorage(context, result);
    return result;
  });
  letterPhotoQueue = run.then((): void => {}, (): void => {});
  return run;
}
