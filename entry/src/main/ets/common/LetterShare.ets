import { bundleManager, common } from '@kit.AbilityKit';
import { zlib } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import {
  TimeLetter, applyLetterPhotoSelection, copyLetter, getLetterPhotoPaths, loadLetters, parseLetters,
  saveLettersSnapshot
} from './TimeLetter';
import { sanitizeLetterDirName } from './LetterPhotoStore';

export const LETTER_SHARE_FORMAT_VERSION: number = 1;
export const LETTER_SHARE_KIND: string = 'yiguang-letter-share';
export const LETTER_SHARE_EXTENSION: string = '.yiguangletter';
export const LETTER_SHARE_MANIFEST_FILE: string = 'manifest.json';
export const LETTER_SHARE_LETTERS_FILE: string = 'letters.json';
export const LETTER_SHARE_PHOTO_DIR: string = 'letter_photos';
export const LETTER_SHARE_MAX_LETTERS: number = 100;
export const LETTER_SHARE_MAX_PHOTOS: number = 500;
export const LETTER_SHARE_MAX_FILE_BYTES: number = 50 * 1024 * 1024;
export const LETTER_SHARE_MAX_TOTAL_BYTES: number = 400 * 1024 * 1024;

export interface LetterShareFileEntry {
  path: string;
  size: number;
}

export interface LetterShareManifest {
  formatVersion: number;
  kind: string;
  appVersion: string;
  versionCode: number;
  exportedAt: number;
  letterCount: number;
  photoCount: number;
  files: LetterShareFileEntry[];
}

export interface LetterShareMergeResult {
  letters: TimeLetter[];
  imported: TimeLetter[];
  skipped: number;
}

export interface LetterSharePackage {
  manifest: LetterShareManifest;
  letters: TimeLetter[];
}

export interface LetterShareExportResult {
  fileName: string;
  filePath: string;
  manifest: LetterShareManifest;
}

export interface LetterShareImportResult {
  letters: TimeLetter[];
  imported: TimeLetter[];
  skipped: number;
  waitingCount: number;
  arrivedCount: number;
  draftCount: number;
  photoCount: number;
}

const ZIP_OPTIONS: zlib.Options = {
  level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
  memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
  strategy: zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY,
  keepTopLevelFolder: false
};

function isNonNegativeInteger(value: number): boolean {
  return typeof value === 'number' && Number.isFinite(value) &&
    Math.floor(value) === value && value >= 0;
}

/** 分享包内相对路径安全校验：只允许 letter_photos/<dir>/<file> 三段路径，不允许穿越/绝对路径/反斜杠。 */
export function isSafeLetterShareRelativePath(path: string): boolean {
  if (typeof path !== 'string' || path.length === 0 || path.length > 512 || path.startsWith('/') ||
    path.endsWith('/') || path.indexOf('\\') >= 0) {
    return false;
  }
  const segments: string[] = path.split('/');
  if (segments.length !== 3 || segments[0] !== LETTER_SHARE_PHOTO_DIR) {
    return false;
  }
  for (const segment of segments) {
    if (segment.length === 0 || segment === '.' || segment === '..') {
      return false;
    }
  }
  return true;
}

/** 校验附图路径是否属于该信件的分享目录。 */
export function isLetterSharePhotoPathForLetter(path: string, letterId: string): boolean {
  if (!isSafeLetterShareRelativePath(path)) {
    return false;
  }
  const segments: string[] = path.split('/');
  return segments[1] === sanitizeLetterDirName(letterId);
}

