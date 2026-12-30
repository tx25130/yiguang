/**
 * 系统文件管理器「选择打开方式」传入驿光的跨 Ability/页面交接队列。
 * EntryAbility 解析 viewData Want 后入队并递增 AppStorage tick；
 * Index 切到时光页，MinePage 消费队列并执行信件导入或备份恢复准备。
 */
export const KEY_OPEN_FILE_IMPORT_TICK: string = 'openFileImportTick';
export const OPEN_FILE_ACTION_VIEW_DATA: string = 'ohos.want.action.viewData';
export const OPEN_FILE_CUSTOM_TYPE: string = 'com.tx.yiguang.archive';

export interface PendingOpenFile {
  uri: string;
  type: string;
}

let pendingOpenFiles: PendingOpenFile[] = [];
let openFileImportTick: number = 0;

/** 入队待打开文件 URI 并通知页面消费。 */
export function enqueueOpenFileImport(uri: string, type: string): void {
  if (uri.length === 0) {
    return;
  }
  const item: PendingOpenFile = { uri: uri, type: type };
  pendingOpenFiles.push(item);
  openFileImportTick++;
  AppStorage.setOrCreate<number>(KEY_OPEN_FILE_IMPORT_TICK, openFileImportTick);
}

/** 取出当前全部待打开文件（清空队列）。 */
export function takePendingOpenFiles(): PendingOpenFile[] {
  if (pendingOpenFiles.length === 0) {
    return [];
  }
  const taken: PendingOpenFile[] = pendingOpenFiles;
  pendingOpenFiles = [];
  return taken;
}

/** 页面繁忙暂时无法处理时，把待打开文件放回队首并重新触发消费。 */
export function requeuePendingOpenFiles(files: PendingOpenFile[]): void {
  if (files.length === 0) {
    return;
  }
  pendingOpenFiles = files.concat(pendingOpenFiles);
  openFileImportTick++;
  AppStorage.setOrCreate<number>(KEY_OPEN_FILE_IMPORT_TICK, openFileImportTick);
}
