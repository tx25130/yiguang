import { describe, it, expect } from '@ohos/hypium';
import {
  DiscoverCachedCity,
  DiscoverCachedPlaces,
  isDiscoverCacheFresh,
  parseCachedCity,
  parseCachedPlaces
} from '../../../main/ets/common/DiscoverCache';

export default function discoverCacheTest() {
  describe('DiscoverCacheTest', () => {
    it('parsesValidCachedPlaces', 0, () => {
      const text: string = '{"savedAt":1000,"items":[' +
        '{"id":"place_1","name":"城市公园","summary":"适合散步","category":"park",' +
        '"distanceMeters":500,"rating":4.5,"hotRank":2,"imageUrl":"https://example.com/a.jpg"},' +
        '{"id":"place_2","name":"博物馆","category":"museum"}]}';
      const parsed: DiscoverCachedPlaces | null = parseCachedPlaces(text);
      expect(parsed !== null).assertTrue();
      if (parsed !== null) {
        expect(parsed.savedAt === 1000).assertTrue();
        expect(parsed.items.length === 2).assertTrue();
        expect(parsed.items[0].id === 'place_1').assertTrue();
        expect(parsed.items[0].summary === '适合散步').assertTrue();
        expect(parsed.items[0].distanceMeters === 500).assertTrue();
        expect(parsed.items[0].rating === 4.5).assertTrue();
        expect(parsed.items[0].hotRank === 2).assertTrue();
        expect(parsed.items[0].imageUrl === 'https://example.com/a.jpg').assertTrue();
        expect(parsed.items[1].category === 'museum').assertTrue();
      }
    })

    it('rejectsInvalidPlacesPayload', 0, () => {
      expect(parseCachedPlaces('') === null).assertTrue();
      expect(parseCachedPlaces('not json') === null).assertTrue();
      expect(parseCachedPlaces('[]') === null).assertTrue();
      expect(parseCachedPlaces('{"items":[]}') === null).assertTrue();
      expect(parseCachedPlaces('{"savedAt":0,"items":[]}') === null).assertTrue();
      expect(parseCachedPlaces('{"savedAt":1000,"items":{}}') === null).assertTrue();
    })

    it('skipsInvalidItemsInCachedPlaces', 0, () => {
      const text: string = '{"savedAt":2000,"items":[' +
        '{"id":"","name":"缺 id","category":"park"},' +
        '{"id":"bad_cat","name":"未知类别","category":"unknown"},' +
        '{"id":"ok_1","name":"有效地点","category":"scenic","hotRank":1.5},' +
        'null]}';
      const parsed: DiscoverCachedPlaces | null = parseCachedPlaces(text);
      expect(parsed !== null).assertTrue();
      if (parsed !== null) {
        expect(parsed.savedAt === 2000).assertTrue();
        expect(parsed.items.length === 1).assertTrue();
        expect(parsed.items[0].id === 'ok_1').assertTrue();
        expect(parsed.items[0].hotRank === undefined).assertTrue();
      }
    })

    it('parsesValidCityAndRejectsInvalid', 0, () => {
      const parsed: DiscoverCachedCity | null = parseCachedCity('{"city":"  南京市  ","savedAt":3000}');
      expect(parsed !== null).assertTrue();
      if (parsed !== null) {
        expect(parsed.city === '南京市').assertTrue();
        expect(parsed.savedAt === 3000).assertTrue();
      }
      expect(parseCachedCity('') === null).assertTrue();
      expect(parseCachedCity('{"city":"  ","savedAt":3000}') === null).assertTrue();
      expect(parseCachedCity('{"city":"南京市"}') === null).assertTrue();
      expect(parseCachedCity('{"city":"南京市","savedAt":-1}') === null).assertTrue();
    })

    it('checksCacheFreshnessWindow', 0, () => {
      const now: number = 100000;
      expect(isDiscoverCacheFresh(now - 1000, 5000, now)).assertTrue();
      expect(isDiscoverCacheFresh(now - 5000, 5000, now)).assertTrue();
      expect(isDiscoverCacheFresh(now - 5001, 5000, now)).assertFalse();
      expect(isDiscoverCacheFresh(now + 1, 5000, now)).assertFalse();
      expect(isDiscoverCacheFresh(0, 5000, now)).assertFalse();
      expect(isDiscoverCacheFresh(now - 1000, -1, now)).assertFalse();
    })
  })
}