export function parseLetterShareManifest(raw: string): LetterShareManifest {
  let parsed: LetterShareManifest;
  try {
    parsed = JSON.parse(raw) as LetterShareManifest;
  } catch {
    throw new Error('Invalid letter share manifest');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error('Invalid letter share manifest');
  }
  if (parsed.formatVersion !== LETTER_SHARE_FORMAT_VERSION) {
    throw new Error('Unsupported letter share format');
  }
  if (parsed.kind !== LETTER_SHARE_KIND) {
    throw new Error('Invalid letter share manifest');
  }
  if (typeof parsed.appVersion !== 'string' || parsed.appVersion.length === 0 ||
    typeof parsed.versionCode !== 'number' || !Number.isFinite(parsed.versionCode) ||
    typeof parsed.exportedAt !== 'number' || !Number.isFinite(parsed.exportedAt) || parsed.exportedAt <= 0 ||
    !isNonNegativeInteger(parsed.letterCount) || parsed.letterCount === 0 ||
    parsed.letterCount > LETTER_SHARE_MAX_LETTERS ||
    !isNonNegativeInteger(parsed.photoCount) || parsed.photoCount > LETTER_SHARE_MAX_PHOTOS ||
    !Array.isArray(parsed.files)) {
    throw new Error('Invalid letter share manifest');
  }
  if (parsed.files.length !== parsed.photoCount) {
    throw new Error('Invalid letter share manifest');
  }
  const files: LetterShareFileEntry[] = [];
  const seen: Set<string> = new Set<string>();
  let totalBytes: number = 0;
  for (const item of parsed.files) {
    if (!item || typeof item !== 'object' || Array.isArray(item)) {
      throw new Error('Invalid letter share manifest');
    }
    const entry: LetterShareFileEntry = item as LetterShareFileEntry;
    if (typeof entry.path !== 'string' || !isSafeLetterShareRelativePath(entry.path) ||
      !isNonNegativeInteger(entry.size) || entry.size > LETTER_SHARE_MAX_FILE_BYTES ||
      seen.has(entry.path)) {
      throw new Error('Invalid letter share manifest');
    }
    seen.add(entry.path);
    totalBytes += entry.size;
    if (totalBytes > LETTER_SHARE_MAX_TOTAL_BYTES) {
      throw new Error('Letter share package too large');
    }
    files.push({ path: entry.path, size: entry.size });
  }
  return {
    formatVersion: parsed.formatVersion,
    kind: parsed.kind,
    appVersion: parsed.appVersion,
    versionCode: parsed.versionCode,
    exportedAt: parsed.exportedAt,
    letterCount: parsed.letterCount,
    photoCount: parsed.photoCount,
    files: files
  };
}

/** 解析并校验分享包中的信件列表；附图路径统一为相对路径并清空首页来源 ID。 */
export function parseLetterShareLetters(raw: string): TimeLetter[] {
  const parsed: TimeLetter[] = parseLetters(raw);
  if (parsed.length === 0 || parsed.length > LETTER_SHARE_MAX_LETTERS) {
    throw new Error('Invalid letter share letters');
  }
  const letters: TimeLetter[] = [];
  for (const source of parsed) {
    const letter: TimeLetter = copyLetter(source);
    const paths: string[] = getLetterPhotoPaths(source);
    const seen: Set<string> = new Set<string>();
    for (const path of paths) {
      if (!isLetterSharePhotoPathForLetter(path, letter.id) || seen.has(path)) {
        throw new Error('Invalid letter share photo path');
      }
      seen.add(path);
    }
    applyLetterPhotoSelection(letter, paths, []);
    letters.push(letter);
  }
  return letters;
}

export function parseLetterSharePackage(manifestRaw: string, lettersRaw: string): LetterSharePackage {
  const manifest: LetterShareManifest = parseLetterShareManifest(manifestRaw);
  const letters: TimeLetter[] = parseLetterShareLetters(lettersRaw);
  validateLetterShareConsistency(manifest, letters);
  const result: LetterSharePackage = { manifest: manifest, letters: letters };
  return result;
}

/** 校验 manifest 与信件列表、附图文件引用关系一致（无缺失、无孤立文件、计数匹配）。 */
export function validateLetterShareConsistency(manifest: LetterShareManifest,
  letters: TimeLetter[]): void {
  if (manifest.letterCount !== letters.length || manifest.files.length !== manifest.photoCount) {
    throw new Error('Letter share manifest count mismatch');
  }
  const fileSet: Set<string> = new Set<string>();
  for (const file of manifest.files) {
    if (!isSafeLetterShareRelativePath(file.path) || fileSet.has(file.path)) {
      throw new Error('Invalid letter share manifest files');
    }
    fileSet.add(file.path);
  }
  const referenced: Set<string> = new Set<string>();
  for (const letter of letters) {
    for (const path of getLetterPhotoPaths(letter)) {
      if (!isLetterSharePhotoPathForLetter(path, letter.id) || !fileSet.has(path) ||
        referenced.has(path)) {
        throw new Error('Letter share photo reference mismatch');
      }
      referenced.add(path);
    }
  }
  if (referenced.size !== fileSet.size) {
    throw new Error('Letter share orphan photo file');
  }
}

