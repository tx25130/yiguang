import { bundleManager, common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { zlib } from '@kit.BasicServicesKit';
import { fileIo, picker } from '@kit.CoreFileKit';
import {
  TimeLetter, applyLetterPhotoSelection, copyLetter, getLetterPhotoPaths, getLetterPhotoSourceIds,
  loadLetters, parseLetters, saveLettersSnapshot
} from './TimeLetter';
import { TravelPhoto, loadPhotos, parsePhotoIndex } from './TravelLibrary';
import { loadLettersWithPhotoMigration, sanitizeLetterDirName } from './LetterPhotoStore';
import { KEY_MAILBOX_NAME } from './MailboxName';
import { KEY_PREVIEW_LONG_TAKE } from './PreviewBackdrop';
import { KEY_AGENT_REMINDER_ENABLED } from './AgentReminder';
import { KEY_COLLECTION_DEFAULT_TAB, normalizeCollectionDefaultTab } from './CollectionDefault';

const PREF_NAME: string = 'my_app_settings';
const KEY_TIME_LETTERS: string = 'time_letters';
const KEY_TRAVEL_LIBRARY_INDEX: string = 'travelLibraryIndex';

const KEY_THEME_MODE: string = 'themeMode';
const KEY_SHOW_DISCOVER_TAB: string = 'showDiscoverTab';
const KEY_DEFAULT_TITLE: string = 'defaultTitle';
const KEY_PREVIEW_BACKDROP: string = 'previewBackdrop';
const KEY_BOTTOM_BAR_MATERIAL: string = 'bottomBarMaterialLevel';
const KEY_IMMERSIVE_STYLE: string = 'immersiveStyle';
const KEY_SHEET_STYLE: string = 'sheetMaterialStyle';
const KEY_CONFIRM_DIALOG_STYLE: string = 'confirmDialogMaterialStyle';
const KEY_HERO_SWITCH_ANIMATION: string = 'heroSwitchAnimation';
const KEY_FIRST_LAUNCH_GUIDE: string = 'firstLaunchGuideShown';
const KEY_HOME_IMPORT_SHARE_HINT: string = 'homeImportShareHintShown';
const KEY_MAILBOX_REVEAL_SEEN: string = 'mailboxRevealSeen';
const KEY_WRITE_FAB_LEFT: string = 'mailboxWriteFabLeft';
const KEY_WRITE_FAB_BOTTOM: string = 'mailboxWriteFabBottom';

export const BACKUP_FORMAT_VERSION: number = 1;
export const BACKUP_EXTENSION: string = '.yiguangbackup';
export const BACKUP_MANIFEST_FILE: string = 'manifest.json';
export const BACKUP_PREFERENCES_FILE: string = 'preferences.json';
export const BACKUP_TRAVEL_DIR: string = 'travel_photos';
export const BACKUP_LETTER_DIR: string = 'letter_photos';

export type BackupPhase = 'preparing' | 'compressing' | 'saving' | 'reading' | 'verifying' | 'restoring';
export type BackupProgressCallback = (phase: BackupPhase) => void;

export interface BackupFileEntry {
  path: string;
  size: number;
}

/** 备份内容范围：导出时由用户勾选；恢复时设置覆盖，信件与影像库按范围增量补入。 */
export interface BackupScope {
  settings: boolean;
  letters: boolean;
  letterPhotos: boolean;
  travelLibrary: boolean;
}

export interface BackupManifest {
  formatVersion: number;
  appVersion: string;
  versionCode: number;
  exportedAt: number;
  letterCount: number;
  travelPhotoCount: number;
  letterPhotoCount: number;
  included: BackupScope;
  files: BackupFileEntry[];
}

/** 默认全量备份（兼容未包含 included 字段的旧 v1 备份包）。 */
export function allBackupScope(): BackupScope {
  return { settings: true, letters: true, letterPhotos: true, travelLibrary: true };
}

/** 规范化导出范围：未选信件时忽略信件附图。 */
export function normalizeBackupScope(scope: BackupScope): BackupScope {
  const letters: boolean = scope.letters === true;
  return {
    settings: scope.settings === true,
    letters: letters,
    letterPhotos: letters && scope.letterPhotos === true,
    travelLibrary: scope.travelLibrary === true
  };
}

/** 构造恢复确认弹窗的备份内容摘要（旧备份缺省范围按全量处理）。 */
export function describeBackupScope(context: common.UIAbilityContext, manifest: BackupManifest): string {
  const parts: string[] = [];
  try {
    if (manifest.included.settings) {
      parts.push(context.resourceManager.getStringSync($r('app.string.backup_item_settings').id));
    }
    if (manifest.included.letters) {
      if (manifest.included.letterPhotos) {
        parts.push(context.resourceManager.getStringSync(
          $r('app.string.backup_scope_letters_with_photos_count').id,
          manifest.letterCount, manifest.letterPhotoCount));
      } else {
        parts.push(context.resourceManager.getStringSync(
          $r('app.string.backup_scope_letters_count').id, manifest.letterCount));
      }
    }
    if (manifest.included.travelLibrary) {
      parts.push(context.resourceManager.getStringSync(
        $r('app.string.backup_scope_travel_library_count').id, manifest.travelPhotoCount));
    }
    const separator: string = context.resourceManager.getStringSync(
      $r('app.string.backup_scope_separator').id);
    return parts.join(separator);
  } catch {
    return parts.join('、');
  }
}

/** 备份进度文案（导出页与设置恢复共用）。 */
export function backupPhaseLabel(phase: BackupPhase): Resource {
  if (phase === 'compressing') {
    return $r('app.string.backup_phase_compressing');
  }
  if (phase === 'saving') {
    return $r('app.string.backup_phase_saving');
  }
  if (phase === 'reading') {
    return $r('app.string.backup_phase_reading');
  }
  if (phase === 'verifying') {
    return $r('app.string.backup_phase_verifying');
  }
  if (phase === 'restoring') {
    return $r('app.string.backup_phase_restoring');
  }
  return $r('app.string.backup_phase_preparing');
}

export interface BackupSettings {
  themeMode?: string;
  showDiscoverTab?: boolean;
  defaultTitle?: string;
  previewBackdrop?: string;
  previewLongTake?: boolean;
  bottomBarMaterialLevel?: string;
  immersiveStyle?: string;
  sheetMaterialStyle?: string;
  confirmDialogMaterialStyle?: string;
  heroSwitchAnimation?: string;
  firstLaunchGuideShown?: boolean;
  homeImportShareHintShown?: boolean;
  mailboxRevealSeen?: string;
  mailboxWriteFabLeft?: number;
  mailboxWriteFabBottom?: number;
  mailboxName?: string;
  agentReminderEnabled?: boolean;
  collectionDefaultTab?: string;
}

export interface BackupPreferences {
  settings: BackupSettings;
  letters: TimeLetter[];
  travelPhotos: TravelPhoto[];
}

export interface BackupExportSummary {
  fileName: string;
  saved: boolean;
  manifest: BackupManifest;
}

export interface BackupRestoreSession {
  workspaceDir: string;
  extractedDir: string;
  manifest: BackupManifest;
  preferences: BackupPreferences;
}

let pendingRestoreSession: BackupRestoreSession | undefined = undefined;

/** 保存从文件选择器校验通过的恢复会话，供「恢复本地备份」选项页读取。 */
export function setPendingBackupRestoreSession(session: BackupRestoreSession): void {
  pendingRestoreSession = session;
}

export function getPendingBackupRestoreSession(): BackupRestoreSession | undefined {
  return pendingRestoreSession;
}

export function clearPendingBackupRestoreSession(): void {
  pendingRestoreSession = undefined;
}

/** 按备份可用范围与用户勾选生成实际恢复范围：未包含的类别不可恢复，附图依赖信件。 */
export function buildRestoreScope(available: BackupScope, includeSettings: boolean,
  includeLetters: boolean, includeTravelLibrary: boolean): BackupScope {
  const letters: boolean = available.letters && includeLetters;
  return {
    settings: available.settings && includeSettings,
    letters: letters,
    letterPhotos: letters && available.letterPhotos,
    travelLibrary: available.travelLibrary && includeTravelLibrary
  };
}

interface RestorePrefSnapshot {
  settings: BackupSettings;
  lettersRaw?: string;
  travelIndexRaw?: string;
}

interface BackupPreferencesRaw {
  settings?: BackupSettings;
  letters?: TimeLetter[];
  travelPhotos?: TravelPhoto[];
}

const ZIP_OPTIONS: zlib.Options = {
  level: zlib.CompressLevel.COMPRESS_LEVEL_DEFAULT_COMPRESSION,
  memLevel: zlib.MemLevel.MEM_LEVEL_DEFAULT,
  strategy: zlib.CompressStrategy.COMPRESS_STRATEGY_DEFAULT_STRATEGY,
  keepTopLevelFolder: false
};

function isNonNegativeInteger(value: number): boolean {
  return typeof value === 'number' && Number.isFinite(value) && Math.floor(value) === value && value >= 0;
}

/** 备份内相对路径安全校验：不允许绝对路径、反斜杠、空段、. 或 ..。 */
export function isSafeBackupRelativePath(path: string): boolean {
  if (typeof path !== 'string' || path.length === 0 || path.length > 512 || path.startsWith('/') ||
    path.endsWith('/') || path.indexOf('\\') >= 0) {
    return false;
  }
  const segments: string[] = path.split('/');
  for (const segment of segments) {
    if (segment.length === 0 || segment === '.' || segment === '..') {
      return false;
    }
  }
  return true;
}

function isBackupFilePath(path: string): boolean {
  if (!isSafeBackupRelativePath(path)) {
    return false;
  }
  return path.startsWith(BACKUP_TRAVEL_DIR + '/') || path.startsWith(BACKUP_LETTER_DIR + '/');
}

function safeFileName(path: string): string {
  const slash: number = path.lastIndexOf('/');
  const name: string = slash >= 0 ? path.substring(slash + 1) : path;
  if (name.length === 0 || name === '.' || name === '..' || name.indexOf('\\') >= 0) {
    throw new Error('Invalid backup source file name');
  }
  return name;
}

function normalizeSettings(raw: BackupSettings): BackupSettings {
  const settings: BackupSettings = {};
  if (raw.themeMode !== undefined) settings.themeMode = raw.themeMode;
  if (raw.showDiscoverTab !== undefined) settings.showDiscoverTab = raw.showDiscoverTab;
  if (raw.defaultTitle !== undefined) settings.defaultTitle = raw.defaultTitle;
  if (raw.previewBackdrop !== undefined) settings.previewBackdrop = raw.previewBackdrop;
  if (raw.previewLongTake !== undefined) settings.previewLongTake = raw.previewLongTake;
  if (raw.bottomBarMaterialLevel !== undefined) settings.bottomBarMaterialLevel = raw.bottomBarMaterialLevel;
  if (raw.immersiveStyle !== undefined) settings.immersiveStyle = raw.immersiveStyle;
  if (raw.sheetMaterialStyle !== undefined) settings.sheetMaterialStyle = raw.sheetMaterialStyle;
  if (raw.confirmDialogMaterialStyle !== undefined) {
    settings.confirmDialogMaterialStyle = raw.confirmDialogMaterialStyle;
  }
  if (raw.heroSwitchAnimation !== undefined) settings.heroSwitchAnimation = raw.heroSwitchAnimation;
  if (raw.firstLaunchGuideShown !== undefined) settings.firstLaunchGuideShown = raw.firstLaunchGuideShown;
  if (raw.homeImportShareHintShown !== undefined) settings.homeImportShareHintShown = raw.homeImportShareHintShown;
  if (raw.mailboxRevealSeen !== undefined) settings.mailboxRevealSeen = raw.mailboxRevealSeen;
  if (raw.mailboxWriteFabLeft !== undefined) settings.mailboxWriteFabLeft = raw.mailboxWriteFabLeft;
  if (raw.mailboxWriteFabBottom !== undefined) settings.mailboxWriteFabBottom = raw.mailboxWriteFabBottom;
  if (raw.mailboxName !== undefined) settings.mailboxName = raw.mailboxName;
  if (raw.agentReminderEnabled !== undefined) settings.agentReminderEnabled = raw.agentReminderEnabled;
  if (raw.collectionDefaultTab !== undefined) {
    settings.collectionDefaultTab = normalizeCollectionDefaultTab(raw.collectionDefaultTab);
  }
  return settings;
}

function validateSettings(settings: BackupSettings): BackupSettings {
  if (typeof settings !== 'object' || settings === null || Array.isArray(settings)) {
    throw new Error('Invalid backup settings');
  }
  if (settings.themeMode !== undefined && typeof settings.themeMode !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.showDiscoverTab !== undefined && typeof settings.showDiscoverTab !== 'boolean') {
    throw new Error('Invalid backup settings');
  }
  if (settings.defaultTitle !== undefined && typeof settings.defaultTitle !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.previewBackdrop !== undefined && typeof settings.previewBackdrop !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.previewLongTake !== undefined && typeof settings.previewLongTake !== 'boolean') {
    throw new Error('Invalid backup settings');
  }
  if (settings.bottomBarMaterialLevel !== undefined && typeof settings.bottomBarMaterialLevel !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.immersiveStyle !== undefined && typeof settings.immersiveStyle !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.sheetMaterialStyle !== undefined && typeof settings.sheetMaterialStyle !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.confirmDialogMaterialStyle !== undefined &&
    typeof settings.confirmDialogMaterialStyle !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.heroSwitchAnimation !== undefined && typeof settings.heroSwitchAnimation !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.firstLaunchGuideShown !== undefined && typeof settings.firstLaunchGuideShown !== 'boolean') {
    throw new Error('Invalid backup settings');
  }
  if (settings.homeImportShareHintShown !== undefined &&
    typeof settings.homeImportShareHintShown !== 'boolean') {
    throw new Error('Invalid backup settings');
  }
  if (settings.mailboxRevealSeen !== undefined && typeof settings.mailboxRevealSeen !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.mailboxWriteFabLeft !== undefined &&
    (typeof settings.mailboxWriteFabLeft !== 'number' || !Number.isFinite(settings.mailboxWriteFabLeft) ||
      settings.mailboxWriteFabLeft < 0)) {
    throw new Error('Invalid backup settings');
  }
  if (settings.mailboxWriteFabBottom !== undefined &&
    (typeof settings.mailboxWriteFabBottom !== 'number' || !Number.isFinite(settings.mailboxWriteFabBottom) ||
      settings.mailboxWriteFabBottom < 0)) {
    throw new Error('Invalid backup settings');
  }
  if (settings.mailboxName !== undefined && typeof settings.mailboxName !== 'string') {
    throw new Error('Invalid backup settings');
  }
  if (settings.agentReminderEnabled !== undefined && typeof settings.agentReminderEnabled !== 'boolean') {
    throw new Error('Invalid backup settings');
  }
  if (settings.collectionDefaultTab !== undefined && typeof settings.collectionDefaultTab !== 'string') {
    throw new Error('Invalid backup settings');
  }
  return normalizeSettings(settings);
}

export function parseBackupManifest(raw: string): BackupManifest {
  let parsed: BackupManifest;
  try {
    parsed = JSON.parse(raw) as BackupManifest;
  } catch {
    throw new Error('Invalid backup manifest');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed)) {
    throw new Error('Invalid backup manifest');
  }
  if (parsed.formatVersion !== BACKUP_FORMAT_VERSION) {
    throw new Error('Unsupported backup format');
  }
  if (typeof parsed.appVersion !== 'string' || parsed.appVersion.length === 0 ||
    typeof parsed.versionCode !== 'number' || !Number.isFinite(parsed.versionCode) ||
    typeof parsed.exportedAt !== 'number' || !Number.isFinite(parsed.exportedAt) || parsed.exportedAt <= 0 ||
    !isNonNegativeInteger(parsed.letterCount) || !isNonNegativeInteger(parsed.travelPhotoCount) ||
    !isNonNegativeInteger(parsed.letterPhotoCount) || !Array.isArray(parsed.files)) {
    throw new Error('Invalid backup manifest');
  }
  let included: BackupScope;
  const rawIncluded: BackupScope | undefined = parsed.included;
  if (rawIncluded === undefined) {
    included = allBackupScope();
  } else {
    if (typeof rawIncluded !== 'object' || rawIncluded === null || Array.isArray(rawIncluded)) {
      throw new Error('Invalid backup manifest scope');
    }
    if (typeof rawIncluded.settings !== 'boolean' || typeof rawIncluded.letters !== 'boolean' ||
      typeof rawIncluded.letterPhotos !== 'boolean' || typeof rawIncluded.travelLibrary !== 'boolean' ||
      (rawIncluded.letterPhotos && !rawIncluded.letters)) {
      throw new Error('Invalid backup manifest scope');
    }
    included = {
      settings: rawIncluded.settings,
      letters: rawIncluded.letters,
      letterPhotos: rawIncluded.letterPhotos,
      travelLibrary: rawIncluded.travelLibrary
    };
  }
  const files: BackupFileEntry[] = [];
  const seen: Set<string> = new Set<string>();
  for (const item of parsed.files) {
    if (!item || typeof item !== 'object') {
      throw new Error('Invalid backup manifest');
    }
    const entry: BackupFileEntry = item as BackupFileEntry;
    if (typeof entry.path !== 'string' || !isBackupFilePath(entry.path) ||
      typeof entry.size !== 'number' || !Number.isFinite(entry.size) || entry.size < 0 ||
      Math.floor(entry.size) !== entry.size || seen.has(entry.path)) {
      throw new Error('Invalid backup manifest');
    }
    seen.add(entry.path);
    files.push({ path: entry.path, size: entry.size });
  }
  return {
    formatVersion: parsed.formatVersion,
    appVersion: parsed.appVersion,
    versionCode: parsed.versionCode,
    exportedAt: parsed.exportedAt,
    letterCount: parsed.letterCount,
    travelPhotoCount: parsed.travelPhotoCount,
    letterPhotoCount: parsed.letterPhotoCount,
    included: included,
    files: files
  };
}

