import { abilityDelegatorRegistry } from '@kit.TestKit';
import { fileIo } from '@kit.CoreFileKit';
import { describe, it, expect } from '@ohos/hypium';
import {
  importIntoDirectory, parseExifDate, resolveImportSelection, formatDateSec, seasonOf, TravelPhoto, buildImportPickerPreset, filterNewImportUris, importedSourceUris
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
    it('importsOnlyDecodableImagesAndCleansUpFailures', 0, async () => {
      const ctx = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      const dir = ctx.cacheDir + '/import_test_' + Date.now().toString();
      const valid = dir + '/source.png';
      const duplicate = dir + '/copy.png';
      const invalid = dir + '/broken.jpg';
      await fileIo.mkdir(dir);
      try {
        // 独立的 32×32 纯色 PNG，测试模块不依赖主包的资源 ID。
        const data = new Uint8Array([
          137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, 0, 0, 0, 32,
          0, 0, 0, 32, 8, 0, 0, 0, 0, 86, 17, 37, 40, 0, 0, 0, 58, 73, 68, 65,
          84, 120, 1, 133, 193, 1, 1, 0, 0, 8, 128, 32, 243, 255, 231, 122, 144, 48, 203, 79,
          130, 4, 9, 18, 36, 72, 144, 32, 65, 130, 4, 9, 18, 36, 72, 144, 32, 65, 130, 4,
          9, 18, 36, 72, 144, 32, 65, 130, 4, 9, 18, 36, 72, 144, 112, 163, 61, 1, 63, 226,
          235, 110, 44, 0, 0, 0, 0, 73, 69, 78, 68, 174, 66, 96, 130
        ]);
        for (const path of [valid, duplicate, invalid]) {
          const file = fileIo.openSync(path, fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY);
          try {
            if (path === invalid) fileIo.writeSync(file.fd, 'invalid');
            else fileIo.writeSync(file.fd, data.buffer as ArrayBuffer);
          } finally {
            fileIo.closeSync(file);
          }
        }
        const outcome = await importIntoDirectory(dir, [valid, valid, duplicate, invalid], []);
        expect(outcome.added.length === 1 && outcome.duplicates === 2).assertTrue();
        expect(outcome.failedUris.length === 1 && outcome.failedUris[0] === invalid).assertTrue();
        expect((await fileIo.listFile(dir)).length === 4).assertTrue();
      } finally {
        const names = await fileIo.listFile(dir);
        for (const name of names) await fileIo.unlink(dir + '/' + name);
        await fileIo.rmdir(dir);
      }
    })

    it('countsOnlyExplicitDuplicates', 0, () => {
      const photos = [makePhoto('a', 'uri:a'), makePhoto('b', 'uri:b')];
      const uris = ['uri:a', 'uri:b', 'uri:new'];
      const custom = resolveImportSelection(uris, photos, []);
      const plain = resolveImportSelection(uris, photos, ['uri:a']);
      expect(custom.duplicates === 2 && custom.newUris.join() === 'uri:new').assertTrue();
      expect(plain.duplicates === 1 && plain.newUris.join() === 'uri:new').assertTrue();
      const preset = resolveImportSelection(['uri:a'], photos, ['uri:a']);
      expect(preset.duplicates === 0 && preset.newUris.length === 0).assertTrue();
    })

    it('rejectsInvalidExifDates', 0, () => {
      expect(parseExifDate('2024:02:29 10:20:00') === '2024-02-29').assertTrue();
      expect(parseExifDate('2026:02:29') === '').assertTrue();
      expect(parseExifDate('2026:02:30 10:20:00') === '').assertTrue();
      expect(parseExifDate('2026:13:01') === '').assertTrue();
      expect(parseExifDate('') === '').assertTrue();
    })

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