export function createLetterShareManifest(appVersion: string, versionCode: number, exportedAt: number,
  letterCount: number, files: LetterShareFileEntry[]): LetterShareManifest {
  const manifest: LetterShareManifest = {
    formatVersion: LETTER_SHARE_FORMAT_VERSION,
    kind: LETTER_SHARE_KIND,
    appVersion: appVersion,
    versionCode: versionCode,
    exportedAt: exportedAt,
    letterCount: letterCount,
    photoCount: files.length,
    files: files
  };
  return parseLetterShareManifest(JSON.stringify(manifest));
}

export function buildLetterShareFileName(timestamp: number): string {
  return 'yiguang_letters_' + timestamp.toString() + LETTER_SHARE_EXTENSION;
}

/** 按信箱顺序挑出被选中的信件（用于多选分享导出）。 */
export function selectLetterShareItems(letters: TimeLetter[], selectedIds: Set<string>): TimeLetter[] {
  return letters.filter((letter: TimeLetter): boolean => selectedIds.has(letter.id));
}

/** 导入状态规则：草稿保持草稿；其余按开启时间相对当前时间归为等待中或已抵达（未读/待开启）。 */
export function prepareImportedLetter(letter: TimeLetter, now: number): TimeLetter {
  if (!Number.isFinite(now)) {
    throw new Error('Invalid letter import time');
  }
  const copy: TimeLetter = copyLetter(letter);
  copy.photoSourceIds = undefined;
  if (copy.status === 'draft') {
    copy.isRead = undefined;
    return copy;
  }
  const arrived: boolean = copy.arriveAt <= now;
  copy.status = arrived ? 'arrived' : 'waiting';
  copy.isRead = arrived ? false : undefined;
  return copy;
}

/** 合并导入信件：同 ID 跳过，不覆盖当前数据；新信件按状态规则转换后追加。 */
export function mergeImportedLetters(current: TimeLetter[], incoming: TimeLetter[],
  now: number): LetterShareMergeResult {
  const merged: TimeLetter[] = current.slice();
  const seen: Set<string> = new Set<string>();
  for (const letter of current) {
    seen.add(letter.id);
  }
  const imported: TimeLetter[] = [];
  let skipped: number = 0;
  for (const letter of incoming) {
    if (seen.has(letter.id)) {
      skipped++;
      continue;
    }
    seen.add(letter.id);
    const prepared: TimeLetter = prepareImportedLetter(letter, now);
    merged.push(prepared);
    imported.push(copyLetter(prepared));
  }
  return { letters: merged, imported: imported, skipped: skipped };
}

async function pathExists(path: string): Promise<boolean> {
  try {
    return await fileIo.access(path);
  } catch {
    return false;
  }
}

async function ensureDir(dir: string): Promise<void> {
  if (!(await pathExists(dir))) {
    await fileIo.mkdir(dir, true);
  }
}

async function ensureDirTracked(dir: string, createdDirs: string[]): Promise<void> {
  if (await pathExists(dir)) {
    return;
  }
  const slash: number = dir.lastIndexOf('/');
  if (slash > 0) {
    await ensureDirTracked(dir.substring(0, slash), createdDirs);
  }
  await fileIo.mkdir(dir);
  createdDirs.push(dir);
}

async function writeTextFile(path: string, text: string): Promise<void> {
  const slash: number = path.lastIndexOf('/');
  if (slash > 0) {
    await ensureDir(path.substring(0, slash));
  }
  const file: fileIo.File = await fileIo.open(path,
    fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.writeSync(file.fd, text);
  } finally {
    await fileIo.close(file);
  }
}

async function copyFileToPath(sourcePath: string, destPath: string): Promise<void> {
  const slash: number = destPath.lastIndexOf('/');
  if (slash > 0) {
    await ensureDir(destPath.substring(0, slash));
  }
  const src: fileIo.File = await fileIo.open(sourcePath, fileIo.OpenMode.READ_ONLY);
  try {
    await fileIo.copyFile(src.fd, destPath);
  } finally {
    await fileIo.close(src);
  }
}

