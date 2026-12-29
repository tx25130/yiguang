import { image } from '@kit.ImageKit';
import { PhotoGroup, TravelPhoto } from './TravelLibrary';

const CACHE_BYTE_LIMIT: number = 32 * 1024 * 1024;
const MAX_CONCURRENT_DECODES: number = 4;
const MAX_PENDING: number = 256;

interface Thumbnail {
  pixels: image.PixelMap;
  bytes: number;
}

class DecodeRequest {
  photo: TravelPhoto;
  groups: Set<PhotoGroup> = new Set<PhotoGroup>();
  required: boolean = false;
  finish: () => void = () => {};
  done: Promise<void> = new Promise<void>((resolve: () => void) => {
    this.finish = resolve;
  });

  constructor(photo: TravelPhoto) {
    this.photo = photo;
  }
}

/** 首页与写信影像库共用同一份缩略图。Map 的插入顺序记录最近访问顺序。 */
export class PhotoPreloader {
  private static instance: PhotoPreloader;
  private cache: Map<string, Thumbnail> = new Map<string, Thumbnail>();
  private cacheBytes: number = 0;
  private pinned: Set<string> = new Set<string>();
  private pending: Map<string, DecodeRequest> = new Map<string, DecodeRequest>();
  private queue: DecodeRequest[] = [];
  private running: number = 0;

  static getInstance(): PhotoPreloader {
    if (!PhotoPreloader.instance) {
      PhotoPreloader.instance = new PhotoPreloader();
    }
    return PhotoPreloader.instance;
  }

  private releaseQuietly(pixelMap: image.PixelMap): void {
    try {
      pixelMap.release();
    } catch {
      // 忽略释放失败
    }
  }

  /** 分组或窗口尺寸变化时替换常驻集合；当前页排在最前。 */
  pinLeading(photos: TravelPhoto[]): void {
    this.pinned = new Set<string>(photos.map((photo: TravelPhoto): string => photo.id));
    this.prioritize(photos);
  }

  /** 提升已排队的首屏请求，同一张照片的所有使用者等待同一次解码。 */
  prioritize(photos: TravelPhoto[]): void {
    const priority = new Set<DecodeRequest>();
    for (const photo of photos) {
      const request = this.request(photo);
      if (request !== undefined && this.queue.includes(request)) {
        priority.add(request);
      }
    }
    if (priority.size > 0) {
      this.queue = Array.from(priority).concat(this.queue.filter((item: DecodeRequest) => !priority.has(item)));
      this.pump();
    }
  }

  /** group 标识可取消的分组预取。常驻、导入、写信请求独立于列表的滚动生命周期。 */
  async preload(photos: TravelPhoto[], limit: number = 50, group?: PhotoGroup): Promise<void> {
    const tasks: Promise<void>[] = [];
    for (let i = 0; i < Math.min(photos.length, limit); i++) {
      const request = this.request(photos[i], group);
      if (request !== undefined) tasks.push(request.done);
    }
    this.pump();
    await Promise.all(tasks);
  }

  private request(photo: TravelPhoto, group?: PhotoGroup): DecodeRequest | undefined {
    if (this.cache.has(photo.id)) return undefined;
    let request = this.pending.get(photo.id);
    if (request === undefined) {
      if (this.queue.length >= MAX_PENDING) {
        if (group !== undefined) return undefined;
        const victim = this.queue.find((item: DecodeRequest): boolean => !item.required ||
          (this.pinned.has(photo.id) && !this.pinned.has(item.photo.id)));
        if (victim === undefined) return undefined;
        this.dropQueued(victim);
      }
      request = new DecodeRequest(photo);
      this.pending.set(photo.id, request);
      this.queue.push(request);
    }
    if (group !== undefined) {
      request.groups.add(group);
    } else {
      request.required = true;
    }
    return request;
  }

  private dropQueued(request: DecodeRequest): void {
    this.queue.splice(this.queue.indexOf(request), 1);
    this.pending.delete(request.photo.id);
    request.finish();
  }