export function parseBackupPreferences(raw: string): BackupPreferences {
  let parsed: BackupPreferencesRaw;
  try {
    parsed = JSON.parse(raw) as BackupPreferencesRaw;
  } catch {
    throw new Error('Invalid backup preferences');
  }
  if (!parsed || typeof parsed !== 'object' || Array.isArray(parsed) ||
    !parsed.settings || typeof parsed.settings !== 'object' || Array.isArray(parsed.settings) ||
    !Array.isArray(parsed.letters) || !Array.isArray(parsed.travelPhotos)) {
    throw new Error('Invalid backup preferences');
  }
  const settings: BackupSettings = validateSettings(parsed.settings);
  const letters: TimeLetter[] = parseLetters(JSON.stringify(parsed.letters));
  for (const letter of letters) {
    const expectedPrefix: string = BACKUP_LETTER_DIR + '/' + sanitizeLetterDirName(letter.id) + '/';
    for (const path of getLetterPhotoPaths(letter)) {
      if (!isBackupFilePath(path) || !path.startsWith(BACKUP_LETTER_DIR + '/') ||
        !path.startsWith(expectedPrefix)) {
        throw new Error('Invalid backup letter photo path');
      }
    }
  }
  const travelPhotos: TravelPhoto[] = parsePhotoIndex(JSON.stringify(parsed.travelPhotos));
  for (const photo of travelPhotos) {
    if (!isBackupFilePath(photo.path) || !photo.path.startsWith(BACKUP_TRAVEL_DIR + '/')) {
      throw new Error('Invalid backup travel photo path');
    }
  }
  return { settings: settings, letters: letters, travelPhotos: travelPhotos };
}

