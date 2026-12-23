import { DiscoverCategory } from './DiscoverPlaces';

/** 发现页统一地点 DTO（由百度 Place API 2.0 响应映射而来，供仓库/展示层使用）。 */
export interface DiscoverPlaceDto {
  /** 百度 uid */
  id: string;
  name: string;
  /** 无简介时缺省 */
  summary?: string;
  /** 映射后的五类；未知归 park 兜底 */
  category: DiscoverCategory;
  distanceMeters?: number;
  /** 百度 detail_info.overall_rating（评分）；缺省/非法时忽略 */
  rating?: number;
  /** 本城热门排序后生成（Task 7 仓库层负责，本层不排序） */
  hotRank?: number;
  /** 百度接口通常不返回图片；缺省（远程加载器会用静态图兜底填充） */
  imageUrl?: string;
  /** 百度 location.lat（BD-09 纬度）；缺省/非法时忽略 */
  latitude?: number;
  /** 百度 location.lng（BD-09 经度）；缺省/非法时忽略 */
  longitude?: number;
}
