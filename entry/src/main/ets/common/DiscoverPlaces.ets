/**
 * 发现页「附近 / 本城市热门」推荐数据。
 * 本地模拟数据，不发起网络请求；刷新即重新取一批（模拟内容更新）。
 */

/** 推荐内容类别：公园 / 博物馆 / 地标建筑 / 景区 / 美食打卡点。 */
export type DiscoverCategory = 'park' | 'museum' | 'landmark' | 'scenic' | 'food';

/** 发现页单条推荐。image 缺省表示暂无对应图片资源，上半区域显示占位。
 *  distanceMeters 供「附近」按距离升序排序，hotRank 供「本城市热门」按热度排名升序排序；
 *  展示仍用 distance 资源（距你约 X / 城市热度第 X 位）。 */
export class DiscoverPlace {
  readonly id: string;
  readonly name: Resource;
  readonly summary: Resource;
  readonly category: DiscoverCategory;
  readonly icon: Resource;
  readonly distance: Resource;
  readonly image?: Resource;
  readonly distanceMeters?: number;
  readonly hotRank?: number;

  constructor(id: string, name: Resource, summary: Resource, category: DiscoverCategory,
    icon: Resource, distance: Resource, image?: Resource, distanceMeters?: number, hotRank?: number) {
    this.id = id;
    this.name = name;
    this.summary = summary;
    this.category = category;
    this.icon = icon;
    this.distance = distance;
    this.image = image;
    this.distanceMeters = distanceMeters;
    this.hotRank = hotRank;
  }
}

/** 类别对应的中文名资源（单一真源，与 discoverCategoryIcon 同表）。 */
export function discoverCategoryName(category: DiscoverCategory): Resource {
  if (category === 'park') {
    return $r('app.string.discover_category_park');
  }
  if (category === 'museum') {
    return $r('app.string.discover_category_museum');
  }
  if (category === 'landmark') {
    return $r('app.string.discover_category_landmark');
  }
  if (category === 'scenic') {
    return $r('app.string.discover_category_scenic');
  }
  return $r('app.string.discover_category_food');
}

/** 类别对应的系统图标（单一真源，符号名已经 SDK sysResource 校验）。 */
export function discoverCategoryIcon(category: DiscoverCategory): Resource {
  if (category === 'park') {
    return $r('sys.symbol.leaf_fill');
  }
  if (category === 'museum') {
    return $r('sys.symbol.building_fill');
  }
  if (category === 'landmark') {
    return $r('sys.symbol.flag_fill');
  }
  if (category === 'scenic') {
    return $r('sys.symbol.mountain_2_fill');
  }
  return $r('sys.symbol.fork_knife_fill');
}

const NEARBY_PLACES: DiscoverPlace[] = [
  new DiscoverPlace('nearby_riverside_park', $r('app.string.discover_nearby_riverside_park'),
    $r('app.string.discover_nearby_riverside_park_summary'), 'park',
    discoverCategoryIcon('park'), $r('app.string.discover_distance_500m'),
    $r('app.media.discover_riverside'), 500),
  new DiscoverPlace('nearby_city_museum', $r('app.string.discover_nearby_city_museum'),
    $r('app.string.discover_nearby_city_museum_summary'), 'museum',
    discoverCategoryIcon('museum'), $r('app.string.discover_distance_1km'),
    $r('app.media.discover_mountain_snow'), 1000),
  new DiscoverPlace('nearby_old_gate', $r('app.string.discover_nearby_old_gate'),
    $r('app.string.discover_nearby_old_gate_summary'), 'landmark',
    discoverCategoryIcon('landmark'), $r('app.string.discover_distance_800m'),
    $r('app.media.discover_valley_cloud'), 800),
  new DiscoverPlace('nearby_lakeside_scenic', $r('app.string.discover_nearby_lakeside_scenic'),
    $r('app.string.discover_nearby_lakeside_scenic_summary'), 'scenic',
    discoverCategoryIcon('scenic'), $r('app.string.discover_distance_2km'),
    $r('app.media.discover_lake_autumn'), 2000),
  new DiscoverPlace('nearby_snack_street', $r('app.string.discover_nearby_snack_street'),
    $r('app.string.discover_nearby_snack_street_summary'), 'food',
    discoverCategoryIcon('food'), $r('app.string.discover_distance_600m'),
    $r('app.media.discover_peak_blue'), 600),
  new DiscoverPlace('nearby_botanic_garden', $r('app.string.discover_nearby_botanic_garden'),
    $r('app.string.discover_nearby_botanic_garden_summary'), 'park',
    discoverCategoryIcon('park'), $r('app.string.discover_distance_3km'),
    $r('app.media.discover_mountain_forest'), 3000),
  new DiscoverPlace('nearby_railway_museum', $r('app.string.discover_nearby_railway_museum'),
    $r('app.string.discover_nearby_railway_museum_summary'), 'museum',
    discoverCategoryIcon('museum'), $r('app.string.discover_distance_4km'),
    $r('app.media.discover_lake_reflect'), 4000),
  new DiscoverPlace('nearby_tv_tower', $r('app.string.discover_nearby_tv_tower'),
    $r('app.string.discover_nearby_tv_tower_summary'), 'landmark',
    discoverCategoryIcon('landmark'), $r('app.string.discover_distance_5km'),
    $r('app.media.discover_lake_clear'), 5000),
  new DiscoverPlace('nearby_wetland_park', $r('app.string.discover_nearby_wetland_park'),
    $r('app.string.discover_nearby_wetland_park_summary'), 'scenic',
    discoverCategoryIcon('scenic'), $r('app.string.discover_distance_6km'),
    $r('app.media.discover_valley_cloud'), 6000),
  new DiscoverPlace('nearby_night_market', $r('app.string.discover_nearby_night_market'),
    $r('app.string.discover_nearby_night_market_summary'), 'food',
    discoverCategoryIcon('food'), $r('app.string.discover_distance_1_5km'),
    $r('app.media.discover_peak_blue'), 1500),
];

