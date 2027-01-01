import { common, abilityAccessCtrl, Permissions, PermissionRequestResult } from '@kit.AbilityKit';
import { fileIo } from '@kit.CoreFileKit';
import { UIContext } from '@kit.ArkUI';
import { image } from '@kit.ImageKit';
import { preferences } from '@kit.ArkData';
import { cryptoFramework } from '@kit.CryptoArchitectureKit';
import { currentConfirmDialogMaterial } from './SheetMaterial';

export const PHOTO_DIM_TIME: number = 0;
export const PHOTO_DIM_PLACE: number = 1;
export const PHOTO_DIM_THEME: number = 2;

/** 自定义导入的唯一目标分组，与原始照片信息分别保存。 */
export interface PhotoImportTarget {
  dimension: number;
  name: string;
  basisId: string;
  /** 行程随自动照片变动时跟随该成员，名称保留为失联时的回退。 */
  tripAnchorId?: string;
}

export interface TravelPhoto {
  id: string;
  path: string;
  takenDate: string;
  place: string;
  theme: string;
  /** 照片内容的 SHA-256（小写十六进制）；旧数据可能缺省。 */
  hash?: string;
  /** 系统图库选择器返回的原始媒体 URI；用于再次打开选择器预选与精确跳过（旧数据可能缺省）。 */
  sourceUri?: string;
  importTarget?: PhotoImportTarget;
}

export function copyTravelPhotoRecord(photo: TravelPhoto, path: string = photo.path): TravelPhoto {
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
      basisId: photo.importTarget.basisId,
      tripAnchorId: photo.importTarget.tripAnchorId
    };
  }
  return copy;
}

export function belongsToPhotoDimension(photo: TravelPhoto, dimension: number): boolean {
  return photo.importTarget === undefined || photo.importTarget.dimension === dimension;
}

/**
 * 旅行影像库的统一分组结构（时间/地点/主题三个维度共用）。
 * basisId / showBasisHeader 仅「主题」维度使用：标记所属分组依据以及是否渲染依据分区标题。
 */
export interface PhotoGroup {
  name: string;
  photos: TravelPhoto[];
  basisId: string;
  showBasisHeader: boolean;
}

const PREF_NAME: string = 'my_app_settings';
const INDEX_KEY: string = 'travelLibraryIndex';
const DIR_NAME: string = 'travel_photos';
const MEDIA_LOCATION: Permissions = 'ohos.permission.MEDIA_LOCATION';
const UNKNOWN_DATE: string = '未知日期';
const UNKNOWN_PLACE: string = '未标注地点';
const HASH_CHUNK_SIZE: number = 256 * 1024;
// 系统 PhotoViewPicker 的单次选择上限为 500、默认 50；预选已导入照片时始终预留 50 个新选名额。
const IMPORT_PRESELECT_RESERVED: number = 50;
const IMPORT_PICKER_MAX_SELECT: number = 500;

/** 系统图库选择器的预选参数：preselectedUris 为已导入照片的原始 URI，maxSelectNumber 预留新选名额。 */
export interface ImportPickerPreset {
  uris: string[];
  maxSelectNumber: number;
}

/** 已导入照片的原始 URI 集合（旧数据无 sourceUri 不计入）。 */
export function importedSourceUris(photos: TravelPhoto[]): Set<string> {
  const uris: Set<string> = new Set<string>();
  for (const photo of photos) {
    if (photo.sourceUri !== undefined && photo.sourceUri !== '') {
      uris.add(photo.sourceUri);
    }
  }
  return uris;
}

/** 过滤掉本次选择结果里已经导入过的原始 URI（预选照片会原样随 photoUris 返回）。 */
export function filterNewImportUris(uris: string[], photos: TravelPhoto[]): string[] {
  const imported: Set<string> = importedSourceUris(photos);
  if (imported.size === 0) {
    return uris.slice();
  }
  return uris.filter((uri: string): boolean => !imported.has(uri));
}

/**
 * 构造再次打开系统图库选择器时的预选参数：
 * 取已记录的 sourceUri（最近导入优先，去重），最多 450 条，确保仍有 50 个新选名额；
 * maxSelectNumber = min(500, max(50, 预选数 + 50))。
 */
