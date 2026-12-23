import { describe, it, expect } from '@ohos/hypium';
import { discoverCategoryIcon } from '../../../main/ets/common/DiscoverPlaces';
import { DiscoverPlaceDto } from '../../../main/ets/common/DiscoverDto';
import {
  DiscoverPlaceView, DiscoverViewApplyResult, applyDiscoverViewLoad, formatDistanceText,
  formatHotRankText, viewFromDto
} from '../../../main/ets/common/DiscoverView';

function makeView(id: string): DiscoverPlaceView {
  const dto: DiscoverPlaceDto = {
    id: id,
    name: id,
    category: 'park',
    distanceMeters: 500
  };
  return viewFromDto(dto);
}

export default function discoverViewTest() {
  describe('DiscoverViewTest', () => {
    it('formatsDistanceBelowOneKilometer', 0, () => {
      expect(formatDistanceText(500) === '距你约 500 米').assertTrue();
      expect(formatDistanceText(800) === '距你约 800 米').assertTrue();
      expect(formatDistanceText(999) === '距你约 999 米').assertTrue();
    })

    it('formatsDistanceKilometersWithoutTrailingZero', 0, () => {
      expect(formatDistanceText(1000) === '距你约 1 公里').assertTrue();
      expect(formatDistanceText(1500) === '距你约 1.5 公里').assertTrue();
      expect(formatDistanceText(2000) === '距你约 2 公里').assertTrue();
      expect(formatDistanceText(2050) === '距你约 2.1 公里').assertTrue();
    })

    it('returnsEmptyForInvalidDistance', 0, () => {
      expect(formatDistanceText(undefined) === '').assertTrue();
      expect(formatDistanceText(0) === '').assertTrue();
      expect(formatDistanceText(-100) === '').assertTrue();
      expect(formatDistanceText(Number.NaN) === '').assertTrue();
      expect(formatDistanceText(Number.POSITIVE_INFINITY) === '').assertTrue();
    })

    it('formatsHotRankText', 0, () => {
      expect(formatHotRankText(1) === '城市热度第 1 位').assertTrue();
      expect(formatHotRankText(12) === '城市热度第 12 位').assertTrue();
    })

    it('returnsEmptyForInvalidHotRank', 0, () => {
      expect(formatHotRankText(undefined) === '').assertTrue();
      expect(formatHotRankText(0) === '').assertTrue();
      expect(formatHotRankText(-1) === '').assertTrue();
      expect(formatHotRankText(1.5) === '').assertTrue();
      expect(formatHotRankText(Number.NaN) === '').assertTrue();
    })

    it('mapsDtoToView', 0, () => {
      const dto: DiscoverPlaceDto = {
        id: 'place_1',
        name: '城市公园',
        summary: '适合散步',
        category: 'museum',
        distanceMeters: 1500,
        hotRank: 3,
        imageUrl: 'https://example.com/a.jpg'
      };
      const view: DiscoverPlaceView = viewFromDto(dto);
      expect(view.id === 'place_1').assertTrue();
      expect(view.name === '城市公园').assertTrue();
      expect(view.summary === '适合散步').assertTrue();
      expect(view.category === 'museum').assertTrue();
      expect(view.icon.id === discoverCategoryIcon('museum').id).assertTrue();
      expect(view.distanceText === '距你约 1.5 公里').assertTrue();
      expect(view.distanceMeters === 1500).assertTrue();
      expect(view.hotRank === 3).assertTrue();
      expect(view.image === 'https://example.com/a.jpg').assertTrue();
    })

    it('mapsDtoDefaultsWhenOptionalFieldsMissing', 0, () => {
      const dto: DiscoverPlaceDto = {
        id: 'place_2',
        name: '街角小店',
        category: 'food'
      };
      const view: DiscoverPlaceView = viewFromDto(dto, 5);
      expect(view.summary === '').assertTrue();
      expect(view.distanceText === '').assertTrue();
      expect(view.distanceMeters === undefined).assertTrue();
      expect(view.hotRank === 5).assertTrue();
      expect(view.image === undefined).assertTrue();
      expect(view.icon.id === discoverCategoryIcon('food').id).assertTrue();
    })

    it('dtoHotRankOverridesFallbackRank', 0, () => {
      const dto: DiscoverPlaceDto = {
        id: 'place_3',
        name: '博物馆',
        category: 'landmark',
        hotRank: 2
      };
      const view: DiscoverPlaceView = viewFromDto(dto, 9);
      expect(view.hotRank === 2).assertTrue();
      expect(view.icon.id === discoverCategoryIcon('landmark').id).assertTrue();
    })

    it('applyViewLoadIgnoresStaleResponse', 0, () => {
      const current: DiscoverPlaceView[] = [makeView('a'), makeView('b')];
      const next: DiscoverPlaceView[] = [makeView('c')];
      const result: DiscoverViewApplyResult = applyDiscoverViewLoad(current, 'b', next, 1, 2);
      expect(result.places === current).assertTrue();
      expect(result.selectedId === 'b').assertTrue();
    })

    it('applyViewLoadAppliesLatestAndKeepsOrFallsBackSelection', 0, () => {
      const current: DiscoverPlaceView[] = [makeView('a')];
      const next: DiscoverPlaceView[] = [makeView('c'), makeView('d')];
      const kept: DiscoverViewApplyResult = applyDiscoverViewLoad(current, 'd', next, 2, 2);
      expect(kept.places === next).assertTrue();
      expect(kept.selectedId === 'd').assertTrue();

      const missing: DiscoverViewApplyResult = applyDiscoverViewLoad(current, 'missing_id', next, 2, 2);
      expect(missing.places === next).assertTrue();
      expect(missing.selectedId === 'c').assertTrue();
    })

    it('applyViewLoadEmptyListClearsSelection', 0, () => {
      const current: DiscoverPlaceView[] = [makeView('a')];
      const result: DiscoverViewApplyResult = applyDiscoverViewLoad(current, 'a', [], 1, 1);
      expect(result.places.length === 0).assertTrue();
      expect(result.selectedId === undefined).assertTrue();
    })
  })
}
