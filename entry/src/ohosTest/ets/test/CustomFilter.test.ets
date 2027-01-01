import { describe, it, expect } from '@ohos/hypium';
import {
  TravelPhoto, PhotoGroup, PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME
} from '../../../main/ets/common/TravelLibrary';
import {
  PhotoFilterTarget, resolveTimeFilterYears, resolveTimeFilterMonths, resolveTimeFilterDays,
  isTimeFilterYearRow, resolvePlaceFilterCities, resolvePlaceFilterFallbacks,
  placeFilterDistrictGroups, resolveThemeFilterTargets, themeFilterLevel, themeLeafLabel,
  resolveFilterTargetPhotos, isValidFilterTarget, PlaceCityTarget, PlaceDistrictTarget,
  PLACE_GROUP_OTHER, PLACE_GROUP_UNKNOWN
} from '../../../main/ets/common/PhotoGrouping';
import {
  THEME_BASIS_TRIP, THEME_BASIS_CITY, THEME_BASIS_HOLIDAY
} from '../../../main/ets/common/ThemeRules';

function makePhoto(id: string, takenDate: string, place: string): TravelPhoto {
  return { id, path: '/data/local/tmp/' + id + '.jpg', takenDate, place, theme: '' };
}

function findGroup(groups: PhotoGroup[], basisId: string, name: string): PhotoGroup | undefined {
  return groups.find((group: PhotoGroup): boolean => group.basisId === basisId && group.name === name);
}

function containsPhoto(group: PhotoGroup | undefined, id: string): boolean {
  return group !== undefined && group.photos.some((photo: TravelPhoto): boolean => photo.id === id);
}

function joinedNames(groups: PhotoGroup[]): string {
  return groups.map((group: PhotoGroup): string => group.name).join(',');
}

function idsOfPhotos(photos: TravelPhoto[]): string {
  return photos.map((photo: TravelPhoto): string => photo.id).join(',');
}