export function buildImportPickerPreset(photos: TravelPhoto[]): ImportPickerPreset {
  const uris: string[] = [];
  const seen: Set<string> = new Set<string>();
  for (let i: number = photos.length - 1; i >= 0; i--) {
    const uri: string | undefined = photos[i].sourceUri;
    if (uri === undefined || uri === '' || seen.has(uri)) {
      continue;
    }
    seen.add(uri);
    uris.push(uri);
  }
  const maxPreselect: number = IMPORT_PICKER_MAX_SELECT - IMPORT_PRESELECT_RESERVED;
  const selected: string[] = uris.length > maxPreselect ? uris.slice(0, maxPreselect) : uris;
  const maxSelectNumber: number = Math.min(IMPORT_PICKER_MAX_SELECT,
    Math.max(IMPORT_PRESELECT_RESERVED, selected.length + IMPORT_PRESELECT_RESERVED));
  return { uris: selected, maxSelectNumber: maxSelectNumber };
}

/** 预选原样返回不计入本次统计，主动选中的旧 URI 计为重复。 */
export interface ImportSelection {
  newUris: string[];
  duplicates: number;
}

export function resolveImportSelection(uris: string[], photos: TravelPhoto[], preset: string[]): ImportSelection {
  const preselected: Set<string> = new Set<string>(preset);
  const chosen: string[] = uris.filter((uri: string): boolean => !preselected.has(uri));
  const newUris: string[] = filterNewImportUris(chosen, photos);
  return { newUris, duplicates: chosen.length - newUris.length };
}

export function formatDateSec(sec: number): string {
  const date: Date = new Date(sec * 1000);
  if (!Number.isFinite(date.getTime())) {
    return UNKNOWN_DATE;
  }
  const year: string = date.getFullYear().toString().padStart(4, '0');
  const month: string = (date.getMonth() + 1).toString().padStart(2, '0');
  const day: string = date.getDate().toString().padStart(2, '0');
  return year + '-' + month + '-' + day;
}

export function seasonOf(dateStr: string): string {
  const month: number = Number(dateStr.split('-')[1]);
  if (month >= 3 && month <= 5) {
    return '春';
  }
  if (month >= 6 && month <= 8) {
    return '夏';
  }
  if (month >= 9 && month <= 11) {
    return '秋';
  }
  if (month === 12 || month === 1 || month === 2) {
    return '冬';
  }
  return '旅行影像';
}

/**
 * 申请媒体位置权限（ohos.permission.MEDIA_LOCATION），用于读取照片 EXIF 拍摄地点。
 * 注意：这是相册媒体位置权限，不是系统实时定位权限（LOCATION / APPROXIMATELY_LOCATION）；
 * 函数名明确语义，避免后续发现页接入真实定位时混用。
 * @returns 用户是否授予 MEDIA_LOCATION
 */
export async function requestMediaLocationPermission(context: common.UIAbilityContext): Promise<boolean> {
  try {
    const manager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    const result: PermissionRequestResult = await manager.requestPermissionsFromUser(context, [MEDIA_LOCATION]);
    return result.authResults[0] === 0;
  } catch {
    return false;
  }
}

function isPhotoImportTarget(target: PhotoImportTarget): boolean {
  return typeof target === 'object' && target !== null &&
    typeof target.name === 'string' && target.name.trim().length > 0 &&
    (target.tripAnchorId === undefined || (target.dimension === PHOTO_DIM_THEME && target.basisId === 'trip' &&
      typeof target.tripAnchorId === 'string' && target.tripAnchorId.length > 0)) &&
    ((target.dimension === PHOTO_DIM_THEME && typeof target.basisId === 'string' && target.basisId !== '') ||
      ((target.dimension === PHOTO_DIM_TIME || target.dimension === PHOTO_DIM_PLACE) && target.basisId === ''));
}

/** 解析并校验影像库索引 JSON，兼容缺少可选字段的旧照片记录。 */
export function parsePhotoIndex(stored: string): TravelPhoto[] {
  const list: TravelPhoto[] = JSON.parse(stored) as TravelPhoto[];
  if (!Array.isArray(list) || !list.every((photo: TravelPhoto): boolean =>
    photo !== null && typeof photo.id === 'string' && typeof photo.path === 'string' &&
    typeof photo.takenDate === 'string' && typeof photo.place === 'string' && typeof photo.theme === 'string' &&
    (photo.hash === undefined || typeof photo.hash === 'string') &&
    (photo.sourceUri === undefined || typeof photo.sourceUri === 'string') &&
    (photo.importTarget === undefined || isPhotoImportTarget(photo.importTarget)))) {
    throw new Error('Invalid photo index');
  }
  return list;
}

