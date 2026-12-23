import abilityTest from './Ability.test'
import themeRulesTest from './ThemeRules.test'
import travelLibraryTest from './TravelLibrary.test'
import discoverRepositoryTest from './DiscoverRepository.test'
import httpClientTest from './HttpClient.test'
import coordinateTransformTest from './CoordinateTransform.test'
import discoverApiTest from './DiscoverApi.test'
import discoverViewTest from './DiscoverView.test'
import discoverConfigTest from './DiscoverConfig.test'
import discoverSortTest from './DiscoverSort.test'
import discoverGeocodeTest from './DiscoverGeocode.test'
import discoverCacheTest from './DiscoverCache.test'

export default function testsuite() {
  abilityTest()
  themeRulesTest()
  travelLibraryTest()
  discoverRepositoryTest()
  httpClientTest()
  coordinateTransformTest()
  discoverApiTest()
  discoverViewTest()
  discoverConfigTest()
  discoverSortTest()
  discoverGeocodeTest()
  discoverCacheTest()
}
