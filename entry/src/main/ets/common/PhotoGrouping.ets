import { common } from '@kit.AbilityKit';
import {
  PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME, PhotoGroup, TravelPhoto, belongsToPhotoDimension,
  PhotoImportTarget, copyTravelPhotoRecord
} from './TravelLibrary';
import {
  parseCoordinates, placeLabelOf, resolveThemeGroups, syncTripTargets, customTripLabel,
  builtinHolidayLabels, builtinPlaceLabels, builtinSpotLabels, compareThemeLabels,
  THEME_BASIS_CITY, THEME_BASIS_HOLIDAY, THEME_BASIS_TRIP, UNGROUPED_LABEL
} from './ThemeRules';

export { PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME } from './TravelLibrary';

// 「地点」维度两个兜底分组的稳定 key：值即资源名，展示经 photoGroupTitle()/photoGroupA11yName() 映射。
export const PLACE_GROUP_UNKNOWN: string = 'home_place_unknown';
export const PLACE_GROUP_OTHER: string = 'home_place_other';

const PLACE_LABEL_SEPARATOR: string = '·';

/** 自定义导入「地点」二级目标：区县；城市级兜底（香港/澳门/台湾城市或自定义城市）cityOnly=true。 */
export interface PlaceDistrictTarget {
  /** 完整目标分组名：`城市·区县`；城市级目标就是城市名。 */
  name: string;
  /** 区县展示名；cityOnly 时为空串（由 UI 显示「全市」）。 */
  district: string;
  cityOnly: boolean;
  photos: TravelPhoto[];
}

/** 自定义导入「地点」一级城市目标：包含该城市全部区县及汇总照片数。 */
export interface PlaceCityTarget {
  city: string;
  districts: PlaceDistrictTarget[];
  photoCount: number;
}

interface PlaceLabelParts {
  city: string;
  district: string;
  cityOnly: boolean;
}

function splitPlaceTargetName(name: string): PlaceLabelParts {
  const dot: number = name.indexOf(PLACE_LABEL_SEPARATOR);
  if (dot <= 0 || dot >= name.length - 1) {
    return { city: name, district: '', cityOnly: true };
  }
  return {
    city: name.slice(0, dot),
    district: name.slice(dot + 1),
    cityOnly: false
  };
}

/** 二级界面展示用区县名：`城市·区县` 去掉城市前缀；城市级目标返回空串。 */
export function placeDistrictLabel(city: string, targetName: string): string {
  if (targetName === city) {
    return '';
  }
  const prefix: string = city + PLACE_LABEL_SEPARATOR;
  return targetName.startsWith(prefix) ? targetName.slice(prefix.length) : targetName;
}

function ensurePlaceDistricts(cityMap: Map<string, Map<string, PlaceDistrictTarget>>,
  city: string): Map<string, PlaceDistrictTarget> {
  let districts: Map<string, PlaceDistrictTarget> | undefined = cityMap.get(city);
  if (districts === undefined) {
    districts = new Map<string, PlaceDistrictTarget>();
    cityMap.set(city, districts);
  }
  return districts;
}

/**
 * 地点自定义导入一级/二级结构：内置全量地点标签（按城市分组）＋已有地点分组。
 * 城市按名称升序，区县按完整目标名升序；`其他地点/未标注地点` 由 resolvePlaceFallbackTargets 单独返回。
 */
