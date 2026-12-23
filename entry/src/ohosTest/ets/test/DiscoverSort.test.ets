import { describe, it, expect } from '@ohos/hypium';
import { DiscoverPlaceDto } from '../../../main/ets/common/DiscoverDto';
import { sortCityHot } from '../../../main/ets/common/DiscoverSort';

function makeDto(id: string, rating?: number, distanceMeters?: number): DiscoverPlaceDto {
  const dto: DiscoverPlaceDto = {
    id: id,
    name: id,
    category: 'park'
  };
  if (rating !== undefined) {
    dto.rating = rating;
  }
  if (distanceMeters !== undefined) {
    dto.distanceMeters = distanceMeters;
  }
  return dto;
}

export default function discoverSortTest() {
  describe('DiscoverSortTest', () => {
    it('sortsByRatingDescendingWithMissingLast', 0, () => {
      const input: DiscoverPlaceDto[] = [
        makeDto('low', 4.2, 100),
        makeDto('missing', undefined, 50),
        makeDto('high', 4.8, 900)
      ];
      const sorted: DiscoverPlaceDto[] = sortCityHot(input);
      expect(sorted.length === 3).assertTrue();
      expect(sorted[0].id === 'high').assertTrue();
      expect(sorted[1].id === 'low').assertTrue();
      expect(sorted[2].id === 'missing').assertTrue();
      expect(sorted[0].hotRank === 1).assertTrue();
      expect(sorted[1].hotRank === 2).assertTrue();
      expect(sorted[2].hotRank === 3).assertTrue();
    })

    it('sortsByDistanceAscendingWhenRatingTies', 0, () => {
      const input: DiscoverPlaceDto[] = [
        makeDto('far', 4.5, 1200),
        makeDto('no_distance', 4.5, undefined),
        makeDto('near', 4.5, 300)
      ];
      const sorted: DiscoverPlaceDto[] = sortCityHot(input);
      expect(sorted[0].id === 'near').assertTrue();
      expect(sorted[1].id === 'far').assertTrue();
      expect(sorted[2].id === 'no_distance').assertTrue();
      expect(sorted[0].hotRank === 1).assertTrue();
      expect(sorted[2].hotRank === 3).assertTrue();
    })

    it('sortsByIdAscendingWhenRatingAndDistanceTie', 0, () => {
      const input: DiscoverPlaceDto[] = [
        makeDto('b', 4.5, 500),
        makeDto('c', 4.5, 500),
        makeDto('a', 4.5, 500)
      ];
      const sorted: DiscoverPlaceDto[] = sortCityHot(input);
      expect(sorted[0].id === 'a').assertTrue();
      expect(sorted[1].id === 'b').assertTrue();
      expect(sorted[2].id === 'c').assertTrue();
    })

    it('doesNotMutateInputAndReturnsNewObjects', 0, () => {
      const first: DiscoverPlaceDto = makeDto('b', 4.0, 200);
      const second: DiscoverPlaceDto = makeDto('a', 4.8, 400);
      const input: DiscoverPlaceDto[] = [first, second];
      const sorted: DiscoverPlaceDto[] = sortCityHot(input);
      expect(input[0] === first && input[1] === second).assertTrue();
      expect(first.hotRank === undefined).assertTrue();
      expect(second.hotRank === undefined).assertTrue();
      expect(sorted[0] !== second && sorted[1] !== first).assertTrue();
      expect(sorted[0].id === 'a').assertTrue();
      expect(sorted[1].id === 'b').assertTrue();
    })

    it('returnsEmptyArrayForEmptyInput', 0, () => {
      const sorted: DiscoverPlaceDto[] = sortCityHot([]);
      expect(sorted.length === 0).assertTrue();
    })
  })
}
