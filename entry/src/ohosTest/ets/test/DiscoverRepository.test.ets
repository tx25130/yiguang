import { describe, it, expect } from '@ohos/hypium';
import { DiscoverPlace } from '../../../main/ets/common/DiscoverPlaces';
import {
  DISCOVER_COLUMN_NEARBY,
  DISCOVER_COLUMN_CITY_HOT,
  DiscoverColumnLoader,
  applyDiscoverColumnLoad,
  loadDiscoverColumn,
  loadDiscoverColumnWithFallback,
  resolveSelectedPlaceId
} from '../../../main/ets/common/DiscoverRepository';

export default function discoverRepositoryTest() {
  describe('DiscoverRepositoryTest', () => {
    it('loadsNearbyColumn', 0, async () => {
      const places = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 0);
      expect(places.length === 6).assertTrue();
    })

    it('loadsCityHotColumn', 0, async () => {
      const places = await loadDiscoverColumn(DISCOVER_COLUMN_CITY_HOT, 0);
      expect(places.length === 6).assertTrue();
    })

    it('fallsBackForUnknownColumn', 0, async () => {
      const places = await loadDiscoverColumn(99, 0);
      expect(places.length === 0).assertTrue();
    })

    it('keepsPreviousSelectionWhenPresent', 0, () => {
      const next = resolveSelectedPlaceId('id_b', ['id_a', 'id_b']);
      expect(next === 'id_b').assertTrue();
    })

    it('fallsBackToFirstWhenSelectionMissing', 0, () => {
      const next = resolveSelectedPlaceId('id_x', ['id_a', 'id_b']);
      expect(next === 'id_a').assertTrue();
    })

    it('returnsUndefinedForEmptyList', 0, () => {
      const next = resolveSelectedPlaceId('id_a', []);
      expect(next === undefined).assertTrue();
    })

    it('failingLoaderRejects', 0, async () => {
      const failingLoader: DiscoverColumnLoader = (columnIndex: number,
        revision: number): Promise<DiscoverPlace[]> => Promise.reject(new Error('loader failed'));
      let message: string = '';
      try {
        await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 0, failingLoader);
      } catch (err) {
        message = (err as Error).message;
      }
      expect(message === 'loader failed').assertTrue();
    })

    it('fallbackUsesLocalDataOnLoaderFailure', 0, async () => {
      const failingLoader: DiscoverColumnLoader = (columnIndex: number,
        revision: number): Promise<DiscoverPlace[]> => Promise.reject(new Error('loader failed'));
      const result = await loadDiscoverColumnWithFallback(DISCOVER_COLUMN_NEARBY, 0, failingLoader);
      expect(result.places.length === 6).assertTrue();
      expect(result.usedFallback).assertTrue();
    })

    it('defaultLoaderDoesNotMarkFallback', 0, async () => {
      const result = await loadDiscoverColumnWithFallback(DISCOVER_COLUMN_NEARBY, 0);
      expect(result.places.length === 6).assertTrue();
      expect(result.usedFallback === false).assertTrue();
    })

    it('staleResponseDoesNotOverwrite', 0, async () => {
      const currentPlaces = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 0);
      const nextPlaces = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 1);
      const result = applyDiscoverColumnLoad(currentPlaces, 'previous_id', nextPlaces, 1, 2);
      expect(result.places === currentPlaces).assertTrue();
      expect(result.selectedId === 'previous_id').assertTrue();
    })

    it('latestResponseAppliesAndKeepsSelection', 0, async () => {
      const currentPlaces = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 0);
      const nextPlaces = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 1);
      const keptId: string = nextPlaces[1].id;
      const kept = applyDiscoverColumnLoad(currentPlaces, keptId, nextPlaces, 2, 2);
      expect(kept.places === nextPlaces).assertTrue();
      expect(kept.selectedId === keptId).assertTrue();

      const missing = applyDiscoverColumnLoad(currentPlaces, 'missing_id', nextPlaces, 2, 2);
      expect(missing.places === nextPlaces).assertTrue();
      expect(missing.selectedId === nextPlaces[0].id).assertTrue();
    })

    it('emptyListClearsSelection', 0, async () => {
      const currentPlaces = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 0);
      const result = applyDiscoverColumnLoad(currentPlaces, currentPlaces[0].id, [], 1, 1);
      expect(result.places.length === 0).assertTrue();
      expect(result.selectedId === undefined).assertTrue();
    })
  })
}