async function copyFileFromUri(sourceUri: string, destPath: string): Promise<void> {
  const src: fileIo.File = await fileIo.open(sourceUri, fileIo.OpenMode.READ_ONLY);
  let dst: fileIo.File | undefined = undefined;
  try {
    dst = await fileIo.open(destPath,
      fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    await fileIo.copyFile(src.fd, dst.fd);
  } finally {
    if (dst !== undefined) {
      try {
        await fileIo.close(dst);
      } catch {
        // Ignore close errors after copy.
      }
    }
    try {
      await fileIo.close(src);
    } catch {
      // Ignore close errors after copy.
    }
  }
}

async function removePathRecursive(path: string): Promise<void> {
  if (!(await pathExists(path))) {
    return;
  }
  const info: fileIo.Stat = await fileIo.stat(path);
  if (info.isDirectory()) {
    const names: string[] = await fileIo.listFile(path);
    for (const name of names) {
      await removePathRecursive(path + '/' + name);
    }
    await fileIo.rmdir(path);
  } else {
    await fileIo.unlink(path);
  }
}

async function removePathQuietly(path: string): Promise<void> {
  try {
    await removePathRecursive(path);
  } catch {
    // Temporary path cleanup failure must not block the main flow.
  }
}

async function rollbackCreated(createdFiles: string[], createdDirs: string[]): Promise<void> {
  for (let i = createdFiles.length - 1; i >= 0; i--) {
    await removePathQuietly(createdFiles[i]);
  }
  for (let i = createdDirs.length - 1; i >= 0; i--) {
    try {
      const info: fileIo.Stat = await fileIo.stat(createdDirs[i]);
      if (info.isDirectory() && (await fileIo.listFile(createdDirs[i])).length === 0) {
        await fileIo.rmdir(createdDirs[i]);
      }
    } catch {
      // Directory removed or non-empty.
    }
  }
}

function photoExtension(path: string): string {
  const base: string = path.substring(path.lastIndexOf('/') + 1);
  const dot: number = base.lastIndexOf('.');
  if (dot <= 0 || dot === base.length - 1) {
    return '.jpg';
  }
  const ext: string = base.substring(dot + 1);
  return /^[A-Za-z0-9]{1,8}$/.test(ext) ? '.' + ext.toLowerCase() : '.jpg';
}

async function cleanupOldShareFiles(shareDir: string, keepName: string): Promise<void> {
  try {
    const names: string[] = await fileIo.listFile(shareDir);
    for (const name of names) {
      if (name !== keepName && name.startsWith('yiguang_letters_')) {
        await removePathQuietly(shareDir + '/' + name);
      }
    }
  } catch {
    // Old share file cleanup is best effort.
  }
}

async function resolveExtractedRoot(extractDir: string): Promise<string> {
  if (await pathExists(extractDir + '/' + LETTER_SHARE_MANIFEST_FILE)) {
    return extractDir;
  }
  try {
    const entries: string[] = await fileIo.listFile(extractDir);
    if (entries.length === 1) {
      const nested: string = extractDir + '/' + entries[0];
      const info: fileIo.Stat = await fileIo.stat(nested);
      if (info.isDirectory() && await pathExists(nested + '/' + LETTER_SHARE_MANIFEST_FILE)) {
        return nested;
      }
    }
  } catch {
    // Caller reports missing metadata.
  }
  return extractDir;
}

async function verifyExtractedFiles(rootDir: string, files: LetterShareFileEntry[]): Promise<void> {
  for (const file of files) {
    const fullPath: string = rootDir + '/' + file.path;
    if (!(await pathExists(fullPath))) {
      throw new Error('Missing letter share file');
    }
    const stat: fileIo.Stat = await fileIo.stat(fullPath);
    if (!stat.isFile() || stat.size !== file.size) {
      throw new Error('Letter share file size mismatch');
    }
  }
}

async function uniqueImportDestination(filesDir: string, relativePath: string): Promise<string> {
  const direct: string = filesDir + '/' + relativePath;
  if (!(await pathExists(direct))) {
    return direct;
  }
  const slash: number = direct.lastIndexOf('/');
  const base: string = direct.substring(slash + 1);
  const dot: number = base.lastIndexOf('.');
  const stem: string = dot > 0 ? base.substring(0, dot) : base;
  const ext: string = dot > 0 ? base.substring(dot) : '';
  let attempt: number = 1;
  while (true) {
    const candidate: string = direct.substring(0, slash + 1) + stem + '_' + attempt.toString() + ext;
    if (!(await pathExists(candidate))) {
      return candidate;
    }
    attempt++;
  }
}

/**
 * 选择并导入分享来的信件包：选择文件后复用 importLetterSharePackageFromUri。
 * 用户取消选择返回 undefined。
 */
export async function chooseAndImportLetterSharePackage(context: common.UIAbilityContext,
  now: number = Date.now()): Promise<LetterShareImportResult | undefined> {
  const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.fileSuffixFilters = [letterShareFileFilter(context)];
  let uris: string[] = [];
  try {
    uris = await new picker.DocumentViewPicker(context).select(options);
  } catch {
    return undefined;
  }
  if (uris.length === 0) {
    return undefined;
  }
  return importLetterSharePackageFromUri(context, uris[0], now);
}

function letterShareFileFilter(context: common.UIAbilityContext): string {
  const suffixes: string = LETTER_SHARE_EXTENSION + ',.zip';
  try {
    const desc: string = context.resourceManager.getStringSync($r('app.string.letter_share_file_type').id);
    return desc.length > 0 ? desc + '|' + suffixes : suffixes;
  } catch {
    return suffixes;
  }
}

/**
 * 把选中信件及其附图打包为临时 .yiguangletter 文件，供系统分享发送。
 * 临时文件位于应用 tempDir/letter_share/，只包含选中信件，不包含设置、账号和旅行影像库索引。
 */
export async function exportLetterSharePackage(context: common.UIAbilityContext,
  selectedLetters: TimeLetter[]): Promise<LetterShareExportResult> {
  if (!Array.isArray(selectedLetters) || selectedLetters.length === 0) {
    throw new Error('No letters to share');
  }
  if (selectedLetters.length > LETTER_SHARE_MAX_LETTERS) {
    throw new Error('Too many letters to share');
  }
  const uniqueIds: Set<string> = new Set<string>();
  for (const letter of selectedLetters) {
    if (uniqueIds.has(letter.id)) {
      throw new Error('Duplicate selected letter');
    }
    uniqueIds.add(letter.id);
  }
  const stamp: number = Date.now();
  const workspaceDir: string = context.cacheDir + '/letter_share_export_' + stamp.toString();
  const zipPath: string = context.cacheDir + '/letter_share_export_' + stamp.toString() + '.zip';
  const shareDir: string = context.tempDir + '/letter_share';
  const fileName: string = buildLetterShareFileName(stamp);
  const filePath: string = shareDir + '/' + fileName;
  try {
    await ensureDir(workspaceDir);
    await ensureDir(shareDir);
    await cleanupOldShareFiles(shareDir, fileName);
    const relToSource: Map<string, string> = new Map<string, string>();
    const exportLetters: TimeLetter[] = [];
    let totalBytes: number = 0;
    for (const source of selectedLetters) {
      const letter: TimeLetter = copyLetter(source);
      const sourcePaths: string[] = getLetterPhotoPaths(source);
      const relPaths: string[] = [];
      const dirName: string = sanitizeLetterDirName(letter.id);
      for (let i: number = 0; i < sourcePaths.length; i++) {
        const sourcePath: string = sourcePaths[i];
        if (!(await pathExists(sourcePath))) {
          throw new Error('Missing letter photo');
        }
        const stat: fileIo.Stat = await fileIo.stat(sourcePath);
        if (!stat.isFile() || stat.size > LETTER_SHARE_MAX_FILE_BYTES) {
          throw new Error('Invalid letter photo');
        }
        totalBytes += stat.size;
        if (totalBytes > LETTER_SHARE_MAX_TOTAL_BYTES) {
          throw new Error('Letter share package too large');
        }
        const rel: string = LETTER_SHARE_PHOTO_DIR + '/' + dirName + '/photo_' + i.toString() + photoExtension(sourcePath);
        relPaths.push(rel);
        relToSource.set(rel, sourcePath);
      }
      applyLetterPhotoSelection(letter, relPaths, []);
      exportLetters.push(letter);
    }
    const files: LetterShareFileEntry[] = [];
    const relPaths: string[] = Array.from(relToSource.keys()).sort();
    for (const rel of relPaths) {
      const sourcePath: string | undefined = relToSource.get(rel);
      if (sourcePath === undefined) {
        throw new Error('Missing letter share source file');
      }
      const workspacePath: string = workspaceDir + '/' + rel;
      await copyFileToPath(sourcePath, workspacePath);
      const stat: fileIo.Stat = await fileIo.stat(workspacePath);
      files.push({ path: rel, size: stat.size });
    }
    const appInfo = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    const manifest: LetterShareManifest = createLetterShareManifest(
      appInfo.versionName, appInfo.versionCode, stamp, exportLetters.length, files);
    await writeTextFile(workspaceDir + '/' + LETTER_SHARE_MANIFEST_FILE, JSON.stringify(manifest));
    await writeTextFile(workspaceDir + '/' + LETTER_SHARE_LETTERS_FILE, JSON.stringify(exportLetters));
    await zlib.compressFile(workspaceDir, zipPath, ZIP_OPTIONS);
    await copyFileToPath(zipPath, filePath);
    return { fileName: fileName, filePath: filePath, manifest: manifest };
  } finally {
    await removePathQuietly(zipPath);
    await removePathQuietly(workspaceDir);
  }
}

/**
 * 按指定 URI 导入信件分享包：校验压缩包与信件/附图，跳过重复 ID，
 * 按开启时间确定等待中/已抵达（未读待开启）/草稿，复制附图并一次写入信箱。
 * 供文件选择器与系统「打开方式」直接传入 URI 复用。
 */
export async function importLetterSharePackageFromUri(context: common.UIAbilityContext, uri: string,
  now: number = Date.now()): Promise<LetterShareImportResult> {
  const stamp: number = Date.now();
  const workspaceDir: string = context.cacheDir + '/letter_share_import_' + stamp.toString();
  const zipPath: string = workspaceDir + '/package.zip';
  const extractDir: string = workspaceDir + '/extracted';
  try {
    await ensureDir(workspaceDir);
    await ensureDir(extractDir);
    await copyFileFromUri(uri, zipPath);
    await zlib.decompressFile(zipPath, extractDir);
    const rootDir: string = await resolveExtractedRoot(extractDir);
    const manifestPath: string = rootDir + '/' + LETTER_SHARE_MANIFEST_FILE;
    const lettersPath: string = rootDir + '/' + LETTER_SHARE_LETTERS_FILE;
    if (!(await pathExists(manifestPath)) || !(await pathExists(lettersPath))) {
      throw new Error('Missing letter share metadata');
    }
    const pkg: LetterSharePackage = parseLetterSharePackage(
      fileIo.readTextSync(manifestPath), fileIo.readTextSync(lettersPath));
    await verifyExtractedFiles(rootDir, pkg.manifest.files);
    const current: TimeLetter[] = await loadLetters(context);
    const seen: Set<string> = new Set<string>();
    for (const letter of current) {
      seen.add(letter.id);
    }
    let skipped: number = 0;
    const fresh: TimeLetter[] = [];
    for (const letter of pkg.letters) {
      if (seen.has(letter.id)) {
        skipped++;
        continue;
      }
      seen.add(letter.id);
      fresh.push(letter);
    }
    const createdFiles: string[] = [];
    const createdDirs: string[] = [];
    try {
      const remapped: TimeLetter[] = [];
      for (const letter of fresh) {
        const copy: TimeLetter = copyLetter(letter);
        const relPaths: string[] = getLetterPhotoPaths(letter);
        const absPaths: string[] = [];
        for (const rel of relPaths) {
          const sourcePath: string = rootDir + '/' + rel;
          const destPath: string = await uniqueImportDestination(context.filesDir, rel);
          const slash: number = destPath.lastIndexOf('/');
          if (slash > 0) {
            await ensureDirTracked(destPath.substring(0, slash), createdDirs);
          }
          createdFiles.push(destPath);
          await copyFileToPath(sourcePath, destPath);
          absPaths.push(destPath);
        }
        applyLetterPhotoSelection(copy, absPaths, []);
        remapped.push(copy);
      }
      if (remapped.length === 0) {
        return {
          letters: current, imported: [], skipped: skipped,
          waitingCount: 0, arrivedCount: 0, draftCount: 0, photoCount: 0
        };
      }
      const merged = mergeImportedLetters(current, remapped, now);
      if (merged.imported.length > 0) {
        const saved: TimeLetter[] | undefined = await saveLettersSnapshot(context, merged.letters);
        if (saved === undefined) {
          throw new Error('Failed to save imported letters');
        }
        let waitingCount: number = 0;
        let arrivedCount: number = 0;
        let draftCount: number = 0;
        let photoCount: number = 0;
        for (const letter of merged.imported) {
          if (letter.status === 'waiting') {
            waitingCount++;
          } else if (letter.status === 'arrived') {
            arrivedCount++;
          } else {
            draftCount++;
          }
          photoCount += getLetterPhotoPaths(letter).length;
        }
        return {
          letters: saved, imported: merged.imported, skipped: skipped,
          waitingCount: waitingCount, arrivedCount: arrivedCount, draftCount: draftCount,
          photoCount: photoCount
        };
      }
      return {
        letters: current, imported: [], skipped: skipped + merged.skipped,
        waitingCount: 0, arrivedCount: 0, draftCount: 0, photoCount: 0
      };
    } catch (err) {
      await rollbackCreated(createdFiles, createdDirs);
      throw new Error('Letter share import failed');
    }
  } finally {
    await removePathQuietly(workspaceDir);
  }
}
