import { describe, it, expect } from '@ohos/hypium';
import {
  TravelPhoto, PhotoGroup, PhotoImportTarget, PHOTO_DIM_PLACE, PHOTO_DIM_THEME, parsePhotoIndex
} from '../../../main/ets/common/TravelLibrary';
import {
  resolvePhotoGroups, resolveCustomImportTargets, resolvePlaceCityTargets, resolvePlaceFallbackTargets,
  themeImportLevel, themeLeafLabel, themeInputName, themeParentLevel,
  resolveThemeFilterTargets, themeFilterLevel, resolveFilterTargetPhotos,
  validPlaceInput, districtGroups, reclassifyPhotos, visibleGroupPhotos,
  placeDistrictLabel, PlaceCityTarget, PlaceDistrictTarget,
  PLACE_GROUP_OTHER, PLACE_GROUP_UNKNOWN
} from '../../../main/ets/common/PhotoGrouping';
import {
  syncTripTargets, builtinPlaceLabels, builtinSpotLabels, builtinHolidayLabels,
  THEME_BASIS_TRIP, THEME_BASIS_CITY, THEME_BASIS_HOLIDAY, THEME_BASIS_CUSTOM
} from '../../../main/ets/common/ThemeRules';

function makePhoto(id: string, takenDate: string, place: string): TravelPhoto {
  return { id, path: '/data/local/tmp/' + id + '.jpg', takenDate, place, theme: '' };
}

function uniqueCount(values: string[]): number {
  const seen: Set<string> = new Set<string>();
  for (const value of values) {
    seen.add(value);
  }
  return seen.size;
}

function findTarget(groups: PhotoGroup[], basisId: string, name: string): PhotoGroup | undefined {
  return groups.find((group: PhotoGroup): boolean => group.basisId === basisId && group.name === name);
}

