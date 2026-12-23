import { common } from '@kit.AbilityKit';
import { http } from '@kit.NetworkKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/** 静态图缓存目录名（挂在应用沙箱 filesDir 下）。 */
const MAP_DIR_NAME: string = 'discover_maps';
/** 百度静态图服务最多允许 3 路并发下载。 */
const MAX_CONCURRENT_DOWNLOADS: number = 3;
/** 缓存文件数量上限，超出后按 mtime 清理最旧文件。 */
const MAX_CACHED_MAP_FILES: number = 200;
/** 缓存有效期：超过后非强制路径也会重新下载（失败保留旧图兜底）。 */
const MAP_CACHE_TTL_MS: number = 7 * 24 * 60 * 60 * 1000;
const MAP_CONNECT_TIMEOUT_MS: number = 5000;
const MAP_READ_TIMEOUT_MS: number = 15000;
const LOG_DOMAIN: number = 0x0000;
const MAP_LOG_TAG: string = 'DiscoverPerf';

// 模块级并发闸门：最多 MAX_CONCURRENT_DOWNLOADS 路同时真正发起 HTTP 下载，其余排队等待。
interface DownloadWaiter {
  resolve: () => void;
  highPriority: boolean;
}

let activeDownloads: number = 0;
// 等待队列：高优先级排在所有普通优先级之前，同级 FIFO。
const downloadWaiters: DownloadWaiter[] = [];
// in-flight 去重：同一 placeId 的并发请求共享同一次下载（强制/非强制统一按 placeId 去重）。
const inFlightDownloads: Map<string, Promise<string>> = new Map();
// 版本序号：同一毫秒内多次下载也生成不同文件名，避免同 URI 命中旧位图缓存。
let versionSeq: number = 0;

interface CachedMapFile {
  path: string;
  mtimeMs: number;
}

interface MapDownloadResult {
  buffer: ArrayBuffer | null;
  reason: string;
  statusCode: number;
}

/** 获取槽位：有空位立即占用返回，否则排队（高优先级插到普通优先级之前，同级 FIFO）。 */
async function acquireDownloadSlot(highPriority: boolean): Promise<void> {
  if (activeDownloads < MAX_CONCURRENT_DOWNLOADS) {
    activeDownloads++;
    return;
  }
  await new Promise<void>((resolve: () => void) => {
    if (!highPriority) {
      downloadWaiters.push({ resolve: resolve, highPriority: false });
      return;
    }
    let insertAt: number = downloadWaiters.length;
    for (let i = 0; i < downloadWaiters.length; i++) {
      if (!downloadWaiters[i].highPriority) {
        insertAt = i;
        break;
      }
    }
    downloadWaiters.splice(insertAt, 0, { resolve: resolve, highPriority: true });
  });
}

/** 释放槽位：队列里有等待者则把槽位直接转交（优先高优先级），否则归还计数。 */
function releaseDownloadSlot(): void {
  const next: DownloadWaiter | undefined = downloadWaiters.shift();
  if (next !== undefined) {
    next.resolve();
  } else {
    activeDownloads--;
  }
}

/** FNV-1a 32 位哈希的 8 位十六进制串：placeId 可能含 URL 不安全字符，文件名只用哈希（确定性）。 */
function hashPlaceId(placeId: string): string {
  let hash: number = 0x811C9DC5;
  for (let i = 0; i < placeId.length; i++) {
    hash = hash ^ placeId.charCodeAt(i);
    hash = Math.imul(hash, 0x01000193);
  }
  return (hash >>> 0).toString(16).padStart(8, '0');
}

/** 确保缓存目录存在；失败返回 false。 */
async function ensureCacheDir(dir: string): Promise<boolean> {
  try {
    const exists: boolean = await fileIo.access(dir);
    if (exists) {
      return true;
    }
    await fileIo.mkdir(dir, true);
    return true;
  } catch {
    return false;
  }
}

/** 列出目录内文件名；目录不存在或失败返回空数组。 */
async function listMapFiles(dir: string): Promise<string[]> {
  try {
    return await fileIo.listFile(dir);
  } catch {
    return [];
  }
}

/** 找到某 placeId 哈希对应的最新缓存版本（兼容旧版无版本号文件名 <hash>.png）。 */
async function findLatestCached(dir: string, hash: string): Promise<CachedMapFile | null> {
  const names: string[] = await listMapFiles(dir);
  const prefix: string = hash + '.';
  let latestName: string = '';
  let latestMtimeMs: number = 0;
  for (let i = 0; i < names.length; i++) {
    const name: string = names[i];
    if (!name.startsWith(prefix) || !name.endsWith('.png')) {
      continue;
    }
    const path: string = dir + '/' + name;
    try {
      const stats: fileIo.Stat = await fileIo.stat(path);
      if (stats.size <= 0) {
        continue;
      }
      // fileIo.Stat.mtime 单位为秒。
      const mtimeMs: number = stats.mtime * 1000;
      if (mtimeMs > latestMtimeMs || (mtimeMs === latestMtimeMs && name > latestName)) {
        latestMtimeMs = mtimeMs;
        latestName = name;
      }
    } catch {
      // 单个文件读取失败跳过。
    }
  }
  if (latestName === '') {
    return null;
  }
  return { path: dir + '/' + latestName, mtimeMs: latestMtimeMs };
}