/** 校验 manifest 与 preferences、文件清单引用关系一致。 */
export function validateBackupConsistency(manifest: BackupManifest, prefs: BackupPreferences): void {
  const fileSet: Set<string> = new Set<string>();
  let travelFileCount: number = 0;
  let letterFileCount: number = 0;
  for (const file of manifest.files) {
    if (!isBackupFilePath(file.path) || fileSet.has(file.path)) {
      throw new Error('Invalid backup manifest files');
    }
    fileSet.add(file.path);
    if (file.path.startsWith(BACKUP_TRAVEL_DIR + '/')) {
      travelFileCount++;
    } else if (file.path.startsWith(BACKUP_LETTER_DIR + '/')) {
      letterFileCount++;
    } else {
      throw new Error('Invalid backup manifest files');
    }
  }
  if (manifest.letterCount !== prefs.letters.length ||
    manifest.travelPhotoCount !== prefs.travelPhotos.length ||
    manifest.travelPhotoCount !== travelFileCount ||
    manifest.letterPhotoCount !== letterFileCount) {
    throw new Error('Backup manifest count mismatch');
  }
  const included: BackupScope = manifest.included;
  if (!included.letters && (letterFileCount !== 0 || manifest.letterPhotoCount !== 0)) {
    throw new Error('Backup manifest scope mismatch');
  }
  if (included.letters && !included.letterPhotos) {
    if (letterFileCount !== 0 || manifest.letterPhotoCount !== 0) {
      throw new Error('Backup manifest scope mismatch');
    }
    for (const letter of prefs.letters) {
      if (getLetterPhotoPaths(letter).length > 0) {
        throw new Error('Backup manifest scope mismatch');
      }
    }
  }
  if (!included.travelLibrary && (travelFileCount !== 0 || prefs.travelPhotos.length !== 0)) {
    throw new Error('Backup manifest scope mismatch');
  }
  if (included.travelLibrary) {
    for (const photo of prefs.travelPhotos) {
      if (!fileSet.has(photo.path)) {
        throw new Error('Missing backup travel photo file');
      }
    }
  }
  if (included.letterPhotos) {
    for (const letter of prefs.letters) {
      for (const path of getLetterPhotoPaths(letter)) {
        if (!fileSet.has(path)) {
          throw new Error('Missing backup letter photo file');
        }
      }
    }
  }
}

