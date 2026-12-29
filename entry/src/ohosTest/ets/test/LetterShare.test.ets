import { describe, it, expect } from '@ohos/hypium';
import {
  LETTER_SHARE_FORMAT_VERSION, LETTER_SHARE_KIND, LetterShareManifest, buildLetterShareFileName,
  createLetterShareManifest, isLetterSharePhotoPathForLetter, isSafeLetterShareRelativePath,
  mergeImportedLetters, parseLetterShareLetters, parseLetterShareManifest, parseLetterSharePackage,
  prepareImportedLetter, selectLetterShareItems, validateLetterShareConsistency
} from '../../../main/ets/common/LetterShare';
import { getLetterPhotoPaths, TimeLetter } from '../../../main/ets/common/TimeLetter';

function rejected(action: () => void): boolean {
  try {
    action();
    return false;
  } catch (err) {
    return true;
  }
}

function baseLetter(id: string, status: 'waiting' | 'arrived' | 'draft', arriveAt: number): TimeLetter {
  return {
    id: id,
    title: '测试信-' + id,
    content: '正文-' + id,
    status: status,
    createdAt: 100,
    arriveAt: arriveAt,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
}

function sampleManifest(): LetterShareManifest {
  return {
    formatVersion: LETTER_SHARE_FORMAT_VERSION,
    kind: LETTER_SHARE_KIND,
    appVersion: '2.1.1',
    versionCode: 2001001,
    exportedAt: 1798300000000,
    letterCount: 2,
    photoCount: 1,
    files: [{ path: 'letter_photos/letter1/a.jpg', size: 128 }]
  };
}

function sampleLetters(): TimeLetter[] {
  const withPhoto: TimeLetter = baseLetter('letter1', 'arrived', 500);
  withPhoto.photoPath = 'letter_photos/letter1/a.jpg';
  withPhoto.photoPaths = ['letter_photos/letter1/a.jpg'];
  withPhoto.photoSourceIds = ['home_photo_1'];
  const plain: TimeLetter = baseLetter('letter2', 'waiting', 2000);
  return [withPhoto, plain];
}

export default function letterShareTest() {
  describe('LetterShareTest', () => {
    it('parsesAndValidatesLetterSharePackage', 0, () => {
      const manifest: LetterShareManifest = parseLetterShareManifest(JSON.stringify(sampleManifest()));
      const letters: TimeLetter[] = parseLetterShareLetters(JSON.stringify(sampleLetters()));
      validateLetterShareConsistency(manifest, letters);
      expect(manifest.letterCount === 2 && manifest.photoCount === 1).assertTrue();
      expect(letters.length === 2).assertTrue();
      expect(letters[0].photoPath === 'letter_photos/letter1/a.jpg').assertTrue();
      expect(getLetterPhotoPaths(letters[0]).length === 1).assertTrue();
      expect(letters[0].photoSourceIds === undefined).assertTrue();

      const parsed = parseLetterSharePackage(JSON.stringify(sampleManifest()), JSON.stringify(sampleLetters()));
      expect(parsed.manifest.kind === LETTER_SHARE_KIND && parsed.letters.length === 2).assertTrue();
      expect(isSafeLetterShareRelativePath('letter_photos/letter1/a.jpg')).assertTrue();
      expect(isLetterSharePhotoPathForLetter('letter_photos/letter1/a.jpg', 'letter1')).assertTrue();
      expect(buildLetterShareFileName(1234) === 'yiguang_letters_1234.yiguangletter').assertTrue();
    })

    it('rejectsInvalidManifestAndUnsafePaths', 0, () => {
      const badVersion: LetterShareManifest = sampleManifest();
      badVersion.formatVersion = 2;
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(badVersion)))).assertTrue();

      const badKind: LetterShareManifest = sampleManifest();
      badKind.kind = 'other';
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(badKind)))).assertTrue();

      const badPath: LetterShareManifest = sampleManifest();
      badPath.files[0].path = 'letter_photos/letter1/../evil.jpg';
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(badPath)))).assertTrue();

      const badDir: LetterShareManifest = sampleManifest();
      badDir.files[0].path = 'travel_photos/a.jpg';
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(badDir)))).assertTrue();

      const duplicateFile: LetterShareManifest = sampleManifest();
      duplicateFile.files.push({ path: 'letter_photos/letter1/a.jpg', size: 128 });
      duplicateFile.photoCount = 2;
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(duplicateFile)))).assertTrue();

      const countMismatch: LetterShareManifest = sampleManifest();
      countMismatch.photoCount = 2;
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(countMismatch)))).assertTrue();

      const wrongLetterDir: TimeLetter[] = sampleLetters();
      wrongLetterDir[0].photoPaths = ['letter_photos/letter2/a.jpg'];
      wrongLetterDir[0].photoPath = 'letter_photos/letter2/a.jpg';
      expect(rejected(() => parseLetterShareLetters(JSON.stringify(wrongLetterDir)))).assertTrue();

      const duplicateLetterPhoto: TimeLetter[] = sampleLetters();
      duplicateLetterPhoto[0].photoPaths = ['letter_photos/letter1/a.jpg', 'letter_photos/letter1/a.jpg'];
      expect(rejected(() => parseLetterShareLetters(JSON.stringify(duplicateLetterPhoto)))).assertTrue();

      const missingRef: TimeLetter[] = sampleLetters();
      missingRef[0].photoPaths = [];
      missingRef[0].photoPath = '';
      expect(rejected(() => validateLetterShareConsistency(sampleManifest(), missingRef))).assertTrue();

      const orphanFile: LetterShareManifest = sampleManifest();
      orphanFile.files.push({ path: 'letter_photos/letter1/b.jpg', size: 10 });
      orphanFile.photoCount = 2;
      expect(rejected(() => validateLetterShareConsistency(orphanFile, sampleLetters()))).assertTrue();

      const badVersionCode: LetterShareManifest = sampleManifest();
      badVersionCode.exportedAt = 0;
      expect(rejected(() => parseLetterShareManifest(JSON.stringify(badVersionCode)))).assertTrue();
    })

    it('resolvesImportedStatusByArrivalTime', 0, () => {
      const now: number = 1000;
      const futureWaiting: TimeLetter = prepareImportedLetter(baseLetter('w1', 'waiting', 2000), now);
      const futureArrived: TimeLetter = prepareImportedLetter(baseLetter('a1', 'arrived', 2000), now);
      const pastWaiting: TimeLetter = prepareImportedLetter(baseLetter('w2', 'waiting', 500), now);
      const pastArrived: TimeLetter = prepareImportedLetter(baseLetter('a2', 'arrived', 500), now);
      const draft: TimeLetter = prepareImportedLetter(baseLetter('d1', 'draft', 500), now);
      expect(futureWaiting.status === 'waiting' && futureWaiting.isRead === undefined).assertTrue();
      expect(futureArrived.status === 'waiting' && futureArrived.isRead === undefined).assertTrue();
      expect(pastWaiting.status === 'arrived' && pastWaiting.isRead === false).assertTrue();
      expect(pastArrived.status === 'arrived' && pastArrived.isRead === false).assertTrue();
      expect(draft.status === 'draft' && draft.isRead === undefined).assertTrue();

      const withSource: TimeLetter = baseLetter('s1', 'arrived', 500);
      withSource.photoSourceIds = ['home_1'];
      expect(prepareImportedLetter(withSource, now).photoSourceIds === undefined).assertTrue();
      expect(withSource.photoSourceIds?.[0] === 'home_1').assertTrue();
    })

    it('mergesImportedLettersSkippingDuplicates', 0, () => {
      const current: TimeLetter[] = [baseLetter('letter1', 'waiting', 1500)];
      const incoming: TimeLetter[] = [
        baseLetter('letter1', 'arrived', 500),
        baseLetter('letter2', 'waiting', 2000),
        baseLetter('letter3', 'arrived', 500),
        baseLetter('letter4', 'draft', 500),
        baseLetter('letter2', 'waiting', 2000)
      ];
      const result = mergeImportedLetters(current, incoming, 1000);
      expect(result.letters.length === 4).assertTrue();
      expect(result.imported.length === 3).assertTrue();
      expect(result.skipped === 2).assertTrue();
      expect(result.letters[0].id === 'letter1' && result.letters[0].status === 'waiting').assertTrue();
      expect(result.imported[0].id === 'letter2' && result.imported[0].status === 'waiting').assertTrue();
      expect(result.imported[1].id === 'letter3' && result.imported[1].status === 'arrived' &&
        result.imported[1].isRead === false).assertTrue();
      expect(result.imported[2].id === 'letter4' && result.imported[2].status === 'draft').assertTrue();
    })

    it('selectsLettersAndBuildsManifest', 0, () => {
      const selected: TimeLetter[] = selectLetterShareItems(sampleLetters(), new Set<string>(['letter2']));
      expect(selected.length === 1 && selected[0].id === 'letter2').assertTrue();
      const manifest: LetterShareManifest = createLetterShareManifest('2.1.1', 2001001, 1798300000000, 1,
        [{ path: 'letter_photos/letter1/a.jpg', size: 128 }]);
      expect(manifest.letterCount === 1 && manifest.photoCount === 1).assertTrue();
      expect(manifest.formatVersion === LETTER_SHARE_FORMAT_VERSION).assertTrue();
      expect(rejected(() => createLetterShareManifest('2.1.1', 2001001, 1798300000000, 0, []))).assertTrue();
      expect(rejected(() => parseLetterSharePackage(JSON.stringify(sampleManifest()), '[]'))).assertTrue();
    })
  })
}