function isCacheFresh(mtimeMs: number): boolean {
  return Date.now() - mtimeMs <= MAP_CACHE_TTL_MS;
}

/** 删除文件（不存在或失败均静默，仅用于临时/旧文件清理）。 */
async function removeFile(path: string): Promise<void> {
  try {
    await fileIo.unlink(path);
  } catch {
    // 清理失败可忽略：临时文件残留不影响下一次下载。
  }
}

/** 新版本落盘后删除同一哈希的旧版本文件。 */
async function removeOldVersions(dir: string, hash: string, keepName: string): Promise<void> {
  const names: string[] = await listMapFiles(dir);
  const prefix: string = hash + '.';
  for (let i = 0; i < names.length; i++) {
    const name: string = names[i];
    if (name === keepName || !name.startsWith(prefix) || !name.endsWith('.png')) {
      continue;
    }
    await removeFile(dir + '/' + name);
  }
}

/** 缓存数量超限时按 mtime 从旧到新删除；保护本次刚写入的文件。 */
async function pruneCacheDir(dir: string, keepPath: string): Promise<void> {
  const names: string[] = await listMapFiles(dir);
  if (names.length <= MAX_CACHED_MAP_FILES) {
    return;
  }
  const entries: CachedMapFile[] = [];
  for (let i = 0; i < names.length; i++) {
    const name: string = names[i];
    if (!name.endsWith('.png')) {
      continue;
    }
    const path: string = dir + '/' + name;
    try {
      const stats: fileIo.Stat = await fileIo.stat(path);
      entries.push({ path: path, mtimeMs: stats.mtime * 1000 });
    } catch {
      // 读取失败无法判断新旧，跳过。
    }
  }
  entries.sort((a: CachedMapFile, b: CachedMapFile): number => {
    return a.mtimeMs - b.mtimeMs;
  });
  let remaining: number = names.length;
  for (let i = 0; i < entries.length && remaining > MAX_CACHED_MAP_FILES; i++) {
    if (entries[i].path === keepPath) {
      continue;
    }
    await removeFile(entries[i].path);
    remaining--;
  }
}

/** 校验响应体是图片（PNG / JPEG 魔数），拒绝 JSON 错误体等非图片内容。 */
function isImageBuffer(buffer: ArrayBuffer): boolean {
  const bytes: Uint8Array = new Uint8Array(buffer);
  const isPng: boolean = bytes[0] === 0x89 && bytes[1] === 0x50 && bytes[2] === 0x4E && bytes[3] === 0x47;
  const isJpeg: boolean = bytes[0] === 0xFF && bytes[1] === 0xD8 && bytes[2] === 0xFF;
  return isPng || isJpeg;
}

/** 下载静态图：GET + ArrayBuffer，校验 200 与图片魔数；不打印 URL/AK/响应内容。 */
async function downloadImage(url: string): Promise<MapDownloadResult> {
  const request: http.HttpRequest = http.createHttp();
  try {
    const response: http.HttpResponse = await request.request(url, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: MAP_CONNECT_TIMEOUT_MS,
      readTimeout: MAP_READ_TIMEOUT_MS
    });
    if (response.responseCode !== 200) {
      return { buffer: null, reason: 'http_status', statusCode: response.responseCode };
    }
    const buffer: ArrayBuffer = response.result as ArrayBuffer;
    if (buffer.byteLength < 8 || !isImageBuffer(buffer)) {
      return { buffer: null, reason: 'invalid_image', statusCode: 200 };
    }
    return { buffer: buffer, reason: 'ok', statusCode: 200 };
  } catch {
    return { buffer: null, reason: 'network_error', statusCode: 0 };
  } finally {
    request.destroy();
  }
}