export default function customFilterTest() {
  describe('CustomFilterTest', () => {
    it('groupsTimeFilterByYearMonthAndDay', 0, () => {
      const photos: TravelPhoto[] = [
        makePhoto('t1', '2026-10-01', '31.821,117.227'),
        makePhoto('t2', '2026-10-02', '31.821,117.227'),
        makePhoto('t3', '2026-10-15', '31.821,117.227'),
        makePhoto('t4', '2026-09-30', '31.821,117.227'),
        makePhoto('t5', '2025-01-05', '31.821,117.227'),
        makePhoto('unknown', '未知日期', '31.821,117.227')
      ];
      const manualTime = makePhoto('manualTime', '2020-01-01', '31.821,117.227');
      manualTime.importTarget = { dimension: PHOTO_DIM_TIME, name: '2026-08-08', basisId: '' };
      photos.push(manualTime);

      const years: PhotoGroup[] = resolveTimeFilterYears(photos);
      expect(joinedNames(years) === '2026,2025,未知日期').assertTrue();
      const year2026: PhotoGroup | undefined = findGroup(years, '', '2026');
      expect(year2026 !== undefined && year2026.photos.length === 5).assertTrue();
      expect(year2026 !== undefined && containsPhoto(year2026, 'manualTime')).assertTrue();
      const year2025: PhotoGroup | undefined = findGroup(years, '', '2025');
      expect(year2025 !== undefined && year2025.photos.length === 1 &&
        containsPhoto(year2025, 't5')).assertTrue();
      const unknown: PhotoGroup | undefined = findGroup(years, '', '未知日期');
      expect(unknown !== undefined && unknown.photos.length === 1 &&
        containsPhoto(unknown, 'unknown')).assertTrue();
      expect(isTimeFilterYearRow('2026')).assertTrue();
      expect(isTimeFilterYearRow('未知日期')).assertFalse();

      const months: PhotoGroup[] = resolveTimeFilterMonths(photos, '2026');
      expect(joinedNames(months) === '2026-10,2026-09,2026-08').assertTrue();
      const october: PhotoGroup | undefined = findGroup(months, '', '2026-10');
      expect(october !== undefined && october.photos.length === 3).assertTrue();
      const august: PhotoGroup | undefined = findGroup(months, '', '2026-08');
      expect(august !== undefined && containsPhoto(august, 'manualTime')).assertTrue();

      const days: PhotoGroup[] = resolveTimeFilterDays(photos, '2026', '2026-10');
      expect(joinedNames(days) === '2026-10-15,2026-10-02,2026-10-01').assertTrue();
      const day: PhotoGroup | undefined = findGroup(days, '', '2026-10-01');
      expect(day !== undefined && day.photos.length === 1 && containsPhoto(day, 't1')).assertTrue();

      const dayTarget: PhotoFilterTarget = { dimension: PHOTO_DIM_TIME, name: '2026-10-01', basisId: '' };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, dayTarget)) === 't1').assertTrue();
      expect(isValidFilterTarget(photos, dayTarget)).assertTrue();
      const monthTarget: PhotoFilterTarget = { dimension: PHOTO_DIM_TIME, name: '2026-10', basisId: '' };
      expect(resolveFilterTargetPhotos(photos, monthTarget).length === 0).assertTrue();
      expect(isValidFilterTarget(photos, monthTarget)).assertFalse();
      const unknownTarget: PhotoFilterTarget = { dimension: PHOTO_DIM_TIME, name: '未知日期', basisId: '' };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, unknownTarget)) === 'unknown').assertTrue();
    })

    it('groupsPlaceFilterByCityDistrictAndFallbacks', 0, () => {
      const other = makePhoto('other', '2026-10-01', '0,0');
      other.importTarget = { dimension: PHOTO_DIM_PLACE, name: PLACE_GROUP_OTHER, basisId: '' };
      const unknown = makePhoto('unknown', '2026-10-01', '0,0');
      unknown.importTarget = { dimension: PHOTO_DIM_PLACE, name: PLACE_GROUP_UNKNOWN, basisId: '' };
      const hongkong = makePhoto('hongkong', '2026-10-01', '0,0');
      hongkong.importTarget = { dimension: PHOTO_DIM_PLACE, name: '香港', basisId: '' };
      const photos: TravelPhoto[] = [
        makePhoto('bjDongcheng', '2026-10-01', '39.934,116.397'),
        makePhoto('bjHaidian', '2026-10-01', '39.959,116.298'),
        makePhoto('shPudong', '2026-10-01', '31.200,121.750'),
        hongkong,
        other,
        unknown
      ];

      const cities: PlaceCityTarget[] = resolvePlaceFilterCities(photos);
      expect(cities.length === 3).assertTrue();
      const beijing: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '北京');
      expect(beijing !== undefined && beijing.photoCount === 2 && beijing.districts.length === 2).assertTrue();
      const shanghai: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '上海');
      expect(shanghai !== undefined && shanghai.photoCount === 1 && shanghai.districts.length === 1 &&
        shanghai.districts[0].name === '上海·浦东新区').assertTrue();
      const hk: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '香港');
      expect(hk !== undefined && hk.photoCount === 1 && hk.districts.length === 1 &&
        hk.districts[0].cityOnly).assertTrue();
      for (const city of cities) {
        expect(city.photoCount > 0).assertTrue();
        expect(city.districts.every((district: PlaceDistrictTarget): boolean => district.photos.length > 0))
          .assertTrue();
      }

      const fallbacks: PhotoGroup[] = resolvePlaceFilterFallbacks(photos);
      expect(fallbacks.length === 2).assertTrue();
      expect(containsPhoto(findGroup(fallbacks, '', PLACE_GROUP_OTHER), 'other')).assertTrue();
      expect(containsPhoto(findGroup(fallbacks, '', PLACE_GROUP_UNKNOWN), 'unknown')).assertTrue();

      const beijingRows: PhotoGroup[] = placeFilterDistrictGroups('北京', cities);
      expect(beijingRows.length === 3).assertTrue();
      expect(beijingRows[0].name === '北京' && beijingRows[0].photos.length === 2).assertTrue();
      expect(containsPhoto(findGroup(beijingRows, '', '北京·东城区'), 'bjDongcheng')).assertTrue();
      expect(containsPhoto(findGroup(beijingRows, '', '北京·海淀区'), 'bjHaidian')).assertTrue();
      const hkRows: PhotoGroup[] = placeFilterDistrictGroups('香港', cities);
      expect(hkRows.length === 1 && hkRows[0].name === '香港' && hkRows[0].photos.length === 1 &&
        containsPhoto(hkRows[0], 'hongkong')).assertTrue();
      expect(placeFilterDistrictGroups('不存在', cities).length === 0).assertTrue();

      const cityTarget: PhotoFilterTarget = { dimension: PHOTO_DIM_PLACE, name: '北京', basisId: '' };
      const cityPhotos: TravelPhoto[] = resolveFilterTargetPhotos(photos, cityTarget);
      expect(cityPhotos.length === 2 &&
        cityPhotos.some((photo: TravelPhoto): boolean => photo.id === 'bjDongcheng') &&
        cityPhotos.some((photo: TravelPhoto): boolean => photo.id === 'bjHaidian')).assertTrue();
      const districtTarget: PhotoFilterTarget = { dimension: PHOTO_DIM_PLACE, name: '北京·东城区', basisId: '' };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, districtTarget)) === 'bjDongcheng').assertTrue();
      const fallbackTarget: PhotoFilterTarget = {
        dimension: PHOTO_DIM_PLACE, name: PLACE_GROUP_OTHER, basisId: ''
      };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, fallbackTarget)) === 'other').assertTrue();
      const staleTarget: PhotoFilterTarget = { dimension: PHOTO_DIM_PLACE, name: '北京·朝阳区', basisId: '' };
      expect(resolveFilterTargetPhotos(photos, staleTarget).length === 0).assertTrue();
      expect(isValidFilterTarget(photos, staleTarget)).assertFalse();
    })

    it('groupsThemeFilterByTripCitySpotAndHoliday', 0, () => {
      const photos: TravelPhoto[] = [
        makePhoto('tripA', '2026-10-01', '31.821,117.227'),
        makePhoto('tripB', '2026-10-02', '31.821,117.227'),
        makePhoto('spot', '2026-03-15', '33.160,103.880'),
        makePhoto('qingming', '2026-04-05', '30.274,120.155'),
        makePhoto('lichun', '2026-02-04', '未标注地点'),
        makePhoto('spring', '2026-02-17', '未标注地点')
      ];
      const targets: PhotoGroup[] = resolveThemeFilterTargets(photos);
      expect(targets.length > 0).assertTrue();
      expect(targets.every((group: PhotoGroup): boolean => group.photos.length > 0)).assertTrue();

      const tripName: string = '2026-10-01 ~ 2026-10-02 · 合肥';
      const tripTarget: PhotoGroup | undefined = findGroup(targets, THEME_BASIS_TRIP, tripName);
      expect(containsPhoto(tripTarget, 'tripA') && containsPhoto(tripTarget, 'tripB')).assertTrue();
      const spotTarget: PhotoGroup | undefined = findGroup(targets, THEME_BASIS_CITY, '阿坝·九寨沟');
      expect(containsPhoto(spotTarget, 'spot')).assertTrue();
      const springTarget: PhotoGroup | undefined = findGroup(targets, THEME_BASIS_HOLIDAY, '2026 春节');
      expect(containsPhoto(springTarget, 'spring')).assertTrue();

      const root: PhotoGroup[] = themeFilterLevel(targets, '', '');
      expect(root.length === 3).assertTrue();
      expect(root[0].basisId === THEME_BASIS_TRIP && root[0].photos.length === 2).assertTrue();
      expect(root[1].basisId === THEME_BASIS_CITY && containsPhoto(root[1], 'spot')).assertTrue();
      expect(root[2].basisId === THEME_BASIS_HOLIDAY && root[2].photos.length === 5).assertTrue();

      const cityParents: PhotoGroup[] = themeFilterLevel(targets, THEME_BASIS_CITY, '');
      const aba: PhotoGroup | undefined = findGroup(cityParents, THEME_BASIS_CITY, '阿坝');
      expect(aba !== undefined && containsPhoto(aba, 'spot')).assertTrue();
      const cityLeaves: PhotoGroup[] = themeFilterLevel(targets, THEME_BASIS_CITY, '阿坝');
      const spotLeaf: PhotoGroup | undefined = findGroup(cityLeaves, THEME_BASIS_CITY, '阿坝·九寨沟');
      expect(containsPhoto(spotLeaf, 'spot')).assertTrue();
      expect(spotLeaf !== undefined && themeLeafLabel(spotLeaf, '阿坝') === '九寨沟').assertTrue();

      const holidayParents: PhotoGroup[] = themeFilterLevel(targets, THEME_BASIS_HOLIDAY, '');
      expect(holidayParents.length === 1 && holidayParents[0].name === '2026' &&
        holidayParents[0].photos.length === 5).assertTrue();
      const holidayLeaves: PhotoGroup[] = themeFilterLevel(targets, THEME_BASIS_HOLIDAY, '2026');
      expect(containsPhoto(findGroup(holidayLeaves, THEME_BASIS_HOLIDAY, '2026 春节'), 'spring')).assertTrue();
      expect(containsPhoto(findGroup(holidayLeaves, THEME_BASIS_HOLIDAY, '2026 立春'), 'lichun')).assertTrue();
      expect(containsPhoto(findGroup(holidayLeaves, THEME_BASIS_HOLIDAY, '2026 清明'), 'qingming')).assertTrue();
      const national: PhotoGroup | undefined = findGroup(holidayLeaves, THEME_BASIS_HOLIDAY, '2026 国庆节');
      expect(containsPhoto(national, 'tripA') && containsPhoto(national, 'tripB')).assertTrue();

      const tripFilter: PhotoFilterTarget = {
        dimension: PHOTO_DIM_THEME, name: tripName, basisId: THEME_BASIS_TRIP
      };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, tripFilter)) === 'tripA,tripB').assertTrue();
      const spotFilter: PhotoFilterTarget = {
        dimension: PHOTO_DIM_THEME, name: '阿坝·九寨沟', basisId: THEME_BASIS_CITY
      };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, spotFilter)) === 'spot').assertTrue();
      const springFilter: PhotoFilterTarget = {
        dimension: PHOTO_DIM_THEME, name: '2026 春节', basisId: THEME_BASIS_HOLIDAY
      };
      expect(idsOfPhotos(resolveFilterTargetPhotos(photos, springFilter)) === 'spring').assertTrue();
      const nationalFilter: PhotoFilterTarget = {
        dimension: PHOTO_DIM_THEME, name: '2026 国庆节', basisId: THEME_BASIS_HOLIDAY
      };
      expect(resolveFilterTargetPhotos(photos, nationalFilter).length === 2).assertTrue();
      expect(isValidFilterTarget(photos, spotFilter)).assertTrue();
      const staleFilter: PhotoFilterTarget = {
        dimension: PHOTO_DIM_THEME, name: '2026 端午节', basisId: THEME_BASIS_HOLIDAY
      };
      expect(resolveFilterTargetPhotos(photos, staleFilter).length === 0).assertTrue();
      expect(isValidFilterTarget(photos, staleFilter)).assertFalse();

      const onlySpring: PhotoGroup[] = resolveThemeFilterTargets([
        makePhoto('springOnly', '2026-02-17', '未标注地点')
      ]);
      const sparseRoot: PhotoGroup[] = themeFilterLevel(onlySpring, '', '');
      expect(sparseRoot.length === 1 && sparseRoot[0].basisId === THEME_BASIS_HOLIDAY).assertTrue();
      expect(themeFilterLevel(onlySpring, THEME_BASIS_TRIP, '').length === 0).assertTrue();
      expect(themeFilterLevel(onlySpring, THEME_BASIS_CITY, '').length === 0).assertTrue();
      expect(themeFilterLevel(onlySpring, THEME_BASIS_HOLIDAY, '').length === 1).assertTrue();
      const sparseLeaves: PhotoGroup[] = themeFilterLevel(onlySpring, THEME_BASIS_HOLIDAY, '2026');
      expect(sparseLeaves.length === 1 && sparseLeaves[0].name === '2026 春节').assertTrue();
    })
  })
}