export async function loadPhotos(context: common.UIAbilityContext, strict: boolean = false): Promise<TravelPhoto[]> {
  try {
    const pref: preferences.Preferences = await preferences.getPreferences(context, PREF_NAME);
    const stored: preferences.ValueType = await pref.get(INDEX_KEY, '[]');
    if (typeof stored !== 'string') {
      throw new Error('Invalid photo index');
    }
    return parsePhotoIndex(stored);
  } catch {
    if (strict) throw new Error('Photo index unavailable');
    return [];
  }
}

export function photoLabel(photo: TravelPhoto, position: number): Resource {
  return $r('app.string.home_photo_position', photo.takenDate, position + 1);
}

export async function savePhotos(context: common.UIAbilityContext, list: TravelPhoto[]): Promise<void> {
  const pref: preferences.Preferences = await preferences.getPreferences(context, PREF_NAME);
  await pref.put(INDEX_KEY, JSON.stringify(list));
  await pref.flush();
}

/** 影像库照片删除结果：持久化必须先行成功；沙箱副本删除失败仅记录，不阻断。 */
export interface TravelDeleteOutcome {
  nextList: TravelPhoto[];
  removedCount: number;
  fileFailedCount: number;
}

/**
 * 删除所选照片的沙箱副本与索引条目，绝不触碰系统相册原图。
 * 顺序固定：先算 nextList 并持久化 + flush（失败抛异常，此时未改动任何文件）；
 * 再逐张删除沙箱副本——文件不存在视为删除成功，其它失败仅记录不阻断。
 */
export async function removePhotos(context: common.UIAbilityContext,
  photos: TravelPhoto[], removeIds: string[]): Promise<TravelDeleteOutcome> {
  const removeSet: Set<string> = new Set<string>(removeIds);
  const nextList: TravelPhoto[] = [];
  const removed: TravelPhoto[] = [];
  for (const photo of photos) {
    if (removeSet.has(photo.id)) {
      removed.push(photo);
    } else {
      nextList.push(photo);
    }
  }
  await savePhotos(context, nextList);
  let fileFailedCount: number = 0;
  for (const photo of removed) {
    try {
      if (await fileIo.access(photo.path)) {
        await fileIo.unlink(photo.path);
      }
    } catch {
      fileFailedCount++;
    }
  }
  return { nextList, removedCount: removed.length, fileFailedCount };
}

/**
 * 清理导入失败/保存索引失败后遗留的沙箱副本（只删传入的新增照片文件，不影响系统相册）。
 * 文件不存在或删除失败静默忽略。
 */
export async function discardImportedPhotos(photos: TravelPhoto[]): Promise<void> {
  for (const photo of photos) {
    try {
      if (await fileIo.access(photo.path)) {
        await fileIo.unlink(photo.path);
      }
    } catch {
      // 清理失败不影响主流程，避免因清理异常覆盖导入结果提示。
    }
  }
}

function parseGps(value: string): number | null {
  const parts: string[] = value.split(',');
  if (parts.length !== 3) {
    return null;
  }

  const components: number[] = [];
  for (const part of parts) {
    const fraction: string[] = part.trim().split('/');
    if (fraction.length > 2 || fraction[0].trim() === '' ||
      (fraction.length === 2 && fraction[1].trim() === '')) {
      return null;
    }
    const numerator: number = Number(fraction[0]);
    const denominator: number = fraction.length === 2 ? Number(fraction[1]) : 1;
    if (!Number.isFinite(numerator) || numerator < 0 || !Number.isFinite(denominator) || denominator <= 0) {
      return null;
    }
    const component: number = numerator / denominator;
    if (!Number.isFinite(component)) {
      return null;
    }
    components.push(component);
  }
  return components[0] + components[1] / 60 + components[2] / 3600;
}

async function readExifProperty(source: image.ImageSource, key: image.PropertyKey): Promise<string> {
  try {
    return await source.getImageProperty(key, { index: 0, defaultValue: '' });
  } catch {
    return '';
  }
}

/** 拒绝日期溢出（如 2 月 30 日），交由原有文件时间逻辑兜底。 */
export function parseExifDate(value: string): string {
  const match: RegExpMatchArray | null = value.trim().match(/^(\d{4}):(\d{2}):(\d{2})(?:\s|$)/);
  if (match === null) return '';
  const year = Number(match[1]);
  const month = Number(match[2]);
  const day = Number(match[3]);
  const date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) return '';
  return match[1] + '-' + match[2] + '-' + match[3];
}

