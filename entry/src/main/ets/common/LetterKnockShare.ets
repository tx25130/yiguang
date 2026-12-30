import { common } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { fileUri } from '@kit.CoreFileKit';
import { harmonyShare, systemShare } from '@kit.ShareKit';
import {
  exportLetterSharePackage, LetterShareExportResult
} from './LetterShare';
import { copyLetter, TimeLetter } from './TimeLetter';

/** 与 rawfile/arkdata/utd/utd.json5 中声明的自定义文件类型一致，接收端可直接用驿光打开。 */
export const LETTER_SHARE_CUSTOM_UTD: string = 'com.tx.yiguang.archive';
const KNOCK_SHARE_PREPARE_DELAY_MS: number = 180;

export function canUseLetterKnockShare(): boolean {
  try {
    return canIUse('SystemCapability.Collaboration.HarmonyShare');
  } catch {
    return false;
  }
}

/** 碰一碰分享目标快照标识：按信件顺序稳定拼接，用于复用已预打包的分享文件。 */
export function knockShareTargetKey(letters: TimeLetter[]): string {
  const ids: string[] = [];
  for (const letter of letters) {
    ids.push(letter.id);
  }
  return ids.join('\u001f');
}

/** 构造碰一碰分享的文件数据：自定义 UTD + 沙箱文件 URI，接收端按文件类型关联打开驿光并导入。 */
export function buildLetterKnockShareData(context: common.UIAbilityContext,
  exported: LetterShareExportResult): systemShare.SharedData {
  const record: systemShare.SharedRecord = {
    utd: LETTER_SHARE_CUSTOM_UTD,
    uri: fileUri.getUriFromPath(exported.filePath),
    title: context.resourceManager.getStringSync($r('app.string.time_letter_share_title').id),
    description: context.resourceManager.getStringSync(
      $r('app.string.time_letter_share_description').id, exported.manifest.letterCount)
  };
  return new systemShare.SharedData(record);
}

/**
 * 碰一碰分享会话：根据当前可分享信件预打包 .yiguangletter，并按页面/前后台/内容状态
 * 注册或注销 knockShare 监听。碰一碰回调内必须尽快调用 target.share，因此只消费已准备好的包。
 */
export class LetterKnockShareController {
  private context: common.UIAbilityContext;
  private onShareFailed?: () => void;
  private enabled: boolean = false;
  private listening: boolean = false;
  private capability?: harmonyShare.SendCapabilityRegistry;
  private windowId: number = 0;
  private targetKey: string = '';
  private sourceLetters: TimeLetter[] = [];
  private preparedKey: string = '';
  private preparedExport?: LetterShareExportResult;
  private prepareTimer: number = -1;
  private prepareSeq: number = 0;
  private preparing: boolean = false;
  private prepareChain: Promise<void> = Promise.resolve();
  private disposed: boolean = false;

  private readonly listener = (target: harmonyShare.SharableTarget): void => {
    this.handleTarget(target);
  };

  constructor(context: common.UIAbilityContext, onShareFailed?: () => void) {
    this.context = context;
    this.onShareFailed = onShareFailed;
  }

  setWindowId(windowId: number): void {
    if (this.disposed || !Number.isFinite(windowId) || windowId <= 0 || this.windowId === windowId) {
      return;
    }
    this.windowId = windowId;
    if (this.listening) {
      this.stopListening();
    }
    this.syncListening();
  }

  setEnabled(enabled: boolean): void {
    if (this.disposed || this.enabled === enabled) {
      return;
    }
    this.enabled = enabled;
    if (!enabled) {
      this.clearPrepareTimer();
      this.prepareSeq++;
      this.preparing = false;
    }
    this.syncListening();
  }

  updateTarget(key: string, letters: TimeLetter[]): void {
    if (this.disposed) {
      return;
    }
    if (key.length === 0 || letters.length === 0) {
      this.clearTarget();
      return;
    }
    if (key !== this.targetKey) {
      this.targetKey = key;
      this.sourceLetters = letters.map((letter: TimeLetter): TimeLetter => copyLetter(letter));
      this.preparedKey = '';
      this.preparedExport = undefined;
      this.prepareSeq++;
      this.preparing = false;
      this.clearPrepareTimer();
    }
    this.syncListening();
  }

  clearTarget(): void {
    if (this.disposed) {
      return;
    }
    this.clearPrepareTimer();
    this.prepareSeq++;
    this.preparing = false;
    this.targetKey = '';
    this.sourceLetters = [];
    this.preparedKey = '';
    this.preparedExport = undefined;
    this.syncListening();
  }

  dispose(): void {
    if (this.disposed) {
      return;
    }
    this.disposed = true;
    this.enabled = false;
    this.stopListening();
    this.clearPrepareTimer();
    this.prepareSeq++;
    this.preparing = false;
    this.targetKey = '';
    this.sourceLetters = [];
    this.preparedKey = '';
    this.preparedExport = undefined;
  }

  private syncListening(): void {
    if (this.disposed) {
      return;
    }
    const shouldListen: boolean = this.enabled && this.targetKey.length > 0 &&
      this.sourceLetters.length > 0 && canUseLetterKnockShare();
    if (shouldListen && !this.listening) {
      this.startListening();
    } else if (!shouldListen && this.listening) {
      this.stopListening();
    }
    if (this.enabled && this.targetKey.length > 0) {
      this.schedulePrepareIfNeeded();
    }
  }

