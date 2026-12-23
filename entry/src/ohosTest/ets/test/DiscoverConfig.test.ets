import { describe, it, expect } from '@ohos/hypium';
import { DiscoverRemoteConfig, parseDiscoverConfig } from '../../../main/ets/common/DiscoverConfig';

export default function discoverConfigTest() {
  describe('DiscoverConfigTest', () => {
    it('parsesAkAndCity', 0, () => {
      const config: DiscoverRemoteConfig | null = parseDiscoverConfig('{"ak":"test_ak","city":"北京"}');
      expect(config !== null).assertTrue();
      expect(config !== null && config.ak === 'test_ak').assertTrue();
      expect(config !== null && config.city === '北京').assertTrue();
    })

    it('parsesAkOnlyAndTrimsWhitespace', 0, () => {
      const config: DiscoverRemoteConfig | null = parseDiscoverConfig('{"ak":"  test_ak  "}');
      expect(config !== null).assertTrue();
      expect(config !== null && config.ak === 'test_ak').assertTrue();
      expect(config !== null && config.city === undefined).assertTrue();
    })

    it('ignoresEmptyOrNonStringCity', 0, () => {
      const emptyCity: DiscoverRemoteConfig | null = parseDiscoverConfig('{"ak":"test_ak","city":"   "}');
      expect(emptyCity !== null && emptyCity.city === undefined).assertTrue();
      const numericCity: DiscoverRemoteConfig | null = parseDiscoverConfig('{"ak":"test_ak","city":123}');
      expect(numericCity !== null && numericCity.city === undefined).assertTrue();
    })

    it('rejectsInvalidOrMissingAk', 0, () => {
      expect(parseDiscoverConfig('') === null).assertTrue();
      expect(parseDiscoverConfig('   ') === null).assertTrue();
      expect(parseDiscoverConfig('null') === null).assertTrue();
      expect(parseDiscoverConfig('[]') === null).assertTrue();
      expect(parseDiscoverConfig('{bad json') === null).assertTrue();
      expect(parseDiscoverConfig('{}') === null).assertTrue();
      expect(parseDiscoverConfig('{"ak":""}') === null).assertTrue();
      expect(parseDiscoverConfig('{"ak":"   "}') === null).assertTrue();
      expect(parseDiscoverConfig('{"ak":123}') === null).assertTrue();
    })
  })
}