export default function customImportTargetsTest() {
  describe('CustomImportTargetsTest', () => {
    it('navigatesThemeBasesWithoutDroppingBuiltinTargets', 0, () => {
      const targets = resolveCustomImportTargets([], PHOTO_DIM_THEME);
      const bases = themeImportLevel(targets, '', '');
      expect(bases.map((row: PhotoGroup): string => row.basisId).join(',') === 'trip,city,holiday,custom').assertTrue();
      const cities = themeImportLevel(targets, THEME_BASIS_CITY, '');
      const years = themeImportLevel(targets, THEME_BASIS_HOLIDAY, '');
      expect(cities.length === 60 && years.length === 7).assertTrue();
      expect(themeImportLevel(targets, THEME_BASIS_TRIP, '').length === 0).assertTrue();
      const seen = new Set<string>();
      for (const row of cities.concat(years)) {
        expect(themeParentLevel(row.basisId, '') && !themeParentLevel(row.basisId, row.name)).assertTrue();
        for (const child of themeImportLevel(targets, row.basisId, row.name)) {
          const label = themeLeafLabel(child, row.name);
          expect(themeInputName(row.basisId, row.name, label) === child.name).assertTrue();
          seen.add(child.name);
        }
      }
      expect(seen.size === 311).assertTrue();
    })

    it('reopensFreeformThemeGroupsWithoutMixingBuiltinNames', 0, () => {
      const custom = THEME_BASIS_CUSTOM;
      const name = themeInputName(custom, '', ' 北京·故宫 ');
      expect(name === '北京·故宫').assertTrue();
      expect(themeInputName(custom, '', '  ') === '').assertTrue();
      expect(themeInputName(custom, '', '未分组') === '').assertTrue();
      expect(themeParentLevel(custom, '')).assertFalse();
      expect(themeImportLevel(resolveCustomImportTargets([], PHOTO_DIM_THEME), custom, '').length === 0).assertTrue();

      const target: PhotoImportTarget = { dimension: PHOTO_DIM_THEME, basisId: custom, name };
      const first = makePhoto('customA', '2026-03-01', '');
      const second = makePhoto('customB', '2026-04-01', '');
      const builtIn = makePhoto('city', '2026-03-01', '');
      first.importTarget = target;
      second.importTarget = target;
      builtIn.importTarget = { dimension: PHOTO_DIM_THEME, basisId: THEME_BASIS_CITY, name };
      const saved = parsePhotoIndex(JSON.stringify([first, second, builtIn]));

      const home = resolvePhotoGroups(saved, PHOTO_DIM_THEME);
      expect(findTarget(home, custom, name)?.photos.length === 2).assertTrue();
      expect(findTarget(home, custom, name)?.showBasisHeader === true).assertTrue();
      expect(findTarget(home, THEME_BASIS_CITY, name)?.photos.length === 1).assertTrue();
      const rows = themeImportLevel(resolveCustomImportTargets(saved, PHOTO_DIM_THEME), custom, '');
      expect(rows.length === 1 && rows[0].name === name && rows[0].photos.length === 2).assertTrue();
      const filters = themeFilterLevel(resolveThemeFilterTargets(saved), '', '');
      expect(findTarget(filters, custom, custom)?.photos.length === 2).assertTrue();
      expect(resolveFilterTargetPhotos(saved, target).map((photo: TravelPhoto): string => photo.id).join(',') ===
        'customA,customB').assertTrue();
    })

    it('countsPhotosOncePerBranchAndPreservesLeafNames', 0, () => {
      const photo = makePhoto('same', '2026-01-01', '');
      const targets: PhotoGroup[] = [
        { basisId: THEME_BASIS_HOLIDAY, name: '2023 春节', photos: [photo], showBasisHeader: false },
        { basisId: THEME_BASIS_HOLIDAY, name: '2023 大寒', photos: [photo], showBasisHeader: false },
        { basisId: THEME_BASIS_CITY, name: '北京·故宫', photos: [photo], showBasisHeader: false }
      ];
      const rows = themeImportLevel(targets, THEME_BASIS_HOLIDAY, '');
      expect(rows.length === 1 && rows[0].name === '2023' && rows[0].photos.length === 1).assertTrue();
      const leaves = themeImportLevel(targets, THEME_BASIS_HOLIDAY, '2023');
      expect(leaves.length === 2 && themeLeafLabel(leaves[0], '2023') === '春节').assertTrue();
      expect(themeImportLevel(targets, THEME_BASIS_CITY, '北京')[0].name === '北京·故宫').assertTrue();
      expect(themeImportLevel(targets, '', '')[2].photos.length === 1).assertTrue();
    })

    it('roundTripsCustomThemeNamesThroughClassification', 0, () => {
      const a = makePhoto('a', '2026-01-01', '');
      const b = makePhoto('b', '2026-01-02', '');
      const c = makePhoto('c', '2026-01-03', '');
      a.importTarget = { dimension: PHOTO_DIM_THEME, basisId: THEME_BASIS_CITY,
        name: themeInputName(THEME_BASIS_CITY, '自游城', ' 老街 ') };
      b.importTarget = { dimension: PHOTO_DIM_THEME, basisId: THEME_BASIS_HOLIDAY,
        name: themeInputName(THEME_BASIS_HOLIDAY, '2031', '纪念日') };
      c.importTarget = { dimension: PHOTO_DIM_THEME, basisId: THEME_BASIS_TRIP,
        name: themeInputName(THEME_BASIS_TRIP, '', '冬游 · 自游城', '2026-01-01', '2026-01-03') };
      const targets = resolveCustomImportTargets([a, b, c], PHOTO_DIM_THEME);
      const spot = themeImportLevel(targets, THEME_BASIS_CITY, '自游城')[0];
      expect(spot.name === '自游城·老街' && spot.photos[0].id === 'a').assertTrue();
      expect(themeImportLevel(targets, THEME_BASIS_HOLIDAY, '2031')[0].name === '2031 纪念日').assertTrue();
      expect(themeImportLevel(targets, THEME_BASIS_TRIP, '')[0].name ===
        '2026-01-01 ~ 2026-01-03 · 冬游 · 自游城').assertTrue();
      const next = reclassifyPhotos([a, b, c], new Set<string>(['b']), {
        dimension: PHOTO_DIM_THEME, basisId: spot.basisId, name: spot.name
      });
      const groups = resolvePhotoGroups(next, PHOTO_DIM_THEME);
      expect(findTarget(groups, THEME_BASIS_CITY, '自游城·老街')?.photos.length === 2).assertTrue();
      expect(resolvePhotoGroups(next, PHOTO_DIM_PLACE).length === 0).assertTrue();
    })

    it('requiresValidDatesAndTripName', 0, () => {
      const trip = THEME_BASIS_TRIP;
      expect(themeInputName(trip, '', '冬游') === '').assertTrue();
      expect(themeInputName(trip, '', '冬游', '2026-02-01', '') === '').assertTrue();
      expect(themeInputName(trip, '', '冬游', '', '2026-02-01') === '').assertTrue();
      expect(themeInputName(trip, '', '冬游', '2026-02-29', '2026-03-01') === '').assertTrue();
      expect(themeInputName(trip, '', '冬游', '2026-02-02', '2026-02-01') === '').assertTrue();
      expect(themeInputName(trip, '', '  ', '2026-02-01', '2026-02-02') === '').assertTrue();
      expect(themeInputName(trip, '', ' 冬游 ', '2024-02-29', '2024-02-29') === '2024-02-29 · 冬游').assertTrue();
      expect(themeInputName(trip, '', '跨年', '2026-12-31', '2027-01-02') ===
        '2026-12-31 ~ 2027-01-02 · 跨年').assertTrue();
    })

    it('mergesOnlySameTripRangeAndNameWithoutChangingExif', 0, () => {
      const trip = THEME_BASIS_TRIP;
      const name = themeInputName(trip, '', '北京之旅', '2026-10-01', '2026-10-07');
      const existing = makePhoto('old', '2025-05-11', '');
      existing.importTarget = { dimension: PHOTO_DIM_THEME, basisId: trip, name };
      const other = makePhoto('other', '2025-05-12', '');
      other.importTarget = { dimension: PHOTO_DIM_THEME, basisId: trip,
        name: themeInputName(trip, '', '北京之旅', '2026-10-01', '2026-10-06') };
      const oldStyle = makePhoto('legacy', '2025-05-13', '');
      oldStyle.importTarget = { dimension: PHOTO_DIM_THEME, basisId: trip, name: '北京之旅' };
      const incoming = makePhoto('new', '2025-05-14', '');
      const next = reclassifyPhotos([existing, other, oldStyle, incoming], new Set<string>(['new']), {
        dimension: PHOTO_DIM_THEME, basisId: trip,
        name: themeInputName(trip, '', ' 北京之旅 ', '2026-10-01', '2026-10-07')
      });
      const trips = themeImportLevel(resolveCustomImportTargets(next, PHOTO_DIM_THEME), trip, '');
      expect(trips.length === 3 && findTarget(trips, trip, name)?.photos.length === 2).assertTrue();
      expect(findTarget(trips, trip, '北京之旅')?.photos.length === 1).assertTrue();
      expect(next[3].takenDate === '2025-05-14' && incoming.importTarget === undefined).assertTrue();
    })

    it('validatesThemeParentAndLeafInput', 0, () => {
      expect(themeInputName(THEME_BASIS_HOLIDAY, '', '2031') === '2031').assertTrue();
      expect(themeInputName(THEME_BASIS_HOLIDAY, '', '0000') === '').assertTrue();
      expect(themeInputName(THEME_BASIS_HOLIDAY, '', '20a1') === '').assertTrue();
      expect(themeInputName(THEME_BASIS_CITY, '', '阿·城') === '').assertTrue();
      expect(themeInputName(THEME_BASIS_CITY, '北京', '故·宫') === '').assertTrue();
      expect(themeInputName(THEME_BASIS_TRIP, '', '  ') === '').assertTrue();
      expect(themeInputName(THEME_BASIS_CITY, '北京', '故宫') === '北京·故宫').assertTrue();
    })

    it('selectsOnlyPhotosInVisibleThemeGroupsOnce', 0, () => {
      const hidden = makePhoto('hidden', '2026-03-12', '');
      const manual = makePhoto('manual', '2026-03-12', '');
      manual.importTarget = { dimension: PHOTO_DIM_THEME, name: '北京·故宫', basisId: THEME_BASIS_CITY };
      expect(visibleGroupPhotos(resolvePhotoGroups([hidden], PHOTO_DIM_THEME)).length === 0).assertTrue();
      const groups = resolvePhotoGroups([hidden, manual], PHOTO_DIM_THEME);
      const visible = visibleGroupPhotos(groups.concat(groups));
      expect(visible.length === 1 && visible[0].id === 'manual').assertTrue();
    })

    it('offersWholeCityOnceWithOrWithoutDistricts', 0, () => {
      const district = makePhoto('district', '2026-03-12', '');
      district.importTarget = { dimension: PHOTO_DIM_PLACE, name: '自游城·新区', basisId: '' };
      const cities = resolvePlaceCityTargets([district]);
      expect(districtGroups('自游城', cities)[0].name === '自游城').assertTrue();
      expect(districtGroups('北京', cities).length === 17).assertTrue();
      expect(districtGroups('香港', cities).length === 1).assertTrue();
      expect(districtGroups('新城市', cities).length === 1).assertTrue();
      const whole = makePhoto('whole', '2026-03-12', '');
      whole.importTarget = { dimension: PHOTO_DIM_PLACE, name: '自游城', basisId: '' };
      const options = districtGroups('自游城', resolvePlaceCityTargets([district, whole]));
      expect(options.length === 2 && options[0].photos[0].id === 'whole').assertTrue();
    })

    it('rejectsAmbiguousPlaceNames', 0, () => {
      expect(validPlaceInput('阿城') && !validPlaceInput('阿·城') && !validPlaceInput('  ')).assertTrue();
      expect(!validPlaceInput(PLACE_GROUP_OTHER) && !validPlaceInput(PLACE_GROUP_UNKNOWN)).assertTrue();
    })

    it('reclassifiesAndRestoresWithoutChangingPhotoData', 0, () => {
      const original = makePhoto('a', '2026-10-01', '30.0,120.0');
      original.sourceUri = 'uri:a';
      original.hash = 'old';
      const ids = new Set<string>(['a']);
      const manual = reclassifyPhotos([original], ids, { dimension: PHOTO_DIM_PLACE, name: '北京', basisId: '' });
      expect(original.importTarget === undefined && resolvePhotoGroups(manual, PHOTO_DIM_THEME).length === 0)
        .assertTrue();
      const restored = reclassifyPhotos(manual, ids);
      expect(manual[0].importTarget?.name === '北京' && restored[0].importTarget === undefined).assertTrue();
      expect(restored[0].sourceUri === original.sourceUri && restored[0].hash === original.hash &&
        restored[0].place === original.place && restored[0].path === original.path &&
        restored[0].takenDate === original.takenDate && resolvePhotoGroups(restored, PHOTO_DIM_THEME).length > 0)
        .assertTrue();
      let rejected = false;
      try {
        reclassifyPhotos([original], new Set<string>(['a', 'stale']));
      } catch {
        rejected = true;
      }
      expect(rejected).assertTrue();
    })

    it('tracksTripExtensionDeletionAndFallback', 0, () => {
      const a = makePhoto('a', '2026-03-11', '');
      const b = makePhoto('b', '2026-03-12', '');
      const c = makePhoto('c', '2026-03-13', '');
      const manual = makePhoto('manual', '2026-10-01', '');
      manual.importTarget = { dimension: PHOTO_DIM_THEME, basisId: THEME_BASIS_TRIP,
        name: '2026-03-11 ~ 2026-03-12' };
      const before = [a, b, manual];
      const extended = before.concat([c]);
      syncTripTargets(before, extended);
      expect(manual.importTarget?.tripAnchorId === 'a').assertTrue();
      const groups = resolvePhotoGroups(extended, PHOTO_DIM_THEME);
      const trip = findTarget(groups, THEME_BASIS_TRIP, '2026-03-11 ~ 2026-03-13');
      expect(trip !== undefined && trip.photos.length === 4).assertTrue();
      syncTripTargets(extended, [b, c, manual]);
      expect(manual.importTarget?.tripAnchorId === 'b').assertTrue();
      syncTripTargets([b, c, manual], [manual]);
      expect(manual.importTarget?.name === '2026-03-12 ~ 2026-03-13').assertTrue();
      expect(resolvePhotoGroups([manual], PHOTO_DIM_THEME).length === 1).assertTrue();
    })

    it('listsAllBuiltinPlaceLabels', 0, () => {
      const labels: string[] = builtinPlaceLabels();
      // 离线区县表 2851 个标签（含港澳城市级）＋ 台港兜底城市 5 个（台北/高雄/南投/嘉义/屏东）。
      expect(labels.length === 2856).assertTrue();
      expect(uniqueCount(labels) === labels.length).assertTrue();
      expect(labels.indexOf('北京·东城区') >= 0).assertTrue();
      expect(labels.indexOf('上海·浦东新区') >= 0).assertTrue();
      expect(labels.indexOf('阿坝·九寨沟县') >= 0).assertTrue();
      expect(labels.indexOf('香港') >= 0).assertTrue();
      expect(labels.indexOf('澳门') >= 0).assertTrue();
      expect(labels.indexOf('台北') >= 0).assertTrue();
    })

    it('listsAllBuiltinThemeLabels', 0, () => {
      const spots: string[] = builtinSpotLabels();
      expect(spots.length === 94).assertTrue();
      expect(uniqueCount(spots) === spots.length).assertTrue();
      expect(spots.indexOf('北京·故宫') >= 0).assertTrue();
      expect(spots.indexOf('香港·香港迪士尼') >= 0).assertTrue();
      expect(spots.indexOf('澳门·大三巴') >= 0).assertTrue();

      const holidays: string[] = builtinHolidayLabels();
      // 2024-2030 每年：农历节日 4 + 公历节日 3 + 节气 24 = 31 个。
      expect(holidays.length === 217).assertTrue();
      expect(uniqueCount(holidays) === holidays.length).assertTrue();
      expect(holidays.indexOf('2024 春节') >= 0).assertTrue();
      expect(holidays.indexOf('2026 春节') >= 0).assertTrue();
      expect(holidays.indexOf('2026 清明') >= 0).assertTrue();
      expect(holidays.indexOf('2027 元宵节') >= 0).assertTrue();
      expect(holidays.indexOf('2030 国庆节') >= 0).assertTrue();
      expect(holidays.indexOf('2030 冬至') >= 0).assertTrue();
      expect(holidays.indexOf('2023 春节') < 0).assertTrue();
      expect(holidays.indexOf('2031 春节') < 0).assertTrue();
    })

    it('returnsAllBuiltinTargetsWithFallbackGroupsFirst', 0, () => {
      const places: PhotoGroup[] = resolveCustomImportTargets([], PHOTO_DIM_PLACE);
      // 2856 个内置地点标签 + 其他地点 + 未标注地点。
      expect(places.length === 2858).assertTrue();
      expect(places[places.length - 2].name === PLACE_GROUP_OTHER).assertTrue();
      expect(places[places.length - 1].name === PLACE_GROUP_UNKNOWN).assertTrue();
      expect(places[places.length - 1].photos.length === 0).assertTrue();
      const beijing: PhotoGroup | undefined = places.find((group: PhotoGroup): boolean =>
        group.name === '北京·海淀区');
      expect(beijing !== undefined && beijing.photos.length === 0 && beijing.basisId === '').assertTrue();

      const themes: PhotoGroup[] = resolveCustomImportTargets([], PHOTO_DIM_THEME);
      // 94 个城市/景点 + 217 个节假日/节气；没有照片时不出现行程分组。
      expect(themes.length === 311).assertTrue();
      expect(themes.filter((group: PhotoGroup): boolean => group.basisId === THEME_BASIS_TRIP).length === 0)
        .assertTrue();
      expect(themes.filter((group: PhotoGroup): boolean => group.basisId === THEME_BASIS_CITY).length === 94)
        .assertTrue();
      expect(themes.filter((group: PhotoGroup): boolean => group.basisId === THEME_BASIS_HOLIDAY).length === 217)
        .assertTrue();
      const poi: PhotoGroup | undefined = findTarget(themes, THEME_BASIS_CITY, '北京·故宫');
      expect(poi !== undefined && poi.photos.length === 0).assertTrue();
      const holiday: PhotoGroup | undefined = findTarget(themes, THEME_BASIS_HOLIDAY, '2026 春节');
      expect(holiday !== undefined && holiday.photos.length === 0).assertTrue();
    })

    it('mergesExistingGroupsAndCountsIntoPlaceTargets', 0, () => {
      const autoPlace: TravelPhoto = makePhoto('auto', '2026-10-01', '31.200,121.750');
      const manualPlace: TravelPhoto = makePhoto('manual', '2026-10-01', '39.904,116.407');
      manualPlace.importTarget = { dimension: PHOTO_DIM_PLACE, name: '北京·东城区', basisId: '' };
      const photos: TravelPhoto[] = [autoPlace, manualPlace];

      const targets: PhotoGroup[] = resolveCustomImportTargets(photos, PHOTO_DIM_PLACE);
      expect(targets.length === 2858).assertTrue();
      const pudong: PhotoGroup | undefined = targets.find((group: PhotoGroup): boolean =>
        group.name === '上海·浦东新区');
      expect(pudong !== undefined && pudong.photos.length === 1 && pudong.photos[0].id === 'auto').assertTrue();
      const dongcheng: PhotoGroup | undefined = targets.find((group: PhotoGroup): boolean =>
        group.name === '北京·东城区');
      expect(dongcheng !== undefined && dongcheng.photos.length === 1 &&
        dongcheng.photos[0].id === 'manual').assertTrue();
      const emptyBuiltin: PhotoGroup | undefined = targets.find((group: PhotoGroup): boolean =>
        group.name === '成都·武侯区');
      expect(emptyBuiltin !== undefined && emptyBuiltin.photos.length === 0).assertTrue();
      // 已有分组（自动地点）与内置标签同名不重复计数。
      expect(uniqueCount(targets.map((group: PhotoGroup): string => group.name)) === targets.length).assertTrue();
    })

    it('mergesExistingTripAndManualThemeGroupsWithBuiltinTargets', 0, () => {
      const tripA: TravelPhoto = makePhoto('tripA', '2026-10-01', '32.021,118.788');
      const tripB: TravelPhoto = makePhoto('tripB', '2026-10-03', '32.021,118.788');
      const manual: TravelPhoto = makePhoto('manual', '2026-10-01', '39.904,116.407');
      manual.importTarget = { dimension: PHOTO_DIM_THEME, name: '2023 春节', basisId: THEME_BASIS_HOLIDAY };
      const photos: TravelPhoto[] = [tripA, tripB, manual];

      const existingTrip: PhotoGroup[] = resolvePhotoGroups(photos, PHOTO_DIM_THEME)
        .filter((group: PhotoGroup): boolean => group.basisId === THEME_BASIS_TRIP);
      expect(existingTrip.length === 1).assertTrue();

      const targets: PhotoGroup[] = resolveCustomImportTargets(photos, PHOTO_DIM_THEME);
      // 311 个内置主题 + 1 个已有行程分组 + 1 个表年份外的手动分组。
      expect(targets.length === 313).assertTrue();
      expect(targets[0].basisId === THEME_BASIS_TRIP &&
        targets[0].name === existingTrip[0].name && targets[0].photos.length === 2).assertTrue();
      const manualGroup: PhotoGroup | undefined = findTarget(targets, THEME_BASIS_HOLIDAY, '2023 春节');
      expect(manualGroup !== undefined && manualGroup.photos.length === 1 &&
        manualGroup.photos[0].id === 'manual').assertTrue();
      const builtinGroup: PhotoGroup | undefined = findTarget(targets, THEME_BASIS_HOLIDAY, '2026 春节');
      expect(builtinGroup !== undefined && builtinGroup.photos.length === 0).assertTrue();
      // 同一依据下同名分组只出现一次。
      expect(targets.filter((group: PhotoGroup): boolean =>
        group.basisId === THEME_BASIS_HOLIDAY && group.name === '2026 春节').length === 1).assertTrue();
    })

    it('importsIntoBuiltinTargetsWithoutExistingPhotos', 0, () => {
      const placePhoto: TravelPhoto = makePhoto('place', '2026-10-01', '30.000,120.000');
      placePhoto.importTarget = { dimension: PHOTO_DIM_PLACE, name: '台北', basisId: '' };
      const placeGroups: PhotoGroup[] = resolvePhotoGroups([placePhoto], PHOTO_DIM_PLACE);
      expect(placeGroups.length === 1 && placeGroups[0].name === '台北' &&
        placeGroups[0].photos.length === 1).assertTrue();

      const themePhoto: TravelPhoto = makePhoto('theme', '2026-10-01', '30.000,120.000');
      themePhoto.importTarget = { dimension: PHOTO_DIM_THEME, name: '2030 春节', basisId: THEME_BASIS_HOLIDAY };
      const themeGroups: PhotoGroup[] = resolvePhotoGroups([themePhoto], PHOTO_DIM_THEME);
      expect(themeGroups.length === 1 && themeGroups[0].basisId === THEME_BASIS_HOLIDAY &&
        themeGroups[0].name === '2030 春节' && themeGroups[0].photos.length === 1).assertTrue();

      const poiPhoto: TravelPhoto = makePhoto('poi', '2026-10-01', '30.000,120.000');
      poiPhoto.importTarget = { dimension: PHOTO_DIM_THEME, name: '北京·故宫', basisId: THEME_BASIS_CITY };
      const poiGroups: PhotoGroup[] = resolvePhotoGroups([poiPhoto], PHOTO_DIM_THEME);
      expect(poiGroups.length === 1 && poiGroups[0].basisId === THEME_BASIS_CITY &&
        poiGroups[0].name === '北京·故宫' && poiGroups[0].photos.length === 1).assertTrue();
    })

    it('groupsPlaceTargetsByCityAndDistrict', 0, () => {
      const cities: PlaceCityTarget[] = resolvePlaceCityTargets([]);
      // 361 个内置城市（含香港/澳门）＋ 5 个台湾兜底城市。
      expect(cities.length === 366).assertTrue();
      let districtTotal: number = 0;
      for (const city of cities) {
        districtTotal += city.districts.length;
      }
      expect(districtTotal === 2856).assertTrue();

      const beijing: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '北京');
      expect(beijing !== undefined && beijing.districts.length === 16).assertTrue();
      if (beijing !== undefined) {
        const haidian: PlaceDistrictTarget | undefined = beijing.districts.find(
          (district: PlaceDistrictTarget): boolean => district.name === '北京·海淀区');
        expect(haidian !== undefined && haidian.district === '海淀区' && !haidian.cityOnly &&
          haidian.photos.length === 0).assertTrue();
        expect(placeDistrictLabel('北京', '北京·海淀区') === '海淀区').assertTrue();
      }

      const hongkong: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '香港');
      expect(hongkong !== undefined && hongkong.districts.length === 1 &&
        hongkong.districts[0].name === '香港' && hongkong.districts[0].cityOnly &&
        hongkong.districts[0].district === '').assertTrue();
      const taipei: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '台北');
      expect(taipei !== undefined && taipei.districts.length === 1 &&
        taipei.districts[0].name === '台北' && taipei.districts[0].cityOnly).assertTrue();
    })

    it('mergesExistingAndCustomPlaceGroupsIntoCityHierarchy', 0, () => {
      const autoPlace: TravelPhoto = makePhoto('auto', '2026-10-01', '31.200,121.750');
      const manualPlace: TravelPhoto = makePhoto('manual', '2026-10-01', '39.904,116.407');
      manualPlace.importTarget = { dimension: PHOTO_DIM_PLACE, name: '北京·东城区', basisId: '' };
      const customCity: TravelPhoto = makePhoto('customCity', '2026-10-01', '0,0');
      customCity.importTarget = { dimension: PHOTO_DIM_PLACE, name: '自游城', basisId: '' };
      const customDistrict: TravelPhoto = makePhoto('customDistrict', '2026-10-01', '0,0');
      customDistrict.importTarget = { dimension: PHOTO_DIM_PLACE, name: '自游城·自游区', basisId: '' };
      const photos: TravelPhoto[] = [autoPlace, manualPlace, customCity, customDistrict];

      const cities: PlaceCityTarget[] = resolvePlaceCityTargets(photos);
      const shanghai: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '上海');
      expect(shanghai !== undefined && shanghai.photoCount === 1).assertTrue();
      if (shanghai !== undefined) {
        const pudong: PlaceDistrictTarget | undefined = shanghai.districts.find(
          (district: PlaceDistrictTarget): boolean => district.name === '上海·浦东新区');
        expect(pudong !== undefined && pudong.photos.length === 1 &&
          pudong.photos[0].id === 'auto').assertTrue();
      }

      const beijing: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '北京');
      expect(beijing !== undefined && beijing.photoCount === 1).assertTrue();
      if (beijing !== undefined) {
        const dongcheng: PlaceDistrictTarget | undefined = beijing.districts.find(
          (district: PlaceDistrictTarget): boolean => district.name === '北京·东城区');
        expect(dongcheng !== undefined && dongcheng.photos.length === 1 &&
          dongcheng.photos[0].id === 'manual').assertTrue();
      }

      const custom: PlaceCityTarget | undefined = cities.find((city: PlaceCityTarget): boolean =>
        city.city === '自游城');
      expect(custom !== undefined && custom.districts.length === 2 && custom.photoCount === 2).assertTrue();
      if (custom !== undefined) {
        expect(custom.districts.filter((district: PlaceDistrictTarget): boolean =>
          district.name === '自游城' && district.cityOnly && district.photos.length === 1).length === 1)
          .assertTrue();
        expect(custom.districts.filter((district: PlaceDistrictTarget): boolean =>
          district.name === '自游城·自游区' && district.district === '自游区' &&
            !district.cityOnly && district.photos.length === 1).length === 1).assertTrue();
      }
    })

    it('returnsPlaceFallbackTargetsSeparatelyFromCities', 0, () => {
      const otherPhoto: TravelPhoto = makePhoto('other', '2026-10-01', '0,0');
      otherPhoto.importTarget = { dimension: PHOTO_DIM_PLACE, name: PLACE_GROUP_OTHER, basisId: '' };
      const unknownPhoto: TravelPhoto = makePhoto('unknown', '2026-10-01', '0,0');
      unknownPhoto.importTarget = { dimension: PHOTO_DIM_PLACE, name: PLACE_GROUP_UNKNOWN, basisId: '' };
      const photos: TravelPhoto[] = [otherPhoto, unknownPhoto];

      const cities: PlaceCityTarget[] = resolvePlaceCityTargets(photos);
      expect(cities.find((city: PlaceCityTarget): boolean =>
        city.city === PLACE_GROUP_OTHER || city.city === PLACE_GROUP_UNKNOWN) === undefined).assertTrue();

      const fallbacks: PhotoGroup[] = resolvePlaceFallbackTargets(photos);
      expect(fallbacks.length === 2).assertTrue();
      expect(fallbacks[0].name === PLACE_GROUP_OTHER && fallbacks[0].photos.length === 1 &&
        fallbacks[0].photos[0].id === 'other').assertTrue();
      expect(fallbacks[1].name === PLACE_GROUP_UNKNOWN && fallbacks[1].photos.length === 1 &&
        fallbacks[1].photos[0].id === 'unknown').assertTrue();
    })
  })
}
