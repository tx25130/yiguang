/**
 * 系统图库/其他应用分享图片到驿光时的跨 Ability/页面交接队列。
 * EntryAbility 解析 want 后入队并递增 AppStorage tick；HomePage 消费队列执行导入。
 */
export const KEY_SHARE_IMPORT_TICK: string = 'shareImportTick';

let pendingSharedUris: string[] = [];
let shareImportTick: number = 0;

/** 入队本次分享图片 URI 并通知页面（重复 URI 保留，由导入流程按 sourceUri/SHA-256 去重）。 */
export function enqueueSharedImportUris(uris: string[]): void {
  if (uris.length === 0) {
    return;
  }
  pendingSharedUris = pendingSharedUris.concat(uris);
  shareImportTick++;
  AppStorage.setOrCreate<number>(KEY_SHARE_IMPORT_TICK, shareImportTick);
}

/** 取出当前全部待处理 URI（清空队列）。 */
export function takePendingSharedImportUris(): string[] {
  if (pendingSharedUris.length === 0) {
    return [];
  }
  const taken: string[] = pendingSharedUris;
  pendingSharedUris = [];
  return taken;
}

/** 当前忙碌无法立即导入时，把 URI 放回队首（保持原顺序），稍后重试。 */
export function requeueSharedImportUris(uris: string[]): void {
  if (uris.length === 0) {
    return;
  }
  pendingSharedUris = uris.concat(pendingSharedUris);
}