/** 恢复时把备份内的相对路径映射到当前应用 filesDir 下的绝对路径。 */
export function remapBackupPreferencesForRestore(prefs: BackupPreferences, filesDir: string): BackupPreferences {
  const travelPhotos: TravelPhoto[] = prefs.travelPhotos.map((photo: TravelPhoto): TravelPhoto => {
    if (!isBackupFilePath(photo.path)) {
      throw new Error('Invalid backup travel photo path');
    }
    return copyTravelPhotoRecord(photo, filesDir + '/' + photo.path);
  });
  const letters: TimeLetter[] = prefs.letters.map((letter: TimeLetter): TimeLetter => {
    const copy: TimeLetter = copyLetter(letter);
    const relPaths: string[] = getLetterPhotoPaths(letter);
    const absPaths: string[] = [];
    for (const rel of relPaths) {
      const expectedPrefix: string = BACKUP_LETTER_DIR + '/' + sanitizeLetterDirName(letter.id) + '/';
      if (!isBackupFilePath(rel) || !rel.startsWith(expectedPrefix)) {
        throw new Error('Invalid backup letter photo path');
      }
      absPaths.push(filesDir + '/' + rel);
    }
    applyLetterPhotoSelection(copy, absPaths, getLetterPhotoSourceIds(letter));
    return copy;
  });
  return { settings: normalizeSettings(prefs.settings), letters: letters, travelPhotos: travelPhotos };
}

/** 增量恢复信件：保留当前已有信件（同 ID 以当前为准），仅补入备份中当前不存在的信件。 */
export function mergeLettersIncremental(current: TimeLetter[], incoming: TimeLetter[]): TimeLetter[] {
  const merged: TimeLetter[] = current.slice();
  const seen: Set<string> = new Set<string>();
  for (const letter of current) {
    seen.add(letter.id);
  }
  for (const letter of incoming) {
    if (seen.has(letter.id)) {
      continue;
    }
    seen.add(letter.id);
    merged.push(copyLetter(letter));
  }
  return merged;
}

function copyTravelPhotoRecord(photo: TravelPhoto, path: string = photo.path): TravelPhoto {
  const copy: TravelPhoto = {
    id: photo.id,
    path: path,
    takenDate: photo.takenDate,
    place: photo.place,
    theme: photo.theme
  };
  if (photo.hash !== undefined) copy.hash = photo.hash;
  if (photo.sourceUri !== undefined) copy.sourceUri = photo.sourceUri;
  if (photo.importTarget !== undefined) {
    copy.importTarget = {
      dimension: photo.importTarget.dimension,
      name: photo.importTarget.name,
      basisId: photo.importTarget.basisId
    };
  }
  return copy;
}

/** 增量恢复影像库索引：保留当前已有照片（同 ID 以当前为准），仅补入备份中当前不存在的照片。 */
export function mergeTravelPhotosIncremental(current: TravelPhoto[], incoming: TravelPhoto[]): TravelPhoto[] {
  const merged: TravelPhoto[] = current.slice();
  const seen: Set<string> = new Set<string>();
  for (const photo of current) {
    seen.add(photo.id);
  }
  for (const photo of incoming) {
    if (seen.has(photo.id)) {
      continue;
    }
    seen.add(photo.id);
    merged.push(copyTravelPhotoRecord(photo));
  }
  return merged;
}

export function buildBackupFileName(now: Date): string {
  const year: string = now.getFullYear().toString().padStart(4, '0');
  const month: string = (now.getMonth() + 1).toString().padStart(2, '0');
  const day: string = now.getDate().toString().padStart(2, '0');
  const hour: string = now.getHours().toString().padStart(2, '0');
  const minute: string = now.getMinutes().toString().padStart(2, '0');
  const second: string = now.getSeconds().toString().padStart(2, '0');
  return 'yiguang_backup_' + year + month + day + '_' + hour + minute + second + BACKUP_EXTENSION;
}

function readStringValue(pref: preferences.Preferences, key: string): string | undefined {
  try {
    if (!pref.hasSync(key)) {
      return undefined;
    }
    const value: preferences.ValueType = pref.getSync(key, '');
    return typeof value === 'string' ? value : undefined;
  } catch {
    return undefined;
  }
}

function readBooleanValue(pref: preferences.Preferences, key: string): boolean | undefined {
  try {
    if (!pref.hasSync(key)) {
      return undefined;
    }
    const value: preferences.ValueType = pref.getSync(key, false);
    return typeof value === 'boolean' ? value : undefined;
  } catch {
    return undefined;
  }
}

function readNumberValue(pref: preferences.Preferences, key: string): number | undefined {
  try {
    if (!pref.hasSync(key)) {
      return undefined;
    }
    const value: preferences.ValueType = pref.getSync(key, 0);
    return typeof value === 'number' && Number.isFinite(value) ? value : undefined;
  } catch {
    return undefined;
  }
}

