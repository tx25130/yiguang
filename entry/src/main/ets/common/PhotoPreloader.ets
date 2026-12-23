import { image } from '@kit.ImageKit';
import { TravelPhoto } from './TravelLibrary';

/**
 * 图片预解码器：启动时预解码照片到 PixelMap 缓存，首页渲染时 0 延迟。
 * 官方最佳实践：冷启动时并行预解码，避免首页渲染时阻塞。
 *
 * 说明（2026-12-21 审查修复）：
 * - 同一照片只发起一次解码，Promise 在 decodingPromises 中做并发去重；
 * - decodeImage 失败返回 null 不缓存，由 PhotoCard 回退到文件路径加载；
 * - 删除照片经 evict/evictMany 释放对应 PixelMap；clear() 释放全部缓存，
 *   并用 generation/version 防止已清理或已驱逐照片的解码结果回写缓存；
 * - 缓存总量不超过 maxSize（默认 50），新导入照片仅在剩余容量内预解码。
 */
export class PhotoPreloader {
  private static instance: PhotoPreloader;
  private cache: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private decodingPromises: Map<string, Promise<image.PixelMap | null>> = new Map<string, Promise<image.PixelMap | null>>();
  private versions: Map<string, number> = new Map<string, number>();
  private generation: number = 0;

  static getInstance(): PhotoPreloader {
    if (!PhotoPreloader.instance) {
      PhotoPreloader.instance = new PhotoPreloader();
    }
    return PhotoPreloader.instance;
  }

  private versionOf(photoId: string): number {
    return this.versions.get(photoId) ?? 0;
  }

  private bumpVersion(photoId: string): void {
    this.versions.set(photoId, this.versionOf(photoId) + 1);
  }

  private releaseQuietly(pixelMap: image.PixelMap): void {
    try {
      pixelMap.release();
    } catch {
      // 忽略释放失败
    }
  }

  /**
   * 预解码一批照片到内存缓存。
   * @param photos 照片列表（按首页展示顺序）
   * @param maxSize 最大缓存数量（默认 50，避免内存溢出）
   */
  async preload(photos: TravelPhoto[], maxSize: number = 50): Promise<void> {
    const capacity: number = Math.max(0, maxSize - this.cache.size - this.decodingPromises.size);
    if (capacity === 0) {
      return;
    }
    const toDecode: TravelPhoto[] = photos.filter(
      (photo: TravelPhoto): boolean => !this.cache.has(photo.id) && !this.decodingPromises.has(photo.id)
    ).slice(0, capacity);
    if (toDecode.length === 0) {
      return;
    }
    const generation: number = this.generation;
    const tasks: Promise<image.PixelMap | null>[] = toDecode.map(
      (photo: TravelPhoto): Promise<image.PixelMap | null> => this.startDecode(photo, generation)
    );
    // 并行解码，不阻塞启动；失败已在 decodeImage 内吞掉。
    await Promise.all(tasks);
  }

  /** 发起或复用单张照片的唯一解码 Promise；完成后按代次/版本决定是否写入缓存。 */
  private startDecode(photo: TravelPhoto, generation: number): Promise<image.PixelMap | null> {
    const existing: Promise<image.PixelMap | null> | undefined = this.decodingPromises.get(photo.id);
    if (existing !== undefined) {
      return existing;
    }
    const version: number = this.versionOf(photo.id);
    const promise: Promise<image.PixelMap | null> = this.decodeImage(photo.path).then(
      (pixelMap: image.PixelMap | null): image.PixelMap | null => {
        if (this.decodingPromises.get(photo.id) === promise) {
          this.decodingPromises.delete(photo.id);
        }
        if (pixelMap === null) {
          return null;
        }
        if (generation !== this.generation || version !== this.versionOf(photo.id) || this.cache.has(photo.id)) {
          // 解码期间缓存被清理/驱逐，或已有其他结果写入：释放本次结果，避免泄漏。
          this.releaseQuietly(pixelMap);
          return null;
        }
        this.cache.set(photo.id, pixelMap);
        return pixelMap;
      }
    );
    this.decodingPromises.set(photo.id, promise);
    return promise;
  }

  /**
   * 从缓存获取已解码的 PixelMap。
   * @param photoId 照片 ID
   * @returns PixelMap 或 null（未缓存或解码失败）
   */
  getCached(photoId: string): image.PixelMap | null {
    return this.cache.get(photoId) ?? null;
  }

  /**
   * 检查照片是否已预解码。
   * @param photoId 照片 ID
   */
  isCached(photoId: string): boolean {
    return this.cache.has(photoId);
  }

  /** 等待指定照片中已发起的解码任务完成（用于面板缩略图缓存在途时刷新）。 */
  async waitForPhotos(photos: TravelPhoto[]): Promise<void> {
    const pending: Promise<image.PixelMap | null>[] = [];
    for (const photo of photos) {
      if (!this.cache.has(photo.id)) {
        const task: Promise<image.PixelMap | null> | undefined = this.decodingPromises.get(photo.id);
        if (task !== undefined) {
          pending.push(task);
        }
      }
    }
    if (pending.length > 0) {
      await Promise.all(pending.map((task: Promise<image.PixelMap | null>): Promise<image.PixelMap | null> =>
        task.catch((): null => null)));
    }
  }

  /** 当前已缓存的 PixelMap 数量（测试/诊断用）。 */
  cachedCount(): number {
    return this.cache.size;
  }

  /** 驱逐单张照片的缓存并释放 PixelMap（删除照片时调用）。 */
  evict(photoId: string): void {
    this.bumpVersion(photoId);
    this.decodingPromises.delete(photoId);
    const cached: image.PixelMap | undefined = this.cache.get(photoId);
    if (cached !== undefined) {
      this.cache.delete(photoId);
      this.releaseQuietly(cached);
    }
  }

  /** 批量驱逐（多选删除时调用）。 */
  evictMany(photoIds: string[]): void {
    for (const photoId of photoIds) {
      this.evict(photoId);
    }
  }

  /**
   * 释放缓存（应用退出时调用）。
   */
  clear(): void {
    this.generation++;
    this.cache.forEach((pixelMap: image.PixelMap): void => {
      this.releaseQuietly(pixelMap);
    });
    this.cache.clear();
    this.decodingPromises.clear();
    this.versions.clear();
  }

  /**
   * 解码单张图片为 PixelMap。
   * @param path 图片文件路径
   * @returns PixelMap 或 null（解码失败）
   */
  private async decodeImage(path: string): Promise<image.PixelMap | null> {
    try {
      const source: image.ImageSource = image.createImageSource(path);
      try {
        // 降采样解码：目标尺寸 200x200（首页显示尺寸约 120vp，2x 资源）。
        // 全屏预览不使用该缩略图缓存，PhotoPreview 直接使用原图文件。
        const decodingOptions: image.DecodingOptions = {
          desiredSize: { width: 200, height: 200 },
          desiredPixelFormat: image.PixelMapFormat.RGB_888
        };
        const pixelMap: image.PixelMap = await source.createPixelMap(decodingOptions);
        return pixelMap;
      } finally {
        await source.release();
      }
    } catch {
      // 解码失败返回 null，PhotoCard 会回退到文件路径加载
      return null;
    }
  }
}
