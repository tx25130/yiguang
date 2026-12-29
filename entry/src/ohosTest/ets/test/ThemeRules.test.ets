import { describe, it, expect } from '@ohos/hypium';
import {
  TravelPhoto, PhotoGroup, PHOTO_DIM_TIME, PHOTO_DIM_PLACE, PHOTO_DIM_THEME
} from '../../../main/ets/common/TravelLibrary';
import { resolvePhotoGroups } from '../../../main/ets/common/PhotoGrouping';
import {
  placeLabelOf,
  resolveThemeGroups,
  parseCoordinates,
  THEME_BASIS_TRIP,
  THEME_BASIS_CITY,
  THEME_BASIS_HOLIDAY,
  UNGROUPED_LABEL
} from '../../../main/ets/common/ThemeRules';

function makePhoto(id: string, takenDate: string, place: string): TravelPhoto {
  return { id, path: '/data/local/tmp/' + id + '.jpg', takenDate, place, theme: '' };
}

function groupsOf(groups: PhotoGroup[], basisId: string): PhotoGroup[] {
  return groups.filter((group: PhotoGroup): boolean => group.basisId === basisId);
}

function groupContaining(groups: PhotoGroup[], photoId: string): PhotoGroup | undefined {
  return groups.find((group: PhotoGroup): boolean =>
    group.photos.some((photo: TravelPhoto): boolean => photo.id === photoId));
}

function groupNames(groups: PhotoGroup[]): string[] {
  return groups.map((group: PhotoGroup): string => group.name);
}

