import { describe, it, expect } from '@ohos/hypium';
import {
  formatDateSec, seasonOf, TravelPhoto, buildImportPickerPreset, filterNewImportUris, importedSourceUris
} from '../../../main/ets/common/TravelLibrary';

function makePhoto(id: string, sourceUri?: string): TravelPhoto {
  const photo: TravelPhoto = { id, path: '/tmp/' + id, takenDate: '2026-12-24', place: '', theme: '冬' };
  if (sourceUri !== undefined) {
    photo.sourceUri = sourceUri;
  }
  return photo;
}

export default function travelLibraryTest() {
  describe('TravelLibraryTest', () => {
    it('formatsLocalDateFromEpochSeconds', 0, () => {
      const localNoon: number = new Date(2026, 9, 1, 12, 0, 0).getTime() / 1000;
      expect(formatDateSec(localNoon) === '2026-10-01').assertTrue();
      const springNoon: number = new Date(2026, 2, 5, 12, 0, 0).getTime() / 1000;
      expect(formatDateSec(springNoon) === '2026-03-05').assertTrue();
      expect(formatDateSec(Number.NaN) === '未知日期').assertTrue();
      expect(formatDateSec(Number.POSITIVE_INFINITY) === '未知日期').assertTrue();
    })

    it('mapsMonthsToSeasons', 0, () => {
      expect(seasonOf('2026-03-01') === '春').assertTrue();
      expect(seasonOf('2026-05-31') === '春').assertTrue();
      expect(seasonOf('2026-06-01') === '夏').assertTrue();
      expect(seasonOf('2026-08-31') === '夏').assertTrue();
      expect(seasonOf('2026-09-01') === '秋').assertTrue();
      expect(seasonOf('2026-11-30') === '秋').assertTrue();
      expect(seasonOf('2026-12-01') === '冬').assertTrue();
      expect(seasonOf('2026-01-15') === '冬').assertTrue();
      expect(seasonOf('2026-02-28') === '冬').assertTrue();
      expect(seasonOf('未知日期') === '旅行影像').assertTrue();
    })

    it('buildsPickerPresetFromSourceUris', 0, () => {
      const photos: TravelPhoto[] = [
        makePhoto('a', 'uri://a'),
        makePhoto('b'),
        makePhoto('c', 'uri://c'),
        makePhoto('d', 'uri://c')
      ];
      expect(importedSourceUris(photos).size === 2).assertTrue();
      const preset = buildImportPickerPreset(photos);
      expect(preset.uris.join(',') === 'uri://c,uri://a').assertTrue();
      expect(preset.maxSelectNumber === 52).assertTrue();
      expect(filterNewImportUris(['uri://c', 'uri://new', 'uri://a'], photos).join(',') === 'uri://new').assertTrue();
      expect(filterNewImportUris(['uri://x'], []).join(',') === 'uri://x').assertTrue();
    })

    it('capsPickerPresetAt450AndMaxSelect500', 0, () => {
      const photos: TravelPhoto[] = [];
      for (let i: number = 0; i < 460; i++) {
        photos.push(makePhoto('p' + i, 'uri://p' + i));
      }
      const preset = buildImportPickerPreset(photos);
      expect(preset.uris.length === 450).assertTrue();
      expect(preset.maxSelectNumber === 500).assertTrue();
    })
  })
}