function readBackupSettings(pref: preferences.Preferences): BackupSettings {
  const settings: BackupSettings = {};
  const themeMode: string | undefined = readStringValue(pref, KEY_THEME_MODE);
  if (themeMode !== undefined) settings.themeMode = themeMode;
  const showDiscoverTab: boolean | undefined = readBooleanValue(pref, KEY_SHOW_DISCOVER_TAB);
  if (showDiscoverTab !== undefined) settings.showDiscoverTab = showDiscoverTab;
  const defaultTitle: string | undefined = readStringValue(pref, KEY_DEFAULT_TITLE);
  if (defaultTitle !== undefined) settings.defaultTitle = defaultTitle;
  const previewBackdrop: string | undefined = readStringValue(pref, KEY_PREVIEW_BACKDROP);
  if (previewBackdrop !== undefined) settings.previewBackdrop = previewBackdrop;
  const previewLongTake: boolean | undefined = readBooleanValue(pref, KEY_PREVIEW_LONG_TAKE);
  if (previewLongTake !== undefined) settings.previewLongTake = previewLongTake;
  const bottomBarMaterial: string | undefined = readStringValue(pref, KEY_BOTTOM_BAR_MATERIAL);
  if (bottomBarMaterial !== undefined) settings.bottomBarMaterialLevel = bottomBarMaterial;
  const immersiveStyle: string | undefined = readStringValue(pref, KEY_IMMERSIVE_STYLE);
  if (immersiveStyle !== undefined) settings.immersiveStyle = immersiveStyle;
  const sheetMaterialStyle: string | undefined = readStringValue(pref, KEY_SHEET_STYLE);
  if (sheetMaterialStyle !== undefined) settings.sheetMaterialStyle = sheetMaterialStyle;
  const confirmDialogMaterialStyle: string | undefined = readStringValue(pref, KEY_CONFIRM_DIALOG_STYLE);
  if (confirmDialogMaterialStyle !== undefined) settings.confirmDialogMaterialStyle = confirmDialogMaterialStyle;
  const heroSwitchAnimation: string | undefined = readStringValue(pref, KEY_HERO_SWITCH_ANIMATION);
  if (heroSwitchAnimation !== undefined) settings.heroSwitchAnimation = heroSwitchAnimation;
  const firstLaunchGuideShown: boolean | undefined = readBooleanValue(pref, KEY_FIRST_LAUNCH_GUIDE);
  if (firstLaunchGuideShown !== undefined) settings.firstLaunchGuideShown = firstLaunchGuideShown;
  const homeImportShareHintShown: boolean | undefined = readBooleanValue(pref, KEY_HOME_IMPORT_SHARE_HINT);
  if (homeImportShareHintShown !== undefined) settings.homeImportShareHintShown = homeImportShareHintShown;
  const mailboxRevealSeen: string | undefined = readStringValue(pref, KEY_MAILBOX_REVEAL_SEEN);
  if (mailboxRevealSeen !== undefined) settings.mailboxRevealSeen = mailboxRevealSeen;
  const writeFabLeft: number | undefined = readNumberValue(pref, KEY_WRITE_FAB_LEFT);
  if (writeFabLeft !== undefined && writeFabLeft >= 0) settings.mailboxWriteFabLeft = writeFabLeft;
  const writeFabBottom: number | undefined = readNumberValue(pref, KEY_WRITE_FAB_BOTTOM);
  if (writeFabBottom !== undefined && writeFabBottom >= 0) settings.mailboxWriteFabBottom = writeFabBottom;
  const mailboxName: string | undefined = readStringValue(pref, KEY_MAILBOX_NAME);
  if (mailboxName !== undefined) settings.mailboxName = mailboxName;
  const agentReminderEnabled: boolean | undefined = readBooleanValue(pref, KEY_AGENT_REMINDER_ENABLED);
  if (agentReminderEnabled !== undefined) settings.agentReminderEnabled = agentReminderEnabled;
  const collectionDefaultTab: string | undefined = readStringValue(pref, KEY_COLLECTION_DEFAULT_TAB);
  if (collectionDefaultTab !== undefined) settings.collectionDefaultTab = collectionDefaultTab;
  return settings;
}

function writeOptionalString(pref: preferences.Preferences, key: string, value?: string): void {
  if (value === undefined) {
    pref.deleteSync(key);
  } else {
    pref.putSync(key, value);
  }
}

function writeOptionalBoolean(pref: preferences.Preferences, key: string, value?: boolean): void {
  if (value === undefined) {
    pref.deleteSync(key);
  } else {
    pref.putSync(key, value);
  }
}

function writeOptionalNumber(pref: preferences.Preferences, key: string, value?: number): void {
  if (value === undefined) {
    pref.deleteSync(key);
  } else {
    pref.putSync(key, value);
  }
}

function writeBackupSettings(pref: preferences.Preferences, settings: BackupSettings): void {
  writeOptionalString(pref, KEY_THEME_MODE, settings.themeMode);
  writeOptionalBoolean(pref, KEY_SHOW_DISCOVER_TAB, settings.showDiscoverTab);
  writeOptionalString(pref, KEY_DEFAULT_TITLE, settings.defaultTitle);
  writeOptionalString(pref, KEY_PREVIEW_BACKDROP, settings.previewBackdrop);
  writeOptionalBoolean(pref, KEY_PREVIEW_LONG_TAKE, settings.previewLongTake);
  writeOptionalString(pref, KEY_BOTTOM_BAR_MATERIAL, settings.bottomBarMaterialLevel);
  writeOptionalString(pref, KEY_IMMERSIVE_STYLE, settings.immersiveStyle);
  writeOptionalString(pref, KEY_SHEET_STYLE, settings.sheetMaterialStyle);
  writeOptionalString(pref, KEY_CONFIRM_DIALOG_STYLE, settings.confirmDialogMaterialStyle);
  writeOptionalString(pref, KEY_HERO_SWITCH_ANIMATION, settings.heroSwitchAnimation);
  writeOptionalBoolean(pref, KEY_FIRST_LAUNCH_GUIDE, settings.firstLaunchGuideShown);
  writeOptionalBoolean(pref, KEY_HOME_IMPORT_SHARE_HINT, settings.homeImportShareHintShown);
  writeOptionalString(pref, KEY_MAILBOX_REVEAL_SEEN, settings.mailboxRevealSeen);
  writeOptionalNumber(pref, KEY_WRITE_FAB_LEFT, settings.mailboxWriteFabLeft);
  writeOptionalNumber(pref, KEY_WRITE_FAB_BOTTOM, settings.mailboxWriteFabBottom);
  writeOptionalString(pref, KEY_MAILBOX_NAME, settings.mailboxName);
  writeOptionalBoolean(pref, KEY_AGENT_REMINDER_ENABLED, settings.agentReminderEnabled);
  writeOptionalString(pref, KEY_COLLECTION_DEFAULT_TAB, settings.collectionDefaultTab);
}

function capturePrefSnapshot(pref: preferences.Preferences): RestorePrefSnapshot {
  let lettersRaw: string | undefined = undefined;
  let travelIndexRaw: string | undefined = undefined;
  try {
    const rawLetters: preferences.ValueType = pref.getSync(KEY_TIME_LETTERS, '');
    if (typeof rawLetters === 'string') lettersRaw = rawLetters;
  } catch {
    lettersRaw = undefined;
  }
  try {
    const rawIndex: preferences.ValueType = pref.getSync(KEY_TRAVEL_LIBRARY_INDEX, '');
    if (typeof rawIndex === 'string') travelIndexRaw = rawIndex;
  } catch {
    travelIndexRaw = undefined;
  }
  return {
    settings: readBackupSettings(pref),
    lettersRaw: lettersRaw,
    travelIndexRaw: travelIndexRaw
  };
}

