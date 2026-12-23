import { describe, it, expect } from '@ohos/hypium';
import { common } from '@kit.AbilityKit';
import { GeoPoint } from '../../../main/ets/common/CoordinateTransform';
import { DiscoverRemoteConfig } from '../../../main/ets/common/DiscoverConfig';
import {
  buildReverseGeocodeUrl,
  fetchCityByLocation,
  getOrFetchCurrentCity,
  parseReverseGeocodeCity
} from '../../../main/ets/common/DiscoverGeocode';

function parseFixture(text: string): Object {
  return JSON.parse(text) as Object;
}

export default function discoverGeocodeTest() {
  describe('DiscoverGeocodeTest', () => {
    it('buildsReverseGeocodeUrlWithLocationAndEncodedAk', 0, () => {
      const point: GeoPoint = { latitude: 39.908692, longitude: 116.397477 };
      const url: string = buildReverseGeocodeUrl(point, 'test ak&x=1');
      expect(url.indexOf('https://api.map.baidu.com/reverse_geocoding/v3/?') === 0).assertTrue();
      expect(url.indexOf('location=39.908692,116.397477') >= 0).assertTrue();
      expect(url.indexOf('coordtype=bd09ll') >= 0).assertTrue();
      expect(url.indexOf('output=json') >= 0).assertTrue();
      expect(url.indexOf('ak=test%20ak%26x%3D1') >= 0).assertTrue();
      expect(url.indexOf('test ak&x=1') < 0).assertTrue();
    })

    it('rejectsMissingAkWithoutLeakingUrlOrAk', 0, () => {
      const point: GeoPoint = { latitude: 39.908692, longitude: 116.397477 };
      let caught: Error | null = null;
      try {
        buildReverseGeocodeUrl(point, '   ');
      } catch (err) {
        caught = err as Error;
      }
      expect(caught !== null).assertTrue();
      const message: string = caught !== null ? (caught as Error).message : '';
      expect(message.length > 0).assertTrue();
      expect(message.indexOf('api.map.baidu.com') < 0).assertTrue();
      expect(message.indexOf('https://') < 0).assertTrue();
    })

    it('parsesCityFromSuccessfulResponse', 0, () => {
      const json: Object = parseFixture('{' +
        '"status":0,"result":{"addressComponent":{"city":"北京市","province":"北京市"}}}');
      expect(parseReverseGeocodeCity(json) === '北京市').assertTrue();
    })

    it('fallsBackToProvinceWhenCityEmptyOrMissing', 0, () => {
      const emptyCity: Object = parseFixture('{' +
        '"status":0,"result":{"addressComponent":{"city":"","province":"北京市"}}}');
      expect(parseReverseGeocodeCity(emptyCity) === '北京市').assertTrue();

      const blankCity: Object = parseFixture('{' +
        '"status":0,"result":{"addressComponent":{"city":"   ","province":"上海市"}}}');
      expect(parseReverseGeocodeCity(blankCity) === '上海市').assertTrue();

      const missingCity: Object = parseFixture('{' +
        '"status":0,"result":{"addressComponent":{"province":"天津市"}}}');
      expect(parseReverseGeocodeCity(missingCity) === '天津市').assertTrue();
    })

    it('returnsUndefinedForNonZeroStatusOrInvalidResponse', 0, () => {
      const permissionError: Object = parseFixture('{' +
        '"status":240,"message":"APP service unauthorized https://api.map.baidu.com/reverse_geocoding/v3/?ak=SECRET_AK",' +
        '"result":{"addressComponent":{"city":"北京市","province":"北京市"}}}');
      const permissionCity: string | undefined = parseReverseGeocodeCity(permissionError);
      expect(permissionCity === undefined).assertTrue();

      const stringStatus: Object = parseFixture('{' +
        '"status":"0","result":{"addressComponent":{"city":"北京市"}}}');
      expect(parseReverseGeocodeCity(stringStatus) === undefined).assertTrue();

      const missingStatus: Object = parseFixture('{"result":{"addressComponent":{"city":"北京市"}}}');
      expect(parseReverseGeocodeCity(missingStatus) === undefined).assertTrue();

      const emptyAddress: Object = parseFixture('{' +
        '"status":0,"result":{"addressComponent":{"city":"","province":"","district":"东城区"}}}');
      expect(parseReverseGeocodeCity(emptyAddress) === undefined).assertTrue();

      const noAddress: Object = parseFixture('{"status":0,"result":{}}');
      expect(parseReverseGeocodeCity(noAddress) === undefined).assertTrue();

      expect(parseReverseGeocodeCity(parseFixture('[]')) === undefined).assertTrue();
      expect(parseReverseGeocodeCity(parseFixture('"text"')) === undefined).assertTrue();
    })

    it('fetchReturnsUndefinedInsteadOfThrowingOnFailure', 0, async () => {
      const point: GeoPoint = { latitude: 39.908692, longitude: 116.397477 };
      const city: string | undefined = await fetchCityByLocation(point, '');
      expect(city === undefined).assertTrue();
    })

    it('prefersConfiguredCityOverLocation', 0, async () => {
      const context = {} as common.Context;
      const config: DiscoverRemoteConfig = { ak: 'test_ak', city: '  杭州市  ' };
      const city: string | undefined = await getOrFetchCurrentCity(context, config);
      expect(city === '杭州市').assertTrue();
    })
  })
}