/** 先写同目录唯一临时文件，成功后原子替换到最终路径；失败清理临时文件并返回空串。 */
async function writeAtomically(finalPath: string, buffer: ArrayBuffer): Promise<string> {
  const tempPath: string = finalPath + '.' + Date.now().toString() + '.tmp';
  let file: fileIo.File | undefined = undefined;
  let written: boolean = false;
  try {
    file = fileIo.openSync(tempPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    fileIo.writeSync(file.fd, buffer);
    written = true;
  } catch {
    written = false;
  } finally {
    if (file !== undefined) {
      try {
        fileIo.closeSync(file.fd);
      } catch {
        // fd 已关闭时忽略。
      }
    }
  }
  if (!written) {
    await removeFile(tempPath);
    return '';
  }
  try {
    await fileIo.rename(tempPath, finalPath);
    return finalPath;
  } catch {
    await removeFile(tempPath);
    return '';
  }
}

/** 占用并发槽位完成「下载 → 校验 → 原子落盘 → 清理旧版本/超量缓存」；失败返回空串。 */
async function downloadAndCache(dir: string, hash: string, url: string, highPriority: boolean): Promise<string> {
  const started: number = Date.now();
  await acquireDownloadSlot(highPriority);
  try {
    if (!(await ensureCacheDir(dir))) {
      hilog.info(LOG_DOMAIN, MAP_LOG_TAG, 'step=map_fetch result=fail place=%{public}s reason=cache_dir ms=%{public}d',
        hash, Date.now() - started);
      return '';
    }
    const result: MapDownloadResult = await downloadImage(url);
    if (result.buffer === null) {
      hilog.info(LOG_DOMAIN, MAP_LOG_TAG,
        'step=map_fetch result=fail place=%{public}s reason=%{public}s code=%{public}d ms=%{public}d',
        hash, result.reason, result.statusCode, Date.now() - started);
      return '';
    }
    const finalName: string = hash + '.' + Date.now().toString() + '_' + (++versionSeq).toString() + '.png';
    const finalPath: string = dir + '/' + finalName;
    const written: string = await writeAtomically(finalPath, result.buffer);
    if (written === '') {
      hilog.info(LOG_DOMAIN, MAP_LOG_TAG, 'step=map_fetch result=fail place=%{public}s reason=write_failed ms=%{public}d',
        hash, Date.now() - started);
      return '';
    }
    await removeOldVersions(dir, hash, finalName);
    await pruneCacheDir(dir, finalPath);
    hilog.info(LOG_DOMAIN, MAP_LOG_TAG, 'step=map_fetch result=ok place=%{public}s size=%{public}d ms=%{public}d',
      hash, result.buffer.byteLength, Date.now() - started);
    return finalPath;
  } catch {
    hilog.info(LOG_DOMAIN, MAP_LOG_TAG, 'step=map_fetch result=fail place=%{public}s reason=unexpected ms=%{public}d',
      hash, Date.now() - started);
    return '';
  } finally {
    releaseDownloadSlot();
  }
}

/**
 * 下载任务包装：按 placeId 去重，任务结束后才从 in-flight 表移除；
 * 下载失败时返回 fallbackPath（如过期但仍可展示的旧缓存），否则返回空串。
 */
async function runDownloadTask(dir: string, hash: string, placeId: string, url: string,
  fallbackPath: string, highPriority: boolean): Promise<string> {
  try {
    const path: string = await downloadAndCache(dir, hash, url, highPriority);
    return path !== '' ? path : fallbackPath;
  } finally {
    inFlightDownloads.delete(placeId);
  }
}

/**
 * 读取某地点当前最新的磁盘静态图缓存路径（不校验 TTL，不发起网络）。
 * 无缓存 / placeId 为空 / 目录不可读时返回空串，用于刷新期间先展示缓存图。
 */
export async function getCachedStaticMapImage(context: common.Context, placeId: string): Promise<string> {
  if (placeId === '') {
    return '';
  }
  const dir: string = context.filesDir + '/' + MAP_DIR_NAME;
  const cached: CachedMapFile | null = await findLatestCached(dir, hashPlaceId(placeId));
  return cached !== null ? cached.path : '';
}

/**
 * 确保某远程静态图在沙箱缓存中存在并返回本地文件路径。
 * - placeId 为空 / url 非字符串或非 http 开头：返回空串。
 * - 非强制模式下缓存存在、非空且未过期：直接返回最新版本路径（无网络）；过期则重新下载，失败回退过期旧图。
 * - 强制模式下保留旧文件直到新版本下载成功；成功返回新版本路径并清理旧版本，失败回退磁盘旧缓存路径（无则空串）。
 * - 并发请求按 placeId 去重共享同一次下载；下载并发最多 3 路，其余排队。
 * - 缓存超过 MAX_CACHED_MAP_FILES 时写入成功后按 mtime 清理最旧文件。
 * - 失败返回空串（调用方按无图/保留旧图处理）。
 */
export async function ensureStaticMapImage(context: common.Context, placeId: string,
  url: string, forceReload: boolean, highPriority: boolean = false): Promise<string> {
  if (placeId === '' || typeof url !== 'string' || !url.startsWith('http')) {
    return '';
  }
  const dir: string = context.filesDir + '/' + MAP_DIR_NAME;
  const hash: string = hashPlaceId(placeId);
  const cached: CachedMapFile | null = await findLatestCached(dir, hash);
  let expiredFallback: string = '';
  if (!forceReload) {
    if (cached !== null) {
      if (isCacheFresh(cached.mtimeMs)) {
        return cached.path;
      }
      expiredFallback = cached.path;
    }
  } else if (cached !== null) {
    // 强制刷新失败时回退到磁盘旧缓存，避免刷新失败变白屏。
    expiredFallback = cached.path;
  }
  const pending: Promise<string> | undefined = inFlightDownloads.get(placeId);
  if (pending !== undefined) {
    return pending;
  }
  const task: Promise<string> = runDownloadTask(dir, hash, placeId, url, expiredFallback, highPriority);
  inFlightDownloads.set(placeId, task);
  return task;
}