async function restorePrefSnapshot(pref: preferences.Preferences, snapshot: RestorePrefSnapshot): Promise<void> {
  writeOptionalString(pref, KEY_TIME_LETTERS, snapshot.lettersRaw);
  writeOptionalString(pref, KEY_TRAVEL_LIBRARY_INDEX, snapshot.travelIndexRaw);
  writeBackupSettings(pref, snapshot.settings);
  await pref.flush();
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

async function ensureParentDir(filePath: string): Promise<void> {
  const index: number = filePath.lastIndexOf('/');
  if (index > 0) {
    await ensureDir(filePath.substring(0, index));
  }
}

async function writeTextFile(path: string, text: string): Promise<void> {
  await ensureParentDir(path);
  const file: fileIo.File = await fileIo.open(path,
    fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
  try {
    fileIo.writeSync(file.fd, text);
  } finally {
    await fileIo.close(file);
  }
}

async function copyFileToPath(sourcePath: string, destPath: string): Promise<void> {
  await ensureParentDir(destPath);
  const src: fileIo.File = await fileIo.open(sourcePath, fileIo.OpenMode.READ_ONLY);
  try {
    await fileIo.copyFile(src.fd, destPath);
  } finally {
    await fileIo.close(src);
  }
}

async function copyFileToUri(sourcePath: string, destUri: string): Promise<void> {
  const src: fileIo.File = await fileIo.open(sourcePath, fileIo.OpenMode.READ_ONLY);
  let dst: fileIo.File | undefined = undefined;
  try {
    dst = await fileIo.open(destUri,
      fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    await fileIo.copyFile(src.fd, dst.fd);
  } finally {
    if (dst !== undefined) {
      try {
        await fileIo.close(dst);
      } catch {
        // 关闭失败不影响已完成的复制结果。
      }
    }
    try {
      await fileIo.close(src);
    } catch {
      // 关闭失败不影响已完成的复制结果。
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
    // 临时目录清理失败不影响主流程。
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

/** 增量复制文件：目标已存在时保持原文件不动；新建时记录路径供失败回滚清理。 */
async function copyNewFileIfMissing(sourcePath: string, destPath: string,
  createdFiles: string[], createdDirs: string[]): Promise<boolean> {
  if (await pathExists(destPath)) {
    return false;
  }
  const slash: number = destPath.lastIndexOf('/');
  if (slash > 0) {
    await ensureDirTracked(destPath.substring(0, slash), createdDirs);
  }
  createdFiles.push(destPath);
  await copyFileToPath(sourcePath, destPath);
  return true;
}

async function rollbackIncrementalCreatedFiles(createdFiles: string[], createdDirs: string[]): Promise<void> {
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
      // 目录已清理或非空时忽略。
    }
  }
}

function backupFileFilter(context: common.UIAbilityContext, withZip: boolean): string {
  // 恢复时兼容旧版 .yiguang 备份包与 .zip；导出只使用新后缀 .yiguangbackup。
  const suffixes: string = withZip ? BACKUP_EXTENSION + ',.yiguang,.zip' : BACKUP_EXTENSION;
  try {
    const desc: string = context.resourceManager.getStringSync($r('app.string.backup_file_type').id);
    return desc.length > 0 ? desc + '|' + suffixes : suffixes;
  } catch {
    return suffixes;
  }
}

function registerCopy(map: Map<string, string>, rel: string, source: string): void {
  if (!isBackupFilePath(rel)) {
    throw new Error('Invalid backup destination path');
  }
  const existing: string | undefined = map.get(rel);
  if (existing !== undefined) {
    if (existing === source) {
      return;
    }
    throw new Error('Duplicate backup file path');
  }
  map.set(rel, source);
}

function backupLetterPhotoPath(filesDir: string, letterId: string, path: string,
  relToSource: Map<string, string>, index: number): string {
  const rootPrefix: string = filesDir + '/' + BACKUP_LETTER_DIR + '/';
  if (path.startsWith(rootPrefix)) {
    const rel: string = path.substring(filesDir.length + 1);
    if (isBackupFilePath(rel) && rel.startsWith(BACKUP_LETTER_DIR + '/')) {
      const existing: string | undefined = relToSource.get(rel);
      if (existing === undefined || existing === path) {
        return rel;
      }
    }
  }
  const dirName: string = sanitizeLetterDirName(letterId);
  const baseName: string = safeFileName(path);
  const dot: number = baseName.lastIndexOf('.');
  const stem: string = dot > 0 ? baseName.substring(0, dot) : baseName;
  const ext: string = dot > 0 ? baseName.substring(dot) : '';
  let attempt: number = 0;
  while (true) {
    const suffix: string = attempt === 0 ? '' : '_' + index.toString() + '_' + attempt.toString();
    const candidate: string = BACKUP_LETTER_DIR + '/' + dirName + '/' + stem + suffix + ext;
    const existing: string | undefined = relToSource.get(candidate);
    if (existing === undefined || existing === path) {
      return candidate;
    }
    attempt++;
  }
}

async function collectBackupFiles(relToSource: Map<string, string>): Promise<BackupFileEntry[]> {
  const entries: BackupFileEntry[] = [];
  const relPaths: string[] = Array.from(relToSource.keys()).sort();
  for (const rel of relPaths) {
    const source: string | undefined = relToSource.get(rel);
    if (source === undefined) {
      throw new Error('Missing backup source file');
    }
    const stat: fileIo.Stat = await fileIo.stat(source);
    if (!stat.isFile()) {
      throw new Error('Missing backup source file');
    }
    entries.push({ path: rel, size: stat.size });
  }
  return entries;
}

/**
 * 导出本地备份：整理当前数据为备份工作区 → 压缩为 zip → 用户选择保存位置 → 复制到所选 URI。
 * 用户取消保存时返回 saved=false；失败抛出异常。
 */
export async function exportLocalBackup(context: common.UIAbilityContext, scope: BackupScope,
  onProgress?: BackupProgressCallback): Promise<BackupExportSummary> {
  const selectedScope: BackupScope = normalizeBackupScope(scope);
  const stamp: number = Date.now();
  const workspaceDir: string = context.cacheDir + '/backup_export_' + stamp.toString();
  const zipPath: string = context.cacheDir + '/backup_export_' + stamp.toString() + '.zip';
  try {
    onProgress?.('preparing');
    await ensureDir(workspaceDir);
    const pref: preferences.Preferences = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const settings: BackupSettings = selectedScope.settings ? readBackupSettings(pref) : {};
    let letters: TimeLetter[] = [];
    if (selectedScope.letters) {
      letters = selectedScope.letterPhotos ? await loadLettersWithPhotoMigration(context) :
        await loadLetters(context);
    }
    const photos: TravelPhoto[] = selectedScope.travelLibrary ? await loadPhotos(context, true) : [];

    const filesDir: string = context.filesDir;
    const relToSource: Map<string, string> = new Map<string, string>();
    const travelPhotos: TravelPhoto[] = [];
    if (selectedScope.travelLibrary) {
      for (const photo of photos) {
        const rel: string = BACKUP_TRAVEL_DIR + '/' + safeFileName(photo.path);
        registerCopy(relToSource, rel, photo.path);
        travelPhotos.push(copyTravelPhotoRecord(photo, rel));
      }
    }
    const backupLetters: TimeLetter[] = [];
    if (selectedScope.letters) {
      for (const letter of letters) {
        const cloned: TimeLetter = copyLetter(letter);
        if (selectedScope.letterPhotos) {
          const sourcePaths: string[] = getLetterPhotoPaths(letter);
          const sourceIds: string[] = getLetterPhotoSourceIds(letter);
          const relPaths: string[] = [];
          for (let i: number = 0; i < sourcePaths.length; i++) {
            const rel: string = backupLetterPhotoPath(filesDir, letter.id, sourcePaths[i], relToSource, i);
            registerCopy(relToSource, rel, sourcePaths[i]);
            relPaths.push(rel);
          }
          applyLetterPhotoSelection(cloned, relPaths, sourceIds);
        } else {
          applyLetterPhotoSelection(cloned, [], []);
        }
        backupLetters.push(cloned);
      }
    }

    const files: BackupFileEntry[] = await collectBackupFiles(relToSource);
    for (const file of files) {
      const source: string | undefined = relToSource.get(file.path);
      if (source === undefined) {
        throw new Error('Missing backup source file');
      }
      await copyFileToPath(source, workspaceDir + '/' + file.path);
    }

    const appInfo = bundleManager.getBundleInfoForSelfSync(bundleManager.BundleFlag.GET_BUNDLE_INFO_DEFAULT);
    let letterPhotoCount: number = 0;
    for (const file of files) {
      if (file.path.startsWith(BACKUP_LETTER_DIR + '/')) {
        letterPhotoCount++;
      }
    }
    const manifest: BackupManifest = {
      formatVersion: BACKUP_FORMAT_VERSION,
      appVersion: appInfo.versionName,
      versionCode: appInfo.versionCode,
      exportedAt: stamp,
      letterCount: backupLetters.length,
      travelPhotoCount: travelPhotos.length,
      letterPhotoCount: letterPhotoCount,
      included: selectedScope,
      files: files
    };
    const prefsSnapshot: BackupPreferences = {
      settings: settings,
      letters: backupLetters,
      travelPhotos: travelPhotos
    };
    await writeTextFile(workspaceDir + '/' + BACKUP_MANIFEST_FILE, JSON.stringify(manifest));
    await writeTextFile(workspaceDir + '/' + BACKUP_PREFERENCES_FILE, JSON.stringify(prefsSnapshot));

    onProgress?.('compressing');
    await zlib.compressFile(workspaceDir, zipPath, ZIP_OPTIONS);
    await removePathQuietly(workspaceDir);

    onProgress?.('saving');
    const fileName: string = buildBackupFileName(new Date(stamp));
    const options: picker.DocumentSaveOptions = new picker.DocumentSaveOptions();
    options.newFileNames = [fileName];
    options.fileSuffixChoices = [backupFileFilter(context, false)];
    let uris: string[] = [];
    try {
      uris = await new picker.DocumentViewPicker(context).save(options);
    } catch {
      return { fileName: fileName, saved: false, manifest: manifest };
    }
    if (uris.length === 0) {
      return { fileName: fileName, saved: false, manifest: manifest };
    }
    await copyFileToUri(zipPath, uris[0]);
    return { fileName: fileName, saved: true, manifest: manifest };
  } finally {
    await removePathQuietly(zipPath);
    await removePathQuietly(workspaceDir);
  }
}

async function resolveExtractedRoot(extractDir: string): Promise<string> {
  if (await pathExists(extractDir + '/' + BACKUP_MANIFEST_FILE)) {
    return extractDir;
  }
  try {
    const entries: string[] = await fileIo.listFile(extractDir);
    if (entries.length === 1) {
      const nested: string = extractDir + '/' + entries[0];
      const info: fileIo.Stat = await fileIo.stat(nested);
      if (info.isDirectory() && await pathExists(nested + '/' + BACKUP_MANIFEST_FILE)) {
        return nested;
      }
    }
  } catch {
    // 目录异常由调用方统一报错。
  }
  return extractDir;
}

async function verifyExtractedFiles(rootDir: string, files: BackupFileEntry[]): Promise<void> {
  for (const file of files) {
    const fullPath: string = rootDir + '/' + file.path;
    if (!(await pathExists(fullPath))) {
      throw new Error('Missing backup file');
    }
    const stat: fileIo.Stat = await fileIo.stat(fullPath);
    if (!stat.isFile() || stat.size !== file.size) {
      throw new Error('Backup file size mismatch');
    }
  }
}

/** 按指定 URI 复制、解压并校验本地备份，返回可交给恢复选项页的会话（不修改当前数据）。 */
export async function prepareBackupRestoreFromUri(context: common.UIAbilityContext, uri: string,
  onProgress?: BackupProgressCallback): Promise<BackupRestoreSession> {
  const stamp: number = Date.now();
  const workspaceDir: string = context.cacheDir + '/backup_restore_' + stamp.toString();
  const zipPath: string = workspaceDir + '/backup.zip';
  const extractDir: string = workspaceDir + '/extracted';
  try {
    onProgress?.('reading');
    await ensureDir(workspaceDir);
    await copyFileToUri(uri, zipPath);
    onProgress?.('verifying');
    await ensureDir(extractDir);
    await zlib.decompressFile(zipPath, extractDir);
    const rootDir: string = await resolveExtractedRoot(extractDir);
    if (!(await pathExists(rootDir + '/' + BACKUP_MANIFEST_FILE)) ||
      !(await pathExists(rootDir + '/' + BACKUP_PREFERENCES_FILE))) {
      throw new Error('Missing backup metadata');
    }
    const manifest: BackupManifest =
      parseBackupManifest(fileIo.readTextSync(rootDir + '/' + BACKUP_MANIFEST_FILE));
    const prefs: BackupPreferences =
      parseBackupPreferences(fileIo.readTextSync(rootDir + '/' + BACKUP_PREFERENCES_FILE));
    validateBackupConsistency(manifest, prefs);
    await verifyExtractedFiles(rootDir, manifest.files);
    return {
      workspaceDir: workspaceDir,
      extractedDir: rootDir,
      manifest: manifest,
      preferences: prefs
    };
  } catch {
    await removePathQuietly(workspaceDir);
    throw new Error('Backup verification failed');
  }
}

/**
 * 选择并校验本地备份文件：复制到缓存、解压、解析 manifest/preferences 并校验文件完整性。
 * 用户取消选择返回 undefined；校验失败抛出异常并清理临时目录。
 */
export async function chooseAndPrepareBackupRestore(context: common.UIAbilityContext,
  onProgress?: BackupProgressCallback): Promise<BackupRestoreSession | undefined> {
  const options: picker.DocumentSelectOptions = new picker.DocumentSelectOptions();
  options.maxSelectNumber = 1;
  options.fileSuffixFilters = [backupFileFilter(context, true)];
  let uris: string[] = [];
  try {
    uris = await new picker.DocumentViewPicker(context).select(options);
  } catch {
    return undefined;
  }
  if (uris.length === 0) {
    return undefined;
  }
  return prepareBackupRestoreFromUri(context, uris[0], onProgress);
}

async function applyRestore(context: common.UIAbilityContext, session: BackupRestoreSession,
  onProgress?: BackupProgressCallback): Promise<void> {
  onProgress?.('restoring');
  const scope: BackupScope = session.manifest.included;
  const filesDir: string = context.filesDir;
  const pref: preferences.Preferences = await preferences.getPreferences(context, { name: PREF_NAME });
  const snapshot: RestorePrefSnapshot = capturePrefSnapshot(pref);
  const remapped: BackupPreferences =
    remapBackupPreferencesForRestore(session.preferences, filesDir);
  const createdFiles: string[] = [];
  const createdDirs: string[] = [];
  let travelChanged: boolean = false;
  try {
    if (scope.travelLibrary) {
      const currentPhotos: TravelPhoto[] = await loadPhotos(context, true);
      const currentById: Map<string, TravelPhoto> = new Map<string, TravelPhoto>();
      for (const photo of currentPhotos) {
        currentById.set(photo.id, photo);
      }
      const incomingPhotos: TravelPhoto[] = [];
      for (let i: number = 0; i < session.preferences.travelPhotos.length; i++) {
        const backupPhoto: TravelPhoto = session.preferences.travelPhotos[i];
        const mappedPhoto: TravelPhoto = remapped.travelPhotos[i];
        const sourcePath: string = session.extractedDir + '/' + backupPhoto.path;
        const existing: TravelPhoto | undefined = currentById.get(backupPhoto.id);
        if (existing !== undefined) {
          // 当前已有同一照片：保留当前索引，缺失文件时从备份补回，不覆盖已有原文件。
          if (!(await pathExists(existing.path)) &&
            existing.path.startsWith(filesDir + '/' + BACKUP_TRAVEL_DIR + '/')) {
            await copyNewFileIfMissing(sourcePath, existing.path, createdFiles, createdDirs);
          }
          continue;
        }
        await copyNewFileIfMissing(sourcePath, mappedPhoto.path, createdFiles, createdDirs);
        currentById.set(mappedPhoto.id, mappedPhoto);
        incomingPhotos.push(mappedPhoto);
      }
      if (incomingPhotos.length > 0) {
        const mergedPhotos: TravelPhoto[] = mergeTravelPhotosIncremental(currentPhotos, incomingPhotos);
        pref.putSync(KEY_TRAVEL_LIBRARY_INDEX, JSON.stringify(mergedPhotos));
        travelChanged = true;
      }
    }
    if (scope.letters) {
      const currentLetters: TimeLetter[] = await loadLetters(context);
      const currentById: Map<string, TimeLetter> = new Map<string, TimeLetter>();
      for (const letter of currentLetters) {
        currentById.set(letter.id, letter);
      }
      const incomingLetters: TimeLetter[] = [];
      for (let i: number = 0; i < session.preferences.letters.length; i++) {
        const backupLetter: TimeLetter = session.preferences.letters[i];
        const mappedLetter: TimeLetter = remapped.letters[i];
        const existing: TimeLetter | undefined = currentById.get(backupLetter.id);
        if (existing !== undefined) {
          // 当前已有同一信件：保留当前信件，仅补回缺失的自身附图文件。
          const backupRelPaths: string[] = getLetterPhotoPaths(backupLetter);
          const backupAbsPaths: string[] = getLetterPhotoPaths(mappedLetter);
          for (const path of getLetterPhotoPaths(existing)) {
            if (await pathExists(path)) {
              continue;
            }
            const backupIndex: number = backupAbsPaths.indexOf(path);
            if (backupIndex >= 0 && backupIndex < backupRelPaths.length) {
              await copyNewFileIfMissing(session.extractedDir + '/' + backupRelPaths[backupIndex],
                path, createdFiles, createdDirs);
            }
          }
          continue;
        }
        const backupRelPaths: string[] = getLetterPhotoPaths(backupLetter);
        const mappedAbsPaths: string[] = getLetterPhotoPaths(mappedLetter);
        for (let j: number = 0; j < mappedAbsPaths.length; j++) {
          const rel: string | undefined = backupRelPaths[j];
          if (rel === undefined) {
            throw new Error('Invalid backup letter photo path');
          }
          await copyNewFileIfMissing(session.extractedDir + '/' + rel,
            mappedAbsPaths[j], createdFiles, createdDirs);
        }
        currentById.set(mappedLetter.id, mappedLetter);
        incomingLetters.push(mappedLetter);
      }
      if (incomingLetters.length > 0) {
        const mergedLetters: TimeLetter[] = mergeLettersIncremental(currentLetters, incomingLetters);
        const savedLetters: TimeLetter[] | undefined = await saveLettersSnapshot(context, mergedLetters);
        if (savedLetters === undefined) {
          throw new Error('Failed to restore letters');
        }
      }
    }
    if (scope.settings) {
      writeBackupSettings(pref, session.preferences.settings);
    }
    if (scope.settings || travelChanged) {
      await pref.flush();
    }
  } catch {
    try {
      await restorePrefSnapshot(pref, snapshot);
    } catch {
      // 回滚首选项失败时仍继续清理本次新建文件。
    }
    await rollbackIncrementalCreatedFiles(createdFiles, createdDirs);
    throw new Error('Restore backup failed');
  }
}

/** 把已校验的备份应用到当前数据：设置覆盖，信件与影像库增量补入，不删除当前已有文件。 */
export async function applyBackupRestore(context: common.UIAbilityContext, session: BackupRestoreSession,
  onProgress?: BackupProgressCallback): Promise<void> {
  try {
    await applyRestore(context, session, onProgress);
  } finally {
    await discardBackupRestore(session);
  }
}

/** 清理备份恢复临时工作区（取消恢复或恢复完成后调用）。 */
export async function discardBackupRestore(session: BackupRestoreSession): Promise<void> {
  await removePathQuietly(session.workspaceDir);
}

/** 恢复成功后重启应用（主线程调用）；失败返回 false 由界面提示手动重启。 */
export function restartApplication(context: common.UIAbilityContext): boolean {
  try {
    context.getApplicationContext().restartApp({
      bundleName: context.abilityInfo.bundleName,
      abilityName: context.abilityInfo.name
    });
    return true;
  } catch {
    return false;
  }
}