const CITY_HOT_PLACES: DiscoverPlace[] = [
  new DiscoverPlace('hot_central_museum', $r('app.string.discover_hot_central_museum'),
    $r('app.string.discover_hot_central_museum_summary'), 'museum',
    discoverCategoryIcon('museum'), $r('app.string.discover_hot_rank', 1),
    $r('app.media.discover_mountain_snow'), undefined, 1),
  new DiscoverPlace('hot_riverside_scenic', $r('app.string.discover_hot_riverside_scenic'),
    $r('app.string.discover_hot_riverside_scenic_summary'), 'scenic',
    discoverCategoryIcon('scenic'), $r('app.string.discover_hot_rank', 2),
    $r('app.media.discover_riverside'), undefined, 2),
  new DiscoverPlace('hot_old_town', $r('app.string.discover_hot_old_town'),
    $r('app.string.discover_hot_old_town_summary'), 'landmark',
    discoverCategoryIcon('landmark'), $r('app.string.discover_hot_rank', 3),
    $r('app.media.discover_valley_cloud'), undefined, 3),
  new DiscoverPlace('hot_botanic_park', $r('app.string.discover_hot_botanic_park'),
    $r('app.string.discover_hot_botanic_park_summary'), 'park',
    discoverCategoryIcon('park'), $r('app.string.discover_hot_rank', 4),
    $r('app.media.discover_mountain_forest'), undefined, 4),
  new DiscoverPlace('hot_food_street', $r('app.string.discover_hot_food_street'),
    $r('app.string.discover_hot_food_street_summary'), 'food',
    discoverCategoryIcon('food'), $r('app.string.discover_hot_rank', 5),
    $r('app.media.discover_peak_blue'), undefined, 5),
  new DiscoverPlace('hot_art_museum', $r('app.string.discover_hot_art_museum'),
    $r('app.string.discover_hot_art_museum_summary'), 'museum',
    discoverCategoryIcon('museum'), $r('app.string.discover_hot_rank', 6),
    $r('app.media.discover_lake_autumn'), undefined, 6),
  new DiscoverPlace('hot_mountain_scenic', $r('app.string.discover_hot_mountain_scenic'),
    $r('app.string.discover_hot_mountain_scenic_summary'), 'scenic',
    discoverCategoryIcon('scenic'), $r('app.string.discover_hot_rank', 7),
    $r('app.media.discover_mountain_forest'), undefined, 7),
  new DiscoverPlace('hot_memory_factory', $r('app.string.discover_hot_memory_factory'),
    $r('app.string.discover_hot_memory_factory_summary'), 'landmark',
    discoverCategoryIcon('landmark'), $r('app.string.discover_hot_rank', 8),
    $r('app.media.discover_lake_reflect'), undefined, 8),
  new DiscoverPlace('hot_lakeside_park', $r('app.string.discover_hot_lakeside_park'),
    $r('app.string.discover_hot_lakeside_park_summary'), 'park',
    discoverCategoryIcon('park'), $r('app.string.discover_hot_rank', 9),
    $r('app.media.discover_lake_clear'), undefined, 9),
  new DiscoverPlace('hot_tearoom_lane', $r('app.string.discover_hot_tearoom_lane'),
    $r('app.string.discover_hot_tearoom_lane_summary'), 'food',
    discoverCategoryIcon('food'), $r('app.string.discover_hot_rank', 10),
    $r('app.media.discover_peak_blue'), undefined, 10),
];

/** 每批展示的条数（两列网格固定 3 行 = 6 个）。 */
const DISCOVER_BATCH_SIZE: number = 6;
/** 每次刷新的轮换步长；必须小于批次条数，否则批次起点恒为 0、刷新后内容不变。 */
const DISCOVER_ROTATE_STEP: number = 4;

/** 「附近」有序列表：按 distanceMeters 升序（模块加载时排序一次）。 */
const NEARBY_PLACES_BY_DISTANCE: DiscoverPlace[] = NEARBY_PLACES.slice().sort(
  (a: DiscoverPlace, b: DiscoverPlace): number => (a.distanceMeters ?? 0) - (b.distanceMeters ?? 0));

/** 「本城市热门」有序列表：按 hotRank 升序（模块加载时排序一次）。 */
const CITY_HOT_PLACES_BY_RANK: DiscoverPlace[] = CITY_HOT_PLACES.slice().sort(
  (a: DiscoverPlace, b: DiscoverPlace): number => (a.hotRank ?? 0) - (b.hotRank ?? 0));

/** 附近推荐（距离升序）。 */
export function nearbyPlaces(): DiscoverPlace[] {
  return NEARBY_PLACES_BY_DISTANCE;
}

/** 本城市热门推荐（热度排名升序）。 */
export function cityHotPlaces(): DiscoverPlace[] {
  return CITY_HOT_PLACES_BY_RANK;
}

/** 按刷新批次取一批推荐（本地模拟，不发起网络请求）。 */
export function discoverPlacesForBatch(columnIndex: number, revision: number): DiscoverPlace[] {
  const pool: DiscoverPlace[] = columnIndex === 0 ? nearbyPlaces() : cityHotPlaces();
  if (pool.length === 0) {
    return [];
  }
  const start: number = (Math.max(revision, 0) * DISCOVER_ROTATE_STEP) % pool.length;
  const batch: DiscoverPlace[] = [];
  for (let offset = 0; offset < DISCOVER_BATCH_SIZE && offset < pool.length; offset++) {
    batch.push(pool[(start + offset) % pool.length]);
  }
  return batch;
}

