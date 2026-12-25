import { describe, it, expect } from '@ohos/hypium';
import {
  applyLetterPhotoSelection,
  createDraft,
  getLetterPhotoPaths,
  getLetterPhotoSourceIds,
  TimeLetter
} from '../../../main/ets/common/TimeLetter';
import {
  isLetterPhotoPathForFilesDir,
  letterPhotoDirForFilesDir,
  letterPhotoRootForFilesDir,
  sanitizeLetterDirName
} from '../../../main/ets/common/LetterPhotoStore';

export default function letterPhotoStoreTest() {
  describe('LetterPhotoStoreTest', () => {
    it('sanitizesLetterIdsWithoutCollisions', 0, () => {
      const slash: string = sanitizeLetterDirName('letter_a/b');
      const underscore: string = sanitizeLetterDirName('letter_a_b');
      expect(slash !== underscore).assertTrue();
      expect(slash.indexOf('/') < 0).assertTrue();
      expect(sanitizeLetterDirName('').length > 0).assertTrue();
      expect(sanitizeLetterDirName('..') !== '.' && sanitizeLetterDirName('..') !== '..').assertTrue();
      const longId: string = 'letter_' + 'x'.repeat(300);
      expect(sanitizeLetterDirName(longId).length <= 120).assertTrue();
    })

    it('buildsLetterPhotoPathsUnderFilesDir', 0, () => {
      const filesDir: string = '/data/app/files';
      const root: string = letterPhotoRootForFilesDir(filesDir);
      expect(root === filesDir + '/letter_photos').assertTrue();
      const dir: string = letterPhotoDirForFilesDir(filesDir, 'letter1');
      expect(dir === root + '/letter1').assertTrue();
      expect(letterPhotoDirForFilesDir(filesDir, 'letter_1') === root + '/' + sanitizeLetterDirName('letter_1'))
        .assertTrue();
      expect(isLetterPhotoPathForFilesDir(filesDir, dir + '/a.jpg')).assertTrue();
      expect(isLetterPhotoPathForFilesDir(filesDir, root + '_backup/a.jpg')).assertFalse();
      expect(isLetterPhotoPathForFilesDir(filesDir, filesDir + '/travel_photos/a.jpg')).assertFalse();
    })

    it('readsLegacyAndMultiPhotoSelections', 0, () => {
      const legacy: TimeLetter = createDraft('', '', 0, 'default', 'calm', '/files/travel_photos/old.jpg');
      expect(getLetterPhotoPaths(legacy).join(',') === '/files/travel_photos/old.jpg').assertTrue();
      expect(getLetterPhotoSourceIds(legacy).join(',') === '').assertTrue();

      applyLetterPhotoSelection(legacy, ['/files/letter_photos/letter_1/a.jpg', '/files/letter_photos/letter_1/b.jpg'],
        ['home_a', '']);
      expect(getLetterPhotoPaths(legacy).length === 2).assertTrue();
      expect(legacy.photoPath === '/files/letter_photos/letter_1/a.jpg').assertTrue();
      expect(getLetterPhotoSourceIds(legacy).join(',') === 'home_a,').assertTrue();

      applyLetterPhotoSelection(legacy, [], []);
      expect(getLetterPhotoPaths(legacy).length === 0).assertTrue();
      expect(legacy.photoPath === undefined).assertTrue();
      expect(legacy.photoPaths === undefined).assertTrue();
      expect(legacy.photoSourceIds === undefined).assertTrue();
    })
  })
}