export function resolvePlaceCityTargets(photos: TravelPhoto[]): PlaceCityTarget[] {
  const cityMap: Map<string, Map<string, PlaceDistrictTarget>> = new Map<string, Map<string, PlaceDistrictTarget>>();
  for (const label of builtinPlaceLabels()) {
    const parts: PlaceLabelParts = splitPlaceTargetName(label);
    const districts: Map<string, PlaceDistrictTarget> = ensurePlaceDistricts(cityMap, parts.city);
    if (!districts.has(label)) {
      districts.set(label, {
        name: label,
        district: parts.district,
        cityOnly: parts.cityOnly,
        photos: []
      });
    }
  }
  for (const group of resolvePhotoGroups(photos, PHOTO_DIM_PLACE)) {
    if (group.name === PLACE_GROUP_OTHER || group.name === PLACE_GROUP_UNKNOWN) {
      continue;
    }
    const parts: PlaceLabelParts = splitPlaceTargetName(group.name);
    const districts: Map<string, PlaceDistrictTarget> = ensurePlaceDistricts(cityMap, parts.city);
    const target: PlaceDistrictTarget | undefined = districts.get(group.name);
    if (target === undefined) {
      districts.set(group.name, {
        name: group.name,
        district: parts.district,
        cityOnly: parts.cityOnly,
        photos: group.photos
      });
    } else {
      target.photos = group.photos;
    }
  }
  const cities: PlaceCityTarget[] = [];
  const cityNames: string[] = Array.from(cityMap.keys());
  for (const city of cityNames) {
    const districtMap: Map<string, PlaceDistrictTarget> | undefined = cityMap.get(city);
    const districts: PlaceDistrictTarget[] = districtMap === undefined ?
      [] : Array.from(districtMap.values());
    districts.sort((left: PlaceDistrictTarget, right: PlaceDistrictTarget): number =>
      left.name.localeCompare(right.name));
    let photoCount: number = 0;
    for (const district of districts) {
      photoCount += district.photos.length;
    }
    cities.push({ city, districts, photoCount });
  }
  cities.sort((left: PlaceCityTarget, right: PlaceCityTarget): number => left.city.localeCompare(right.city));
  return cities;
}

/** 每个城市都可选全市，包括首次只创建了区县的自定义城市。 */
export function districtGroups(city: string, cities: PlaceCityTarget[]): PhotoGroup[] {
  const targets: PhotoGroup[] = [{ name: city, photos: [], basisId: '', showBasisHeader: false }];
  const existing = cities.find((item: PlaceCityTarget): boolean => item.city === city);
  if (existing !== undefined) {
    for (const district of existing.districts) {
      if (district.cityOnly) targets[0].photos = district.photos;
      else targets.push({ name: district.name, photos: district.photos, basisId: '', showBasisHeader: false });
    }
  }
  return targets;
}

export function validPlaceInput(name: string): boolean {
  const value = name.trim();
  return value.length > 0 && !value.includes(PLACE_LABEL_SEPARATOR) &&
    value !== PLACE_GROUP_OTHER && value !== PLACE_GROUP_UNKNOWN;
}

/** 地点自定义导入底部的「其他地点 / 未标注地点」兜底目标（含已有照片）。 */
export function resolvePlaceFallbackTargets(photos: TravelPhoto[]): PhotoGroup[] {
  const existing: Map<string, PhotoGroup> = new Map<string, PhotoGroup>();
  for (const group of resolvePhotoGroups(photos, PHOTO_DIM_PLACE)) {
    if (group.name === PLACE_GROUP_OTHER || group.name === PLACE_GROUP_UNKNOWN) {
      existing.set(group.name, group);
    }
  }
  const fallbacks: PhotoGroup[] = [];
  for (const name of [PLACE_GROUP_OTHER, PLACE_GROUP_UNKNOWN]) {
    const group: PhotoGroup | undefined = existing.get(name);
    fallbacks.push({
      name,
      photos: group === undefined ? [] : group.photos,
      basisId: '',
      showBasisHeader: false
    });
  }
  return fallbacks;
}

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

/** 地点分组排序：普通地点按名称升序，「其他地点」倒数第二，「未标注地点」置底（列表与自定义导入目标共用）。 */
function comparePlaceGroupNames(left: string, right: string): number {
  const leftRank: number = placeGroupRank(left);
  const rightRank: number = placeGroupRank(right);
  if (leftRank !== rightRank) {
    return leftRank - rightRank;
  }
  return left.localeCompare(right);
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
      return comparePlaceGroupNames(left.name, right.name);
    }
    return dim === PHOTO_DIM_TIME ? right.name.localeCompare(left.name) : left.name.localeCompare(right.name);
  });
}

