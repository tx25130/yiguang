import { describe, it, expect } from '@ohos/hypium';
import { compareVersionNames, normalizeVersionTag } from '../../../main/ets/common/AppVersion';

export default function appVersionTest() {
  describe('AppVersionTest', () => {
    it('normalizesVersionTags', 0, () => {
      expect(normalizeVersionTag(' v1.2.0 ') === '1.2.0').assertTrue();
      expect(normalizeVersionTag('V1.2.0') === '1.2.0').assertTrue();
      expect(normalizeVersionTag('1.2.0-beta.1') === '1.2.0').assertTrue();
      expect(normalizeVersionTag('1.2.0') === '1.2.0').assertTrue();
    })

    it('comparesNumericVersionSegments', 0, () => {
      expect(compareVersionNames('v1.3.0', '1.2.0') === 1).assertTrue();
      expect(compareVersionNames('1.2.0', 'v1.2.0') === 0).assertTrue();
      expect(compareVersionNames('1.10.0', '1.2.9') === 1).assertTrue();
      expect(compareVersionNames('1.2', '1.2.0') === 0).assertTrue();
      expect(compareVersionNames('1.2.0', '1.2.1') === -1).assertTrue();
    })

    it('handlesMissingOrNonNumericSegments', 0, () => {
      expect(compareVersionNames('1.2.0', '') === 1).assertTrue();
      expect(compareVersionNames('1.2.x', '1.2.0') === 0).assertTrue();
      expect(compareVersionNames('2.0.0-rc1', '1.9.9') === 1).assertTrue();
    })
  })
}
