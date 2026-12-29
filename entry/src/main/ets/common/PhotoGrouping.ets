import { common } from '@kit.AbilityKit';
import {
  PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME, PhotoGroup, TravelPhoto, belongsToPhotoDimension
} from './TravelLibrary';
import {
  parseCoordinates, placeLabelOf, resolveThemeGroups,
  THEME_BASIS_CITY, THEME_BASIS_HOLIDAY, THEME_BASIS_TRIP, UNGROUPED_LABEL
} from './ThemeRules';

export { PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME } from './TravelLibrary';

// 「地点」维度两个兜底分组的稳定 key：值即资源名，展示经 photoGroupTitle()/photoGroupA11yName() 映射。
export const PLACE_GROUP_UNKNOWN: string = 'home_place_unknown';
export const PLACE_GROUP_OTHER: string = 'home_place_other';

/** 「地点」维度分组名：可读标签优先；坐标无效归「未标注地点」，离线表未命中归「其他地点」。 */
export function placeGroupName(place: string): string {
  if (parseCoordinates(place) === null) {
    return PLACE_GROUP_UNKNOWN;
  }
  const label: string = placeLabelOf(place);
  return label === '' ? PLACE_GROUP_OTHER : label;
}

/**
 * 地点分组排序等级：普通地点 0（名称升序）、其他地点 1（固定倒数第二）、未标注地点 2（固定置底）。
 */
function placeGroupRank(name: string): number {
  if (name === PLACE_GROUP_UNKNOWN) {
    return 2;
  }
  if (name === PLACE_GROUP_OTHER) {
    return 1;
  }
  return 0;
}

/**
 * 生成指定维度的影像库分组（首页与写信页影像库共用单一真源）：
 * 时间按拍摄日期倒序；地点按名称升序且「其他地点」固定倒数第二、「未标注地点」固定置底；
 * 主题直接复用 ThemeRules.resolveThemeGroups（按行程/城市·景点/节假日·节气依据）。
 */
export function resolvePhotoGroups(photos: TravelPhoto[], dim: number): PhotoGroup[] {
  if (dim === PHOTO_DIM_THEME) {
    return resolveThemeGroups(photos);
  }
  const groupsByName: Map<string, PhotoGroup> = new Map<string, PhotoGroup>();
  for (const photo of photos) {
    if (!belongsToPhotoDimension(photo, dim)) continue;
    const name: string = photo.importTarget?.name ??
      (dim === PHOTO_DIM_PLACE ? placeGroupName(photo.place) : photo.takenDate);
    const group: PhotoGroup | undefined = groupsByName.get(name);
    if (group === undefined) {
      groupsByName.set(name, { name, photos: [photo], basisId: '', showBasisHeader: false });
    } else {
      group.photos.push(photo);
    }
  }
  return Array.from(groupsByName.values()).sort((left: PhotoGroup, right: PhotoGroup): number => {
    if (dim === PHOTO_DIM_PLACE) {
      // 「其他地点」固定倒数第二，「未标注地点」固定排在「地点」页最底部，其余分组按名称升序。
      const leftRank: number = placeGroupRank(left.name);
      const rightRank: number = placeGroupRank(right.name);
      if (leftRank !== rightRank) {
        return leftRank - rightRank;
      }
    }
    return dim === PHOTO_DIM_TIME ? right.name.localeCompare(left.name) : left.name.localeCompare(right.name);
  });
}

export function themeBasisTitle(basisId: string): ResourceStr {
  if (basisId === THEME_BASIS_TRIP) {
    return $r('app.string.home_theme_basis_trip');
  }
  if (basisId === THEME_BASIS_CITY) {
    return $r('app.string.home_theme_basis_city');
  }
  if (basisId === THEME_BASIS_HOLIDAY) {
    return $r('app.string.home_theme_basis_holiday');
  }
  return '';
}

export function photoGroupTitle(group: PhotoGroup, dim: number): ResourceStr {
  if (dim === PHOTO_DIM_THEME && group.name === UNGROUPED_LABEL) {
    return $r('app.string.home_theme_ungrouped');
  }
  if (dim === PHOTO_DIM_PLACE && group.name === PLACE_GROUP_UNKNOWN) {
    return $r('app.string.home_place_unknown');
  }
  if (dim === PHOTO_DIM_PLACE && group.name === PLACE_GROUP_OTHER) {
    return $r('app.string.home_place_other');
  }
  return group.name;
}

/** 分组名字符串（无障碍文案用；兜底分组走资源字符串）。 */
export function photoGroupA11yName(group: PhotoGroup, dim: number,
  context: common.UIAbilityContext | undefined): string {
  if (dim === PHOTO_DIM_PLACE && (group.name === PLACE_GROUP_UNKNOWN || group.name === PLACE_GROUP_OTHER)) {
    const res: Resource = group.name === PLACE_GROUP_UNKNOWN ?
      $r('app.string.home_place_unknown') : $r('app.string.home_place_other');
    return context === undefined ? '' : context.resourceManager.getStringSync(res.id);
  }
  return group.name;
}

export function photoGroupKey(group: PhotoGroup, index: number): string {
  return `${group.basisId}:${group.name}:${index}`;
}