export default function themeRulesTest() {
  describe('ThemeRulesTest', () => {
    it('limitsCustomImportsToTheirChosenGroup', 0, () => {
      const timePhoto: TravelPhoto = makePhoto('time', '2026-10-01', '32.021,118.788');
      timePhoto.importTarget = { dimension: PHOTO_DIM_TIME, name: '2025-05-04', basisId: '' };
      const placePhoto: TravelPhoto = makePhoto('place', '2026-10-01', '32.021,118.788');
      placePhoto.importTarget = { dimension: PHOTO_DIM_PLACE, name: '北京·东城区', basisId: '' };
      const themePhoto: TravelPhoto = makePhoto('theme', '2026-10-01', '32.021,118.788');
      themePhoto.importTarget = { dimension: PHOTO_DIM_THEME, name: '2026 春节', basisId: THEME_BASIS_HOLIDAY };
      const photos: TravelPhoto[] = [timePhoto, placePhoto, themePhoto];

      const time: PhotoGroup[] = resolvePhotoGroups(photos, PHOTO_DIM_TIME);
      const place: PhotoGroup[] = resolvePhotoGroups(photos, PHOTO_DIM_PLACE);
      const theme: PhotoGroup[] = resolvePhotoGroups(photos, PHOTO_DIM_THEME);
      expect(time.length === 1 && time[0].name === '2025-05-04' && time[0].photos.length === 1 &&
        time[0].photos[0].id === 'time').assertTrue();
      expect(place.length === 1 && place[0].name === '北京·东城区' && place[0].photos.length === 1 &&
        place[0].photos[0].id === 'place').assertTrue();
      expect(theme.length === 1 && theme[0].basisId === THEME_BASIS_HOLIDAY && theme[0].name === '2026 春节' &&
        theme[0].photos.length === 1 && theme[0].photos[0].id === 'theme').assertTrue();
    })

    it('groupsByAllBasesAndAllowsDuplicatePhotos', 0, () => {
      const photos: TravelPhoto[] = [
        makePhoto('a', '2026-10-01', '31.821,117.227'),
        makePhoto('b', '2026-10-02', '32.021,118.788'),
        makePhoto('c', '2026-10-05', '39.904,116.407'),
        makePhoto('d', '2026-02-17', '未标注地点'),
        makePhoto('e', '未知日期', '未标注地点')
      ];
      const groups: PhotoGroup[] = resolveThemeGroups(photos);
      const tripGroups: PhotoGroup[] = groupsOf(groups, THEME_BASIS_TRIP);
      const cityGroups: PhotoGroup[] = groupsOf(groups, THEME_BASIS_CITY);
      const holidayGroups: PhotoGroup[] = groupsOf(groups, THEME_BASIS_HOLIDAY);

      // 三个依据都产出分组。
      expect(tripGroups.length > 0).assertTrue();
      expect(cityGroups.length > 0).assertTrue();
      expect(holidayGroups.length > 0).assertTrue();

      // 同一张照片同时出现在多个依据的分组里（b：行程 + 景点 + 国庆）。
      let occurrences: number = 0;
      for (const group of groups) {
        if (group.photos.some((photo: TravelPhoto): boolean => photo.id === 'b')) {
          occurrences++;
        }
      }
      expect(occurrences >= 3).assertTrue();

      // 行程：10-01 与 10-02 同段，10-05 为单日段不生成行程分组。
      const tripA: PhotoGroup | undefined = groupContaining(tripGroups, 'a');
      const tripB: PhotoGroup | undefined = groupContaining(tripGroups, 'b');
      const tripC: PhotoGroup | undefined = groupContaining(tripGroups, 'c');
      expect(tripA !== undefined && tripB !== undefined && tripA.name === tripB.name).assertTrue();
      expect(tripC === undefined).assertTrue();

      // 景点命中归主题：南京夫子庙出现在城市/景点依据；非景点 a 不生成城市级分组。
      expect(groupNames(cityGroups).includes('南京·夫子庙')).assertTrue();
      expect(!groupNames(cityGroups).includes('合肥')).assertTrue();
      expect(!groupNames(cityGroups).includes('合肥·蜀山区')).assertTrue();
      expect(groupContaining(cityGroups, 'a') === undefined).assertTrue();
      // 非景点命中归地点：合肥蜀山区、南京秦淮区由地点页负责。
      expect(placeLabelOf('31.821,117.227') === '合肥·蜀山区').assertTrue();
      expect(placeLabelOf('32.021,118.788') === '南京·秦淮区').assertTrue();

      // 节假日：国庆假期 10-01~10-07 内（含 10-05），春节假期内（02-17）。
      expect(groupNames(holidayGroups).includes('2026 国庆节')).assertTrue();
      expect(groupNames(holidayGroups).includes('2026 春节')).assertTrue();
      const holidayC: PhotoGroup | undefined = groupContaining(holidayGroups, 'c');
      expect(holidayC !== undefined && holidayC.name === '2026 国庆节').assertTrue();

      // 每个依据只应有一个分区标题。
      let headerCount: number = 0;
      for (const group of groups) {
        if (group.showBasisHeader) {
          headerCount++;
        }
      }
      expect(headerCount === 3).assertTrue();

      // 列表 key 必须唯一（name+length 不足以区分同名同数量分组，UI 需叠加索引）。
      const keys: Set<string> = new Set<string>();
      let duplicateKey: boolean = false;
      for (const group of groups) {
        const key: string = group.basisId + ':' + group.name + ':' + group.photos.length;
        if (keys.has(key)) {
          duplicateKey = true;
        }
        keys.add(key);
      }
      expect(!duplicateKey).assertTrue();

      // 主题页不显示「未分组」：未命中照片不生成分组。
      const ungroupedGroups: PhotoGroup[] = groups.filter((group: PhotoGroup): boolean =>
        group.name === UNGROUPED_LABEL);
      expect(ungroupedGroups.length === 0).assertTrue();
      let containsE: boolean = false;
      for (const group of groups) {
        if (group.photos.some((photo: TravelPhoto): boolean => photo.id === 'e')) {
          containsE = true;
        }
      }
      expect(containsE === false).assertTrue();
    })

    it('detectsSolarTerms', 0, () => {
      const photos: TravelPhoto[] = [
        makePhoto('qingming', '2026-04-05', '30.274,120.155'),
        makePhoto('lichun', '2026-02-04', '30.274,120.155')
      ];
      const holidayGroups: PhotoGroup[] = groupsOf(resolveThemeGroups(photos), THEME_BASIS_HOLIDAY);
      const names: string[] = groupNames(holidayGroups);
      expect(names.includes('2026 清明')).assertTrue();
      expect(names.includes('2026 立春')).assertTrue();
    })

    it('splitsTripByTimeGap', 0, () => {
      const photos: TravelPhoto[] = [
        makePhoto('t1', '2026-10-01', '31.821,117.227'),
        makePhoto('t2', '2026-10-02', '31.821,117.227'),
        makePhoto('t3', '2026-10-06', '31.821,117.227'),
        makePhoto('t4', '2026-10-07', '31.821,117.227'),
        makePhoto('t5', '2026-10-10', '31.821,117.227')
      ];
      const tripGroups: PhotoGroup[] = groupsOf(resolveThemeGroups(photos), THEME_BASIS_TRIP);
      const trip1: PhotoGroup | undefined = groupContaining(tripGroups, 't1');
      const trip2: PhotoGroup | undefined = groupContaining(tripGroups, 't2');
      const trip3: PhotoGroup | undefined = groupContaining(tripGroups, 't3');
      const trip4: PhotoGroup | undefined = groupContaining(tripGroups, 't4');
      const trip5: PhotoGroup | undefined = groupContaining(tripGroups, 't5');
      expect(trip1 !== undefined && trip2 !== undefined && trip1.name === trip2.name).assertTrue();
      expect(trip3 !== undefined && trip4 !== undefined && trip3.name === trip4.name).assertTrue();
      expect(trip1 !== undefined && trip3 !== undefined && trip1.name !== trip3.name).assertTrue();
      // 单日行程不生成标签，不进入主题页任何分组。
      expect(trip5 === undefined).assertTrue();
    })

    it('resolvesDistrictsAndAdaptivePoiRadius', 0, () => {
      // 地点页保留区县标签，不做景点匹配。
      expect(placeLabelOf('39.959,116.298') === '北京·海淀区').assertTrue();
      expect(placeLabelOf('31.200,121.750') === '上海·浦东新区').assertTrue();
      expect(placeLabelOf('39.934,116.397') === '北京·东城区').assertTrue();
      // 地点页保留区县标签；景点命中只进入主题页，非景点不生成主题城市/景点分组。
      expect(placeLabelOf('39.959,116.298') === '北京·海淀区').assertTrue();
      const themeNonPoiGroups: PhotoGroup[] = groupsOf(resolveThemeGroups([
        makePhoto('h', '2026-03-15', '39.959,116.298')
      ]), THEME_BASIS_CITY);
      expect(themeNonPoiGroups.length === 0).assertTrue();
      // 九寨沟：地点页按九寨沟县，主题页按九寨沟景点。
      expect(placeLabelOf('33.160,103.880') === '阿坝·九寨沟县').assertTrue();
      const themePoiGroups: PhotoGroup[] = groupsOf(resolveThemeGroups([
        makePhoto('j', '2026-03-15', '33.160,103.880')
      ]), THEME_BASIS_CITY);
      expect(themePoiGroups.length === 1 && themePoiGroups[0].name === '阿坝·九寨沟').assertTrue();
      // 故宫小半径不吞并 2km 外坐标。
      expect(placeLabelOf('39.934,116.397') === '北京·东城区').assertTrue();
      // 无效 / (0,0) 坐标返回空串。
      expect(placeLabelOf('0,0') === '').assertTrue();
      expect(placeLabelOf('未标注地点') === '').assertTrue();
    })

    it('parsesCoordinates', 0, () => {
      const valid = parseCoordinates('30.274,120.155');
      expect(valid !== null && Math.abs(valid.lat - 30.274) < 0.001).assertTrue();
      expect(parseCoordinates('未标注地点') === null).assertTrue();
      expect(parseCoordinates('200,300') === null).assertTrue();
      expect(parseCoordinates('0,0') === null).assertTrue();
    })
  })
}
