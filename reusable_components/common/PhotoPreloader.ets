import { image } from '@kit.ImageKit';
import { TravelPhoto } from './TravelLibrary';

/**
 * 图片预解码器：启动时预解码照片到 PixelMap 缓存，首页渲染时 0 延迟。
 * 官方最佳实践：冷启动时并行预解码，避免首页渲染时阻塞。
 */
export class PhotoPreloader {
  private static instance: PhotoPreloader;
  private cache: Map<string, image.PixelMap> = new Map<string, image.PixelMap>();
  private decodingPromises: Map<string, Promise<image.PixelMap | null>> = new Map<string, Promise<image.PixelMap | null>>();

  static getInstance(): PhotoPreloader {
    if (!PhotoPreloader.instance) {
      PhotoPreloader.instance = new PhotoPreloader();
    }
    return PhotoPreloader.instance;
  }

  /**
   * 预解码一批照片到内存缓存。
   * @param photos 照片列表
   * @param maxSize 最大缓存数量（默认 50，避免内存溢出）
   */
  async preload(photos: TravelPhoto[], maxSize: number = 50): Promise<void> {
    const toDecode: TravelPhoto[] = photos.slice(0, maxSize).filter(
      (photo: TravelPhoto): boolean => !this.cache.has(photo.id) && !this.decodingPromises.has(photo.id)
    );

    const promises: Promise<void>[] = toDecode.map(async (photo: TravelPhoto): Promise<void> => {
      const pixelMap: image.PixelMap | null = await this.decodeImage(photo.path);
      if (pixelMap) {
        this.cache.set(photo.id, pixelMap);
      }
      this.decodingPromises.delete(photo.id);
    });

    // 并行解码，不阻塞启动
    const decodingPromises: Promise<image.PixelMap | null>[] = toDecode.map(
      (photo: TravelPhoto): Promise<image.PixelMap | null> => this.decodeImage(photo.path)
    );
    decodingPromises.forEach((promise: Promise<image.PixelMap | null>, index: number): void => {
      this.decodingPromises.set(toDecode[index].id, promise);
    });

    await Promise.all(promises);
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

  /**
   * 释放缓存（应用退出时调用）。
   */
  clear(): void {
    this.cache.forEach((pixelMap: image.PixelMap): void => {
      try {
        pixelMap.release();
      } catch {
        // 忽略释放失败
      }
    });
    this.cache.clear();
    this.decodingPromises.clear();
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
        // 降采样解码：目标尺寸 200x200（首页显示尺寸约 120vp，2x 资源）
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