import { describe, it, expect } from '@ohos/hypium';
import {
  DiscoverApiError,
  DiscoverApiRequest,
  DiscoverApiResult,
  buildBaiduPlaceUrl,
  fetchDiscoverPlaces,
  mapBaiduCategory,
  parseBaiduPlaceResponse
} from '../../../main/ets/common/DiscoverApi';
import { DiscoverPlaceDto } from '../../../main/ets/common/DiscoverDto';

function parseFixture(text: string): Object {
  return JSON.parse(text) as Object;
}

export default function discoverApiTest() {
  describe('DiscoverApiTest', () => {
    it('buildsNearbyUrlWithEncodedParams', 0, () => {
      const request: DiscoverApiRequest = {
        column: 'nearby',
        latitude: 39.908692,
        longitude: 116.397477
      };
      const url: string = buildBaiduPlaceUrl(request, 'test ak&x=1');
      expect(url.indexOf('https://api.map.baidu.com/place/v2/search?') === 0).assertTrue();
      expect(url.indexOf('query=%E6%99%AF%E7%82%B9') >= 0).assertTrue();
      expect(url.indexOf('location=39.908692,116.397477') >= 0).assertTrue();
      expect(url.indexOf('radius=5000') >= 0).assertTrue();
      expect(url.indexOf('scope=2') >= 0).assertTrue();
      expect(url.indexOf('output=json') >= 0).assertTrue();
      expect(url.indexOf('ak=test%20ak%26x%3D1') >= 0).assertTrue();
      expect(url.indexOf('page_num=1') >= 0).assertTrue();
      expect(url.indexOf('page_size=6') >= 0).assertTrue();
      expect(url.indexOf('region=') < 0).assertTrue();
      expect(url.indexOf('test ak&x=1') < 0).assertTrue();
    })

    it('buildsCityHotUrlWithRegionAndPaging', 0, () => {
      const request: DiscoverApiRequest = {
        column: 'city_hot',
        region: '北京 市&x',
        page: 2,
        pageSize: 10
      };
      const url: string = buildBaiduPlaceUrl(request, 'placeholder_ak');
      expect(url.indexOf('region=%E5%8C%97%E4%BA%AC%20%E5%B8%82%26x') >= 0).assertTrue();
      expect(url.indexOf('location=') < 0).assertTrue();
      expect(url.indexOf('radius=') < 0).assertTrue();
      expect(url.indexOf('page_num=2') >= 0).assertTrue();
      expect(url.indexOf('page_size=10') >= 0).assertTrue();
      expect(url.indexOf('ak=placeholder_ak') >= 0).assertTrue();
    })

    it('rejectsMissingAkAndInvalidRequest', 0, () => {
      let missingAkCode: number = 0;
      try {
        buildBaiduPlaceUrl({ column: 'nearby', latitude: 39.9, longitude: 116.4 }, '   ');
      } catch (err) {
        missingAkCode = (err as DiscoverApiError).code;
      }
      expect(missingAkCode !== 0).assertTrue();
      expect(missingAkCode < 0).assertTrue();

      let missingCoordCode: number = 0;
      try {
        buildBaiduPlaceUrl({ column: 'nearby' }, 'placeholder_ak');
      } catch (err) {
        missingCoordCode = (err as DiscoverApiError).code;
      }
      expect(missingCoordCode < 0).assertTrue();

      let missingRegionCode: number = 0;
      try {
        buildBaiduPlaceUrl({ column: 'city_hot' }, 'placeholder_ak');
      } catch (err) {
        missingRegionCode = (err as DiscoverApiError).code;
      }
      expect(missingRegionCode < 0).assertTrue();

      let invalidPageCode: number = 0;
      try {
        buildBaiduPlaceUrl({ column: 'city_hot', region: '北京', page: 0 }, 'placeholder_ak');
      } catch (err) {
        invalidPageCode = (err as DiscoverApiError).code;
      }
      expect(invalidPageCode < 0).assertTrue();
    })

    it('mapsNormalResponseFields', 0, () => {
      const json: Object = parseFixture('{' +
        '"status":0,"total":2,"results":[' +
        '{"uid":"poi_1","name":"城市博物馆","address":"示例路 1 号",' +
        '"detail_info":{"tag":"博物馆","type":"文化场馆","distance":500,"overall_rating":4.5}},' +
        '{"uid":"poi_2","name":"河岸公园","address":"河岸路 2 号",' +
        '"detail_info":{"type":"公园","distance":800}}' +
        ']}');
      const result: DiscoverApiResult = parseBaiduPlaceResponse(json);
      expect(result.total === 2).assertTrue();
      expect(result.hasMore === false).assertTrue();
      expect(result.items.length === 2).assertTrue();

      const first: DiscoverPlaceDto = result.items[0];
      expect(first.id === 'poi_1').assertTrue();
      expect(first.name === '城市博物馆').assertTrue();
      expect(first.summary === '博物馆').assertTrue();
      expect(first.category === 'museum').assertTrue();
      expect(first.distanceMeters === 500).assertTrue();
      expect(first.hotRank === undefined).assertTrue();
      expect(first.imageUrl === undefined).assertTrue();

      const second: DiscoverPlaceDto = result.items[1];
      expect(second.id === 'poi_2').assertTrue();
      expect(second.summary === '河岸路 2 号').assertTrue();
      expect(second.category === 'park').assertTrue();
      expect(second.distanceMeters === 800).assertTrue();
    })

    it('parsesOverallRatingFromStringOrNumberAndIgnoresInvalid', 0, () => {
      const json: Object = parseFixture('{' +
        '"status":0,"total":4,"results":[' +
        '{"uid":"r1","name":"A","detail_info":{"overall_rating":"4.5"}},' +
        '{"uid":"r2","name":"B","detail_info":{"overall_rating":3.8}},' +
        '{"uid":"r3","name":"C","detail_info":{"overall_rating":"abc"}},' +
        '{"uid":"r4","name":"D","detail_info":{"overall_rating":""}}' +
        ']}');
      const result: DiscoverApiResult = parseBaiduPlaceResponse(json);
      expect(result.items.length === 4).assertTrue();
      expect(result.items[0].rating === 4.5).assertTrue();
      expect(result.items[1].rating === 3.8).assertTrue();
      expect(result.items[2].rating === undefined).assertTrue();
      expect(result.items[3].rating === undefined).assertTrue();
    })

    it('mapsCategoriesAndFallsBackToPark', 0, () => {
      expect(mapBaiduCategory('公园') === 'park').assertTrue();
      expect(mapBaiduCategory('绿地') === 'park').assertTrue();
      expect(mapBaiduCategory('广场') === 'park').assertTrue();
      expect(mapBaiduCategory('景区') === 'scenic').assertTrue();
      expect(mapBaiduCategory('风景') === 'scenic').assertTrue();
      expect(mapBaiduCategory('景点') === 'scenic').assertTrue();
      expect(mapBaiduCategory('旅游') === 'scenic').assertTrue();
      expect(mapBaiduCategory('博物馆') === 'museum').assertTrue();
      expect(mapBaiduCategory('展览') === 'museum').assertTrue();
      expect(mapBaiduCategory('科技馆') === 'museum').assertTrue();
      expect(mapBaiduCategory('图书馆') === 'museum').assertTrue();
      expect(mapBaiduCategory('文化') === 'museum').assertTrue();
      expect(mapBaiduCategory('美食') === 'food').assertTrue();
      expect(mapBaiduCategory('餐饮') === 'food').assertTrue();
      expect(mapBaiduCategory('咖啡') === 'food').assertTrue();
      expect(mapBaiduCategory('地标') === 'landmark').assertTrue();
      expect(mapBaiduCategory('大厦') === 'landmark').assertTrue();
      expect(mapBaiduCategory('建筑') === 'landmark').assertTrue();
      expect(mapBaiduCategory('遗址') === 'landmark').assertTrue();
      expect(mapBaiduCategory('未知类别') === 'park').assertTrue();
      expect(mapBaiduCategory(undefined, undefined) === 'park').assertTrue();
    })

    it('mapsEmptyResultsAndMissingFields', 0, () => {
      const empty: DiscoverApiResult = parseBaiduPlaceResponse(
        parseFixture('{"status":0,"total":20,"results":[]}'));
      expect(empty.items.length === 0).assertTrue();
      expect(empty.hasMore === false).assertTrue();
      expect(empty.total === 0).assertTrue();

      const tolerant: DiscoverApiResult = parseBaiduPlaceResponse(parseFixture('{' +
        '"status":0,"total":1,"results":[' +
        '{"uid":"poi_only","name":"只有名称"}' +
        ']}'));
      expect(tolerant.items.length === 1).assertTrue();
      const only: DiscoverPlaceDto = tolerant.items[0];
      expect(only.id === 'poi_only').assertTrue();
      expect(only.name === '只有名称').assertTrue();
      expect(only.summary === undefined).assertTrue();
      expect(only.category === 'park').assertTrue();
      expect(only.distanceMeters === undefined).assertTrue();
    })

    it('throwsSanitizedErrorOnNonZeroStatus', 0, () => {
      const json: Object = parseFixture('{' +
        '"status":210,"message":"quota https://api.map.baidu.com/place/v2/search?ak=SECRET_AK",' +
        '"results":[]}');
      let caught: DiscoverApiError | null = null;
      try {
        parseBaiduPlaceResponse(json);
      } catch (err) {
        caught = err as DiscoverApiError;
      }
      expect(caught !== null).assertTrue();
      expect(caught !== null && caught.code === 210).assertTrue();
      const message: string = caught !== null ? (caught as DiscoverApiError).message : '';
      expect(message.length > 0).assertTrue();
      expect(message.indexOf('210') >= 0).assertTrue();
      expect(message.indexOf('SECRET_AK') < 0).assertTrue();
      expect(message.indexOf('api.map.baidu.com') < 0).assertTrue();
      expect(message.indexOf('https://') < 0).assertTrue();

      let missingStatusCode: number = 0;
      try {
        parseBaiduPlaceResponse(parseFixture('{"results":[]}'));
      } catch (err) {
        missingStatusCode = (err as DiscoverApiError).code;
      }
      expect(missingStatusCode < 0).assertTrue();
    })

    it('computesHasMoreFromTotal', 0, () => {
      const firstPageJson: Object = parseFixture('{' +
        '"status":0,"total":20,"results":[{"uid":"a","name":"A"},{"uid":"b","name":"B"}]}');
      const firstPage: DiscoverApiResult = parseBaiduPlaceResponse(firstPageJson);
      expect(firstPage.hasMore === true).assertTrue();
      expect(firstPage.total === 20).assertTrue();

      const exactEnd: DiscoverApiResult = parseBaiduPlaceResponse(
        parseFixture('{"status":0,"total":8,"results":[{"uid":"a","name":"A"},{"uid":"b","name":"B"}]}'), 2, 6);
      expect(exactEnd.hasMore === false).assertTrue();

      const moreAfterPage: DiscoverApiResult = parseBaiduPlaceResponse(
        parseFixture('{"status":0,"total":9,"results":[{"uid":"a","name":"A"},{"uid":"b","name":"B"}]}'), 2, 6);
      expect(moreAfterPage.hasMore === true).assertTrue();
    })

    it('fetchRejectsInvalidRequestBeforeNetwork', 0, async () => {
      let caught: DiscoverApiError | null = null;
      try {
        await fetchDiscoverPlaces({ column: 'nearby', latitude: 39.9, longitude: 116.4 }, '');
      } catch (err) {
        caught = err as DiscoverApiError;
      }
      expect(caught !== null).assertTrue();
      expect(caught !== null && caught.code < 0).assertTrue();
    })
  })
}