  private startListening(): void {
    try {
      if (this.windowId > 0) {
        const capability: harmonyShare.SendCapabilityRegistry = { windowId: this.windowId };
        harmonyShare.on('knockShare', capability, this.listener);
        this.capability = capability;
      } else {
        harmonyShare.on('knockShare', this.listener);
        this.capability = undefined;
      }
      this.listening = true;
      console.info(`[LetterKnockShare] listening windowId=${this.windowId} key=${this.targetKey}`);
    } catch (err) {
      const error = err as BusinessError;
      this.listening = false;
      this.capability = undefined;
      console.info(`[LetterKnockShare] listen failed: code=${error.code}, message=${error.message}`);
    }
  }

  private stopListening(): void {
    if (!this.listening) {
      return;
    }
    try {
      if (this.capability !== undefined) {
        const capability: harmonyShare.SendCapabilityRegistry = this.capability;
        this.capability = undefined;
        harmonyShare.off('knockShare', capability);
      } else {
        harmonyShare.off('knockShare', this.listener);
      }
    } catch (err) {
      const error = err as BusinessError;
      console.info(`[LetterKnockShare] off failed: code=${error.code}, message=${error.message}`);
    }
    this.listening = false;
    console.info('[LetterKnockShare] listener stopped');
  }

  private clearPrepareTimer(): void {
    if (this.prepareTimer !== -1) {
      clearTimeout(this.prepareTimer);
      this.prepareTimer = -1;
    }
  }

  private schedulePrepareIfNeeded(): void {
    if (this.disposed || !this.enabled || this.targetKey.length === 0 || this.sourceLetters.length === 0) {
      return;
    }
    if (this.prepareTimer !== -1 || this.preparing) {
      return;
    }
    if (this.preparedExport !== undefined && this.preparedKey === this.targetKey) {
      return;
    }
    const key: string = this.targetKey;
    this.prepareTimer = setTimeout((): void => {
      this.prepareTimer = -1;
      if (this.disposed || !this.enabled || key !== this.targetKey || this.targetKey.length === 0) {
        return;
      }
      this.startPrepare(key);
    }, KNOCK_SHARE_PREPARE_DELAY_MS);
  }

  private startPrepare(key: string): void {
    const letters: TimeLetter[] = this.sourceLetters.map((letter: TimeLetter): TimeLetter => copyLetter(letter));
    if (letters.length === 0) {
      return;
    }
    const seq: number = ++this.prepareSeq;
    this.preparing = true;
    this.prepareChain = this.prepareChain.then(async (): Promise<void> => {
      if (this.disposed || seq !== this.prepareSeq || !this.enabled || key !== this.targetKey) {
        return;
      }
      try {
        const exported: LetterShareExportResult = await exportLetterSharePackage(this.context, letters);
        if (this.disposed || seq !== this.prepareSeq || key !== this.targetKey) {
          return;
        }
        this.preparedKey = key;
        this.preparedExport = exported;
        console.info(`[LetterKnockShare] prepared ${exported.fileName} count=${exported.manifest.letterCount}`);
      } catch (err) {
        console.info(`[LetterKnockShare] prepare failed: ${JSON.stringify(err)}`);
        if (seq === this.prepareSeq && key === this.targetKey) {
          this.preparedKey = '';
          this.preparedExport = undefined;
        }
      } finally {
        if (seq === this.prepareSeq) {
          this.preparing = false;
        }
      }
    }).catch((err: Error): void => {
      console.info(`[LetterKnockShare] prepare chain failed: ${JSON.stringify(err)}`);
    });
  }

  private handleTarget(target: harmonyShare.SharableTarget): void {
    const key: string = this.targetKey;
    if (key.length === 0) {
      this.clarifyNonShare(target, $r('app.string.time_letter_knock_unavailable'));
      return;
    }
    const exported: LetterShareExportResult | undefined = this.preparedExport;
    if (exported === undefined || this.preparedKey !== key) {
      this.clarifyNonShare(target, this.preparing || this.prepareTimer !== -1 ?
        $r('app.string.time_letter_knock_preparing') : $r('app.string.time_letter_knock_failed'));
      return;
    }
    try {
      const shareData: systemShare.SharedData = buildLetterKnockShareData(this.context, exported);
      console.info(`[LetterKnockShare] share requested count=${exported.manifest.letterCount}`);
      target.share(shareData).then((): void => {
        console.info('[LetterKnockShare] share request accepted');
      }).catch((err: BusinessError): void => {
        console.info(`[LetterKnockShare] share failed: code=${err.code}, message=${err.message}`);
        if (this.onShareFailed !== undefined) {
          this.onShareFailed();
        }
      });
    } catch (err) {
      const error = err as BusinessError;
      console.info(`[LetterKnockShare] build share data failed: code=${error.code}, message=${error.message}`);
      this.clarifyNonShare(target, $r('app.string.time_letter_knock_failed'));
    }
  }

  private clarifyNonShare(target: harmonyShare.SharableTarget, message: Resource): void {
    try {
      const text: string = this.context.resourceManager.getStringSync(message.id);
      target.clarifyNonShare({ message: text }).catch((err: BusinessError): void => {
        console.info(`[LetterKnockShare] clarify failed: code=${err.code}, message=${err.message}`);
      });
    } catch (err) {
      console.info(`[LetterKnockShare] clarify message failed: ${JSON.stringify(err)}`);
    }
  }
}