/** 全选和空态只依据实际展示的分组，主题多次命中时按 ID 去重。 */
export function visibleGroupPhotos(groups: PhotoGroup[]): TravelPhoto[] {
  const byId = new Map<string, TravelPhoto>();
  for (const group of groups) {
    for (const photo of group.photos) byId.set(photo.id, photo);
  }
  return Array.from(byId.values());
}

export function reclassifyPhotos(current: TravelPhoto[], ids: Set<string>,
  target?: PhotoImportTarget): TravelPhoto[] {
  let found = 0;
  const next = current.map((photo: TravelPhoto): TravelPhoto => {
    const copy = copyTravelPhotoRecord(photo);
    if (ids.has(copy.id)) {
      copy.importTarget = target;
      found++;
    }
    return copy;
  });
  if (ids.size === 0 || found !== ids.size) throw new Error('Selection changed');
  syncTripTargets(current, next);
  return next;
}

/**
 * 自定义导入的目标分组：已有分组（含照片数与照片）＋ 规则内置的全量分组。
 * - 地点：全部内置地点标签 + 「其他地点 / 未标注地点」兜底分组，并保留已有分组（含旧手动归类）。
 * - 主题：按行程（仅已有分组，非内置）、城市/景点（POIS 全量）、节假日/节气（内置表覆盖年份）顺序输出，
 *   同时保留已有分组（如超出内置年份范围的历史手动分组）。
 * - 没有照片的内置分组 photos 为空数组，选中导入后由 importTarget 生成分组。
 * 与 resolvePhotoGroups 共用排序规则，保证目标列表顺序与首页分组一致。
 */
export function resolveCustomImportTargets(photos: TravelPhoto[], dimension: number): PhotoGroup[] {
  if (dimension === PHOTO_DIM_PLACE) {
    return resolvePlaceImportTargets(photos);
  }
  if (dimension === PHOTO_DIM_THEME) {
    return resolveThemeImportTargets(photos);
  }
  return resolvePhotoGroups(photos, dimension);
}

function resolvePlaceImportTargets(photos: TravelPhoto[]): PhotoGroup[] {
  const existing: Map<string, PhotoGroup> = new Map<string, PhotoGroup>();
  for (const group of resolvePhotoGroups(photos, PHOTO_DIM_PLACE)) {
    existing.set(group.name, group);
  }
  const names: Set<string> = new Set<string>();
  for (const name of Array.from(existing.keys())) {
    names.add(name);
  }
  for (const label of builtinPlaceLabels()) {
    names.add(label);
  }
  names.add(PLACE_GROUP_OTHER);
  names.add(PLACE_GROUP_UNKNOWN);
  const groups: PhotoGroup[] = [];
  for (const name of Array.from(names.values())) {
    const existingGroup: PhotoGroup | undefined = existing.get(name);
    const groupPhotos: TravelPhoto[] = existingGroup === undefined ? [] : existingGroup.photos;
    groups.push({ name, photos: groupPhotos, basisId: '', showBasisHeader: false });
  }
  groups.sort((left: PhotoGroup, right: PhotoGroup): number => comparePlaceGroupNames(left.name, right.name));
  return groups;
}

const THEME_IMPORT_BASES: string[] = [THEME_BASIS_TRIP, THEME_BASIS_CITY, THEME_BASIS_HOLIDAY];