  cancelGroup(group: PhotoGroup): void {
    for (const request of this.queue.slice()) {
      if (request.groups.delete(group) && request.groups.size === 0 && !request.required) {
        this.dropQueued(request);
      }
    }
  }

  private pump(): void {
    while (this.running < MAX_CONCURRENT_DECODES && this.queue.length > 0) {
      const next = this.queue.shift();
      if (next === undefined) return;
      this.running++;
      this.decode(next);
    }
  }

  private async decode(request: DecodeRequest): Promise<void> {
    const id = request.photo.id;
    let pixels: image.PixelMap | null = null;
    try {
      pixels = await this.decodeImage(request.photo.path);
      // 删除、清空或同 ID 重新加入时，旧任务失去写入资格。
      if (pixels === null || this.pending.get(id) !== request) return;
      const bytes = pixels.getPixelBytesNumber();
      if (bytes <= 0 || bytes > CACHE_BYTE_LIMIT) return;
      if (this.cacheBytes + bytes > CACHE_BYTE_LIMIT) {
        for (const key of this.cache.keys()) {
          if (this.pinned.has(key)) continue;
          // 卡片和写信面板可能仍引用该 PixelMap，LRU 只移除缓存引用。
          this.removeCached(key);
          if (this.cacheBytes + bytes <= CACHE_BYTE_LIMIT) break;
        }
      }
      if (this.cacheBytes + bytes > CACHE_BYTE_LIMIT) return;
      this.cache.set(id, { pixels: pixels, bytes: bytes });
      this.cacheBytes += bytes;
      pixels = null;
    } catch {
      // 解码或读取像素大小失败时，卡片仍可从文件加载。
    } finally {
      if (pixels !== null) this.releaseQuietly(pixels);
      if (this.pending.get(id) === request) this.pending.delete(id);
      request.finish();
      this.running--;
      this.pump();
    }
  }

  getCached(photoId: string): image.PixelMap | null {
    const entry = this.cache.get(photoId);
    if (entry === undefined) return null;
    this.cache.delete(photoId);
    this.cache.set(photoId, entry);
    return entry.pixels;
  }

  isCached(photoId: string): boolean {
    return this.cache.has(photoId);
  }

  async waitForPhotos(photos: TravelPhoto[]): Promise<void> {
    const tasks: Promise<void>[] = [];
    for (const photo of photos) {
      const task = this.pending.get(photo.id);
      if (task !== undefined) tasks.push(task.done);
    }
    await Promise.all(tasks);
  }

  cachedCount(): number {
    return this.cache.size;
  }

  private removeCached(id: string): void {
    const entry = this.cache.get(id);
    if (entry !== undefined) {
      this.cache.delete(id);
      this.cacheBytes -= entry.bytes;
    }
  }

  evict(photoId: string): void {
    this.pinned.delete(photoId);
    this.removeCached(photoId);
    const request = this.pending.get(photoId);
    if (request !== undefined) {
      if (this.queue.includes(request)) {
        this.dropQueued(request);
      } else {
        this.pending.delete(photoId);
      }
    }
  }

  evictMany(photoIds: string[]): void {
    for (const photoId of photoIds) {
      this.evict(photoId);
    }
  }

  clear(): void {
    for (const request of this.queue) request.finish();
    this.queue = [];
    this.pending.clear();
    this.pinned.clear();
    this.cache.forEach((entry: Thumbnail): void => this.releaseQuietly(entry.pixels));
    this.cache.clear();
    this.cacheBytes = 0;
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
        // 与 ImageFit.Cover 一样从中间裁正方形，避免宽图或竖图被拉伸。
        const size = (await source.getImageInfo()).size;
        const side = Math.min(size.width, size.height);
        const decodingOptions: image.DecodingOptions = {
          desiredRegion: {
            x: Math.floor((size.width - side) / 2),
            y: Math.floor((size.height - side) / 2),
            size: { width: side, height: side }
          },
          cropAndScaleStrategy: image.CropAndScaleStrategy.CROP_FIRST,
          desiredSize: { width: 200, height: 200 },
          desiredPixelFormat: image.PixelMapFormat.RGBA_8888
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
