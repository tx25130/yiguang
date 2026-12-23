import { describe, it, expect } from '@ohos/hypium';
import { GeoPoint, wgs84ToBd09 } from '../../../main/ets/common/CoordinateTransform';

export default function coordinateTransformTest() {
  describe('CoordinateTransformTest', () => {
    it('convertsKnownTiananmenPointWithinTolerance', 0, () => {
      const result: GeoPoint = wgs84ToBd09(39.908692, 116.397477);
      // 公开 WGS-84 → GCJ-02 → BD-09 换算结果，允许 ±0.0001
      expect(Math.abs(result.latitude - 39.91643483) <= 0.0001).assertTrue();
      expect(Math.abs(result.longitude - 116.41009356) <= 0.0001).assertTrue();
    })

    it('convertsKnownBeijingPointWithinTolerance', 0, () => {
      const result: GeoPoint = wgs84ToBd09(39.9042, 116.4074);
      expect(Math.abs(result.latitude - 39.91186534) <= 0.0001).assertTrue();
      expect(Math.abs(result.longitude - 116.42004633) <= 0.0001).assertTrue();
    })

    it('returnsOriginalValuesForInvalidInput', 0, () => {
      const nanResult: GeoPoint = wgs84ToBd09(Number.NaN, 116.397477);
      expect(Number.isNaN(nanResult.latitude)).assertTrue();
      expect(nanResult.longitude === 116.397477).assertTrue();

      const infiniteResult: GeoPoint = wgs84ToBd09(39.908692, Number.POSITIVE_INFINITY);
      expect(infiniteResult.latitude === 39.908692).assertTrue();
      expect(infiniteResult.longitude === Number.POSITIVE_INFINITY).assertTrue();

      const outOfRangeLat: GeoPoint = wgs84ToBd09(91, 116.397477);
      expect(outOfRangeLat.latitude === 91).assertTrue();
      expect(outOfRangeLat.longitude === 116.397477).assertTrue();

      const outOfRangeLng: GeoPoint = wgs84ToBd09(39.908692, 181);
      expect(outOfRangeLng.latitude === 39.908692).assertTrue();
      expect(outOfRangeLng.longitude === 181).assertTrue();
    })
  })
}