function resolveThemeImportTargets(photos: TravelPhoto[]): PhotoGroup[] {
  const existing: PhotoGroup[] = resolvePhotoGroups(photos, PHOTO_DIM_THEME);
  const groups: PhotoGroup[] = [];
  for (const basis of THEME_IMPORT_BASES) {
    const names: Set<string> = new Set<string>();
    const photosByName: Map<string, TravelPhoto[]> = new Map<string, TravelPhoto[]>();
    for (const group of existing) {
      if (group.basisId !== basis) {
        continue;
      }
      names.add(group.name);
      photosByName.set(group.name, group.photos);
    }
    if (basis === THEME_BASIS_CITY) {
      for (const label of builtinSpotLabels()) {
        names.add(label);
      }
    } else if (basis === THEME_BASIS_HOLIDAY) {
      for (const label of builtinHolidayLabels()) {
        names.add(label);
      }
    }
    const sortedNames: string[] = Array.from(names.values());
    sortedNames.sort(compareThemeLabels);
    for (const name of sortedNames) {
      groups.push({
        name,
        photos: photosByName.get(name) ?? [],
        basisId: basis,
        showBasisHeader: false
      });
    }
  }
  return groups;
}

/** 只在导入面板拆分目标。行程名可能含日期、空格和「·」，始终按原名处理。 */
function themeParentName(group: PhotoGroup): string {
  if (group.basisId === THEME_BASIS_CITY) return splitPlaceTargetName(group.name).city;
  if (group.basisId === THEME_BASIS_HOLIDAY && /^\d{4} .+/.test(group.name)) return group.name.slice(0, 4);
  // 已有非标准名称仍可进入并按原名选择。
  return group.name;
}

export function themeParentLevel(basis: string, parent: string): boolean {
  return parent === '' && (basis === THEME_BASIS_CITY || basis === THEME_BASIS_HOLIDAY);
}

/** 一级和中间层仅用于导航，汇总张数按照片 ID 去重。叶子保留完整分组名与依据。 */
export function themeImportLevel(targets: PhotoGroup[], basis: string, parent: string): PhotoGroup[] {
  if (basis === '') {
    return THEME_IMPORT_BASES.map((id: string): PhotoGroup => {
      const photos = visibleGroupPhotos(targets.filter((group: PhotoGroup): boolean => group.basisId === id));
      return { name: id, basisId: id, photos, showBasisHeader: false };
    });
  }
  const matching = targets.filter((group: PhotoGroup): boolean => group.basisId === basis);
  if (basis === THEME_BASIS_TRIP) return matching;
  if (parent !== '') {
    return matching.filter((group: PhotoGroup): boolean => themeParentName(group) === parent);
  }
  const branches = new Map<string, PhotoGroup[]>();
  for (const group of matching) {
    const name = themeParentName(group);
    const children = branches.get(name);
    if (children === undefined) branches.set(name, [group]);
    else children.push(group);
  }
  const rows: PhotoGroup[] = [];
  for (const name of Array.from(branches.keys())) {
    rows.push({ name, basisId: basis, photos: visibleGroupPhotos(branches.get(name) ?? []), showBasisHeader: false });
  }
  rows.sort((left: PhotoGroup, right: PhotoGroup): number => left.name.localeCompare(right.name));
  return rows;
}

export function themeLeafLabel(group: PhotoGroup, parent: string): string {
  if (parent === '' || group.basisId === THEME_BASIS_TRIP) return group.name;
  const prefix = parent + (group.basisId === THEME_BASIS_CITY ? PLACE_LABEL_SEPARATOR : ' ');
  return group.name.startsWith(prefix) ? group.name.slice(prefix.length) : group.name;
}

/** 手动输入与内置规则使用相同键，重名时合并，不创建新的主题依据。 */
export function themeInputName(basis: string, parent: string, input: string,
  startDate: string = '', endDate: string = ''): string {
  const value = input.trim();
  if (!value || value === UNGROUPED_LABEL) return '';
  if (basis === THEME_BASIS_TRIP) return customTripLabel(startDate, endDate, value);
  if (basis === THEME_BASIS_CITY) {
    if (!validPlaceInput(value)) return '';
    return parent === '' ? value : parent + PLACE_LABEL_SEPARATOR + value;
  }
  if (basis !== THEME_BASIS_HOLIDAY) return '';
  if (parent === '') return /^[1-9]\d{3}$/.test(value) ? value : '';
  return parent + ' ' + value;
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
