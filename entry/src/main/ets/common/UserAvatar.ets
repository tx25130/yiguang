import { http } from '@kit.NetworkKit';
import { image } from '@kit.ImageKit';

const AVATAR_DECODE_SIZE: number = 96;
const AVATAR_TIMEOUT_MS: number = 8000;

let cachedUri: string = '';
let cachedPixelMap: image.PixelMap | undefined = undefined;
let pendingUri: string = '';
let pendingPromise: Promise<image.PixelMap | null> | undefined = undefined;

function releaseQuietly(pixelMap: image.PixelMap | undefined): void {
  if (pixelMap === undefined) {
    return;
  }
  try {
    pixelMap.release();
  } catch {
    // 忽略释放失败。
  }
}

async function fetchAvatarPixelMap(uri: string): Promise<image.PixelMap | null> {
  const request: http.HttpRequest = http.createHttp();
  try {
    const response: http.HttpResponse = await request.request(uri, {
      method: http.RequestMethod.GET,
      expectDataType: http.HttpDataType.ARRAY_BUFFER,
      connectTimeout: AVATAR_TIMEOUT_MS,
      readTimeout: AVATAR_TIMEOUT_MS
    });
    if (response.responseCode !== 200 || !(response.result instanceof ArrayBuffer)) {
      return null;
    }
    const source: image.ImageSource = image.createImageSource(response.result as ArrayBuffer);
    try {
      const options: image.DecodingOptions = {
        desiredSize: { width: AVATAR_DECODE_SIZE, height: AVATAR_DECODE_SIZE },
        desiredPixelFormat: image.PixelMapFormat.RGB_888
      };
      return await source.createPixelMap(options);
    } finally {
      await source.release();
    }
  } catch {
    return null;
  } finally {
    request.destroy();
  }
}

/**
 * 下载并解码用户头像为 PixelMap，按 URI 缓存在内存中。
 * 主题切换触发页面重绘时直接复用已解码位图，避免远程 Image 重新加载导致头像闪一下。
 */
export function loadUserAvatarPixelMap(uri: string): Promise<image.PixelMap | null> {
  if (uri.length === 0) {
    return Promise.resolve(null);
  }
  if (uri === cachedUri && cachedPixelMap !== undefined) {
    return Promise.resolve(cachedPixelMap);
  }
  if (uri === pendingUri && pendingPromise !== undefined) {
    return pendingPromise;
  }
  pendingUri = uri;
  const promise: Promise<image.PixelMap | null> = fetchAvatarPixelMap(uri).then(
    (pixelMap: image.PixelMap | null): image.PixelMap | null => {
      if (pixelMap !== null) {
        if (cachedPixelMap !== undefined && (cachedUri !== uri || cachedPixelMap !== pixelMap)) {
          releaseQuietly(cachedPixelMap);
        }
        cachedUri = uri;
        cachedPixelMap = pixelMap;
      }
      if (pendingPromise === promise) {
        pendingPromise = undefined;
        pendingUri = '';
      }
      return pixelMap;
    }
  );
  pendingPromise = promise;
  return promise;
}