/** 校验可解码性和尺寸，缺少 EXIF 本身不是导入错误。 */
async function validatedTakenDate(path: string): Promise<string> {
  const source = image.createImageSource(path);
  try {
    const size = (await source.getImageInfo()).size;
    if (size.width <= 0 || size.height <= 0) throw new Error('Invalid image dimensions');
    const sample = await source.createPixelMap({ desiredSize: {
      width: Math.min(32, size.width), height: Math.min(32, size.height)
    } });
    await sample.release();
    return parseExifDate(await readExifProperty(source, image.PropertyKey.DATE_TIME_ORIGINAL));
  } finally {
    await source.release();
  }
}

async function readPlace(path: string): Promise<string> {
  try {
    const source: image.ImageSource = image.createImageSource(path);
    try {
      const latitude: number | null = parseGps(await readExifProperty(source, image.PropertyKey.GPS_LATITUDE));
      const longitude: number | null = parseGps(await readExifProperty(source, image.PropertyKey.GPS_LONGITUDE));
      const latRef: string = (await readExifProperty(source, image.PropertyKey.GPS_LATITUDE_REF)).trim().toUpperCase();
      const lonRef: string = (await readExifProperty(source, image.PropertyKey.GPS_LONGITUDE_REF)).trim().toUpperCase();
      if (latitude === null || longitude === null || latitude > 90 || longitude > 180) {
        return UNKNOWN_PLACE;
      }
      const signedLatitude: number = latRef === 'S' || latRef === '83' ? -latitude : latitude;
      const signedLongitude: number = lonRef === 'W' || lonRef === '87' ? -longitude : longitude;
      return signedLatitude.toFixed(3) + ',' + signedLongitude.toFixed(3);
    } finally {
      await source.release();
    }
  } catch {
    return UNKNOWN_PLACE;
  }
}

function bytesToHex(bytes: Uint8Array): string {
  let hex: string = '';
  for (let i: number = 0; i < bytes.length; i++) {
    hex += bytes[i].toString(16).padStart(2, '0');
  }
  return hex;
}

/** 对文件字节按 SHA-256 求摘要，返回小写十六进制；读取或计算失败返回空串。全异步 I/O，避免阻塞 UI 线程。 */
export async function computeFileHash(path: string): Promise<string> {
  try {
    const md: cryptoFramework.Md = cryptoFramework.createMd('SHA256');
    const src: fileIo.File = await fileIo.open(path, fileIo.OpenMode.READ_ONLY);
    try {
      const buffer: ArrayBuffer = new ArrayBuffer(HASH_CHUNK_SIZE);
      let read: number = await fileIo.read(src.fd, buffer);
      while (read > 0) {
        const chunk: cryptoFramework.DataBlob = { data: new Uint8Array(buffer, 0, read) };
        await md.update(chunk);
        read = await fileIo.read(src.fd, buffer);
      }
    } finally {
      await fileIo.close(src);
    }
    const digest: cryptoFramework.DataBlob = await md.digest();
    return bytesToHex(digest.data);
  } catch {
    return '';
  }
}

/** 照片导入结果：新增照片、重复数量与失败 uri 列表（供重试失败项）。 */
export interface ImportOutcome {
  added: TravelPhoto[];
  duplicates: number;
  failedUris: string[];
  /** 是否给已导入但缺 sourceUri 的旧照片回填了原始 URI（调用方需在无新增时也持久化）。 */
  backfilledSourceUri: boolean;
}

export function showImportResult(ui: UIContext, ctx: common.UIAbilityContext, outcome: ImportOutcome, denied: boolean, retry: (uris: string[]) => void): void {
  const addedCount: number = outcome.added.length;
  const duplicateCount: number = outcome.duplicates;
  const failedCount: number = outcome.failedUris.length;
  const label: Resource = denied
    ? $r('app.string.home_import_summary_location_denied')
    : $r('app.string.home_import_summary');
  const summary: string = ctx.resourceManager.getStringSync(label.id, addedCount, duplicateCount, failedCount);
  if (failedCount > 0) {
    ui.showAlertDialog({
      title: $r('app.string.home_import_photos'),
      message: summary,
      systemMaterial: currentConfirmDialogMaterial(),
      primaryButton: {
        value: $r('app.string.home_import_close'),
        action: (): void => {}
      },
      secondaryButton: {
        value: $r('app.string.home_import_retry'),
        action: (): void => {
          retry(outcome.failedUris.slice());
        }
      }
    });
    return;
  }
  const message: ResourceStr = addedCount === 0 && duplicateCount > 0
    ? $r('app.string.home_import_all_duplicates')
    : summary;
  ui.getPromptAction().showToast({ message: message });
}

/**
 * 从相册 uri 导入照片：先为 existing 中缺 hash 的照片补算哈希（写回对象供持久化），
 * 再逐个 uri 按内容 SHA-256 去重——哈希非空且已存在计为重复并跳过；
 * 哈希为空（计算失败）不误判，照常导入；复制失败计入 failedUris。
 * EXIF 时间/地点/主题逻辑与原实现一致。
 */
export async function importFromUris(context: common.UIAbilityContext, uris: string[],
  existing: TravelPhoto[]): Promise<ImportOutcome> {
  return importIntoDirectory(context.filesDir + '/' + DIR_NAME, uris, existing);
}

/** 文件导入与索引提交分开，允许在独立的测试缓存目录验证复制、去重与失败清理。 */
export async function importIntoDirectory(dir: string, uris: string[],
  existing: TravelPhoto[]): Promise<ImportOutcome> {
  if (!(await fileIo.access(dir))) {
    await fileIo.mkdir(dir, true);
  }

  for (const photo of existing) {
    if (photo.hash === undefined || photo.hash === '') {
      const backfill: string = await computeFileHash(photo.path);
      if (backfill !== '') {
        photo.hash = backfill;
      }
    }
  }
  const hashSet: Set<string> = new Set<string>();
  const existingByHash: Map<string, TravelPhoto> = new Map<string, TravelPhoto>();
  for (const photo of existing) {
    if (photo.hash !== undefined && photo.hash !== '') {
      hashSet.add(photo.hash);
      if (!existingByHash.has(photo.hash)) {
        existingByHash.set(photo.hash, photo);
      }
    }
  }
  const existingBySourceUri: Set<string> = importedSourceUris(existing);

  const added: TravelPhoto[] = [];
  let duplicates: number = 0;
  let backfilledSourceUri: boolean = false;
  const failedUris: string[] = [];
  for (let idx: number = 0; idx < uris.length; idx++) {
    const uri: string = uris[idx];
    // 已记录过 sourceUri 的照片：直接跳过，不重复复制/哈希。
    if (existingBySourceUri.has(uri)) {
      duplicates++;
      continue;
    }
    const sourceHash: string = await computeFileHash(uri);
    if (sourceHash !== '' && hashSet.has(sourceHash)) {
      duplicates++;
      // 旧数据没有 sourceUri：借这次重选回填，下次打开选择器即可预选。
      const matched: TravelPhoto | undefined = existingByHash.get(sourceHash);
      if (matched !== undefined && (matched.sourceUri === undefined || matched.sourceUri === '')) {
        matched.sourceUri = uri;
        existingBySourceUri.add(uri);
        backfilledSourceUri = true;
      }
      continue;
    }
    const uriPath: string = uri.split('?')[0];
    const dot: number = uriPath.lastIndexOf('.');
    const suffix: string = dot > uriPath.lastIndexOf('/') ? uriPath.slice(dot + 1) : '';
    const ext: string = /^[a-zA-Z0-9]+$/.test(suffix) ? suffix : 'jpg';
    const id: string = Date.now().toString() + '_' + idx;
    const dest: string = dir + '/' + id + '.' + ext;
    let takenDate: string = '';
    try {
      const src: fileIo.File = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      try {
        await fileIo.copyFile(src.fd, dest);
      } finally {
        await fileIo.close(src);
      }
      takenDate = await validatedTakenDate(dest);
    } catch {
      try {
        if (await fileIo.access(dest)) {
          await fileIo.unlink(dest);
        }
      } catch {
        // Continue importing the remaining photos if cleanup fails.
      }
      failedUris.push(uri);
      continue;
    }

    if (takenDate === '') {
      try {
        const stat: fileIo.Stat = await fileIo.stat(dest);
        takenDate = formatDateSec(stat.mtime);
      } catch {
        takenDate = UNKNOWN_DATE;
      }
    }
    const place: string = await readPlace(dest);
    const theme: string = seasonOf(takenDate);
    const photo: TravelPhoto = { id, path: dest, takenDate, place, theme, hash: sourceHash, sourceUri: uri };
    added.push(photo);
    existingBySourceUri.add(uri);
    if (sourceHash !== '') {
      hashSet.add(sourceHash);
      existingByHash.set(sourceHash, photo);
    }
  }
  return { added, duplicates, failedUris, backfilledSourceUri };
}
