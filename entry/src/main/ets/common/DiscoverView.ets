import { common } from '@kit.AbilityKit';
import { DiscoverCategory, DiscoverPlace, discoverCategoryIcon } from './DiscoverPlaces';
import { DiscoverPlaceDto } from './DiscoverDto';
import { resolveSelectedPlaceId } from './DiscoverRepository';

/** 发现页展示模型：本地回退数据与远程 DTO 统一转换后的字段（均为可直接展示的字符串/资源）。 */
export class DiscoverPlaceView {
  readonly id: string;
  readonly name: string;
  readonly summary: string;
  readonly category: DiscoverCategory;
  readonly icon: Resource;
  readonly distanceText: string;
  readonly source: string;
  readonly savedAt: number;
  readonly image?: ResourceStr;
  readonly distanceMeters?: number;
  readonly hotRank?: number;

  constructor(id: string, name: string, summary: string, category: DiscoverCategory,
    icon: Resource, distanceText: string, image?: ResourceStr, distanceMeters?: number, hotRank?: number,
    source: string = 'online', savedAt: number = 0) {
    this.source = source;
    this.savedAt = savedAt;
    this.id = id;
    this.name = name;
    this.summary = summary;
    this.category = category;
    this.icon = icon;
    this.distanceText = distanceText;
    if (image !== undefined) {
      this.image = image;
    }
    this.distanceMeters = distanceMeters;
    this.hotRank = hotRank;
  }
}

/** 距离文案：<1000 米显示「距你约 N 米」，>=1000 米显示「距你约 X 公里」（最多 1 位小数，去 .0）。 */
export function formatDistanceText(distanceMeters?: number): string {
  if (distanceMeters === undefined || !Number.isFinite(distanceMeters) || distanceMeters <= 0) {
    return '';
  }
  if (distanceMeters < 1000) {
    return `距你约 ${Math.round(distanceMeters)} 米`;
  }
  const kmText: string = (Math.round(distanceMeters / 100) / 10).toFixed(1);
  const trimmed: string = kmText.endsWith('.0') ? kmText.substring(0, kmText.length - 2) : kmText;
  return `距你约 ${trimmed} 公里`;
}

/** 热度文案：「城市热度第 N 位」；缺省或非法返回空字符串。 */
export function formatHotRankText(hotRank?: number): string {
  if (hotRank === undefined || !Number.isFinite(hotRank) || !Number.isInteger(hotRank) || hotRank < 1) {
    return '';
  }
  return `城市热度第 ${hotRank} 位`;
}

/** 读取资源文案（含 Resource.params 格式化参数，如 discover_hot_rank 的 %d）；缺失或失败返回空字符串。 */
function safeString(res: Resource, context: common.Context): string {
  try {
    const args: Array<string | number> = [];
    if (res.params !== undefined) {
      for (let i = 0; i < res.params.length; i++) {
        const param: string | number = res.params[i];
        if (typeof param === 'string' || typeof param === 'number') {
          args.push(param);
        }
      }
    }
    return context.resourceManager.getStringSync(res.id, ...args);
  } catch {
    return '';
  }
}

/** 本地 DiscoverPlace（Resource 字段）→ View：经 context.resourceManager 取文案，image 保留本地资源。 */
export function viewFromLocal(local: DiscoverPlace, context: common.Context): DiscoverPlaceView {
  return new DiscoverPlaceView(
    local.id,
    safeString(local.name, context),
    safeString(local.summary, context),
    local.category,
    discoverCategoryIcon(local.category),
    '',
    local.image,
    undefined,
    undefined,
    'local'
  );
}

/** 远程 DTO → View：字符串直接使用；imageUrl 作为 image（缺省不赋值）；hotRank 可选。 */
export function viewFromDto(dto: DiscoverPlaceDto, hotRank?: number, savedAt?: number): DiscoverPlaceView {
  return new DiscoverPlaceView(
    dto.id,
    dto.name,
    dto.summary ?? '',
    dto.category,
    discoverCategoryIcon(dto.category),
    formatDistanceText(dto.distanceMeters),
    dto.imageUrl,
    dto.distanceMeters,
    dto.hotRank ?? hotRank,
    savedAt === undefined ? 'online' : 'cached',
    savedAt ?? 0
  );
}

export function discoverSourceLabel(place: DiscoverPlaceView): Resource {
  if (place.source === 'local') {
    return $r('app.string.discover_sample');
  }
  if (place.source === 'online') {
    return $r('app.string.discover_online');
  }
  if (!Number.isFinite(place.savedAt) || place.savedAt <= 0) {
    return $r('app.string.discover_cache_unknown');
  }
  const date: Date = new Date(place.savedAt);
  if (Number.isNaN(date.getTime())) {
    return $r('app.string.discover_cache_unknown');
  }
  const month: string = (date.getMonth() + 1).toString().padStart(2, '0');
  const day: string = date.getDate().toString().padStart(2, '0');
  const hours: string = date.getHours().toString().padStart(2, '0');
  const minutes: string = date.getMinutes().toString().padStart(2, '0');
  const timeText: string = `${month}-${day} ${hours}:${minutes}`;
  return $r('app.string.discover_cached', timeText);
}

/** 应用某栏 View 加载结果：places 为应用后的列表，selectedId 为新选中项 id。 */
export interface DiscoverViewApplyResult {
  places: DiscoverPlaceView[];
  selectedId: string | undefined;
}

/**
 * 与仓库 applyDiscoverColumnLoad 同语义的 View 版：
 * 只有 requestId === latestRequestId 才应用新列表；过期结果原样保留旧数据与旧选中 id。
 */
export function applyDiscoverViewLoad(currentPlaces: DiscoverPlaceView[],
  currentSelectedId: string | undefined, nextPlaces: DiscoverPlaceView[],
  requestId: number, latestRequestId: number): DiscoverViewApplyResult {
  if (requestId !== latestRequestId) {
    return { places: currentPlaces, selectedId: currentSelectedId };
  }
  const selectedId: string | undefined = resolveSelectedPlaceId(
    currentSelectedId,
    nextPlaces.map((place: DiscoverPlaceView): string => place.id)
  );
  return { places: nextPlaces, selectedId: selectedId };
}
