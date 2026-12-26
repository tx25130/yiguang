import { describe, it, expect } from '@ohos/hypium';
import {
  BackupManifest, BackupPreferences, BackupScope, BACKUP_FORMAT_VERSION, buildBackupFileName,
  isSafeBackupRelativePath, normalizeBackupScope, parseBackupManifest, parseBackupPreferences,
  remapBackupPreferencesForRestore, validateBackupConsistency
} from '../../../main/ets/common/LocalBackup';
import { getLetterPhotoPaths, TimeLetter } from '../../../main/ets/common/TimeLetter';
import { TravelPhoto } from '../../../main/ets/common/TravelLibrary';

function rejected(action: () => void): boolean {
  try {
    action();
    return false;
  } catch (err) {
    return true;
  }
}

function sampleManifest(): BackupManifest {
  return {
    formatVersion: BACKUP_FORMAT_VERSION,
    appVersion: '1.3.0',
    versionCode: 1003000,
    exportedAt: 1798300000000,
    letterCount: 1,
    travelPhotoCount: 1,
    letterPhotoCount: 1,
    included: { settings: true, letters: true, letterPhotos: true, travelLibrary: true },
    files: [
      { path: 'travel_photos/a.jpg', size: 128 },
      { path: 'letter_photos/letter1/b.jpg', size: 256 }
    ]
  };
}

function plainLetter(): TimeLetter {
  return {
    id: 'letter1',
    title: '无附图信件',
    content: '正文',
    status: 'draft',
    createdAt: 1,
    arriveAt: 2,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
}

function sampleLetter(): TimeLetter {
  return {
    id: 'letter1',
    title: '测试信',
    content: '正文',
    status: 'arrived',
    createdAt: 1,
    arriveAt: 2,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm',
    photoPath: 'letter_photos/letter1/b.jpg',
    photoPaths: ['letter_photos/letter1/b.jpg'],
    photoSourceIds: ['p1']
  };
}

function samplePhoto(): TravelPhoto {
  return {
    id: 'p1',
    path: 'travel_photos/a.jpg',
    takenDate: '2026-12-26',
    place: '测试地点',
    theme: '冬',
    hash: 'abc'
  };
}

function samplePreferences(): BackupPreferences {
  return {
    settings: { themeMode: 'light', showDiscoverTab: false, mailboxWriteFabLeft: 12, mailboxName: '我de时光邮箱' },
    letters: [sampleLetter()],
    travelPhotos: [samplePhoto()]
  };
}

export default function localBackupTest() {
  describe('LocalBackupTest', () => {
    it('parsesAndValidatesBackupPackage', 0, () => {
      const manifest: BackupManifest = parseBackupManifest(JSON.stringify(sampleManifest()));
      const prefs: BackupPreferences = parseBackupPreferences(JSON.stringify(samplePreferences()));
      validateBackupConsistency(manifest, prefs);
      expect(manifest.files.length === 2).assertTrue();
      expect(manifest.travelPhotoCount === 1).assertTrue();
      expect(prefs.letters.length === 1).assertTrue();
      expect(prefs.travelPhotos.length === 1).assertTrue();
      expect(prefs.settings.themeMode === 'light').assertTrue();
      expect(prefs.settings.mailboxName === '我de时光邮箱').assertTrue();
    })

    it('rejectsInvalidManifestPreferencesAndReferences', 0, () => {
      const badVersion: BackupManifest = sampleManifest();
      badVersion.formatVersion = 2;
      expect(rejected(() => parseBackupManifest(JSON.stringify(badVersion)))).assertTrue();

      const badPath: BackupManifest = sampleManifest();
      badPath.files[0].path = '../evil.jpg';
      expect(rejected(() => parseBackupManifest(JSON.stringify(badPath)))).assertTrue();

      const duplicateFile: BackupManifest = sampleManifest();
      duplicateFile.files.push({ path: 'travel_photos/a.jpg', size: 128 });
      expect(rejected(() => parseBackupManifest(JSON.stringify(duplicateFile)))).assertTrue();

      const badPrefsRaw: string =
        '{"settings":{"showDiscoverTab":"yes"},"letters":[],"travelPhotos":[]}';
      expect(rejected(() => parseBackupPreferences(badPrefsRaw))).assertTrue();

      const badMailboxNameRaw: string =
        '{"settings":{"mailboxName":123},"letters":[],"travelPhotos":[]}';
      expect(rejected(() => parseBackupPreferences(badMailboxNameRaw))).assertTrue();

      const escapeLetterPrefs: BackupPreferences = samplePreferences();
      escapeLetterPrefs.letters[0].photoPaths = ['letter_photos/../x.jpg'];
      expect(rejected(() => parseBackupPreferences(JSON.stringify(escapeLetterPrefs)))).assertTrue();

      const wrongDirPrefs: BackupPreferences = samplePreferences();
      wrongDirPrefs.letters[0].photoPaths = ['letter_photos/other/b.jpg'];
      expect(rejected(() => parseBackupPreferences(JSON.stringify(wrongDirPrefs)))).assertTrue();

      const missingFilePrefs: BackupPreferences = samplePreferences();
      missingFilePrefs.travelPhotos[0].path = 'travel_photos/missing.jpg';
      expect(rejected(() => validateBackupConsistency(sampleManifest(), missingFilePrefs))).assertTrue();

      const countMismatch: BackupPreferences = samplePreferences();
      countMismatch.letters = [];
      expect(rejected(() => validateBackupConsistency(sampleManifest(), countMismatch))).assertTrue();
    })

    it('remapsRelativePathsForRestore', 0, () => {
      const filesDir: string = '/data/storage/el2/base/haps/entry/files';
      const remapped: BackupPreferences =
        remapBackupPreferencesForRestore(samplePreferences(), filesDir);
      expect(remapped.travelPhotos[0].path === filesDir + '/travel_photos/a.jpg').assertTrue();
      const letterPaths: string[] = getLetterPhotoPaths(remapped.letters[0]);
      expect(letterPaths.length === 1).assertTrue();
      expect(letterPaths[0] === filesDir + '/letter_photos/letter1/b.jpg').assertTrue();
      expect(remapped.letters[0].photoPath === filesDir + '/letter_photos/letter1/b.jpg').assertTrue();
      expect(remapped.letters[0].photoSourceIds?.[0] === 'p1').assertTrue();
      expect(remapped.travelPhotos[0].hash === 'abc').assertTrue();
    })

    it('defaultsLegacyManifestScopeToFullBackup', 0, () => {
      const legacyRaw: string = '{"formatVersion":1,"appVersion":"1.3.0","versionCode":1003000,' +
        '"exportedAt":1798300000000,"letterCount":1,"travelPhotoCount":1,"letterPhotoCount":1,' +
        '"files":[{"path":"travel_photos/a.jpg","size":128},' +
        '{"path":"letter_photos/letter1/b.jpg","size":256}]}';
      const manifest: BackupManifest = parseBackupManifest(legacyRaw);
      expect(manifest.included.settings).assertTrue();
      expect(manifest.included.letters).assertTrue();
      expect(manifest.included.letterPhotos).assertTrue();
      expect(manifest.included.travelLibrary).assertTrue();
      validateBackupConsistency(manifest, samplePreferences());
    })

    it('supportsPartialBackupScopes', 0, () => {
      const settingsManifest: BackupManifest = {
        formatVersion: BACKUP_FORMAT_VERSION,
        appVersion: '1.3.0',
        versionCode: 1003000,
        exportedAt: 1798300000000,
        letterCount: 0,
        travelPhotoCount: 0,
        letterPhotoCount: 0,
        included: { settings: true, letters: false, letterPhotos: false, travelLibrary: false },
        files: []
      };
      const settingsPrefs: BackupPreferences = {
        settings: { themeMode: 'dark' },
        letters: [],
        travelPhotos: []
      };
      validateBackupConsistency(settingsManifest, settingsPrefs);

      const lettersManifest: BackupManifest = {
        formatVersion: BACKUP_FORMAT_VERSION,
        appVersion: '1.3.0',
        versionCode: 1003000,
        exportedAt: 1798300000000,
        letterCount: 1,
        travelPhotoCount: 0,
        letterPhotoCount: 0,
        included: { settings: false, letters: true, letterPhotos: false, travelLibrary: false },
        files: []
      };
      const lettersPrefs: BackupPreferences = {
        settings: {},
        letters: [plainLetter()],
        travelPhotos: []
      };
      validateBackupConsistency(lettersManifest, lettersPrefs);

      const rawScope: BackupScope = {
        settings: true, letters: false, letterPhotos: true, travelLibrary: false
      };
      const normalized: BackupScope = normalizeBackupScope(rawScope);
      expect(normalized.letterPhotos).assertFalse();

      const badScopeManifest: BackupManifest = {
        formatVersion: BACKUP_FORMAT_VERSION,
        appVersion: '1.3.0',
        versionCode: 1003000,
        exportedAt: 1798300000000,
        letterCount: 0,
        travelPhotoCount: 0,
        letterPhotoCount: 0,
        included: { settings: false, letters: false, letterPhotos: true, travelLibrary: false },
        files: []
      };
      expect(rejected(() => parseBackupManifest(JSON.stringify(badScopeManifest)))).assertTrue();

      const danglingPhotoPrefs: BackupPreferences = {
        settings: {},
        letters: [sampleLetter()],
        travelPhotos: []
      };
      expect(rejected(() => validateBackupConsistency(lettersManifest, danglingPhotoPrefs))).assertTrue();

      const letterOutOfScopePrefs: BackupPreferences = {
        settings: {},
        letters: [plainLetter()],
        travelPhotos: []
      };
      expect(rejected(() => validateBackupConsistency(settingsManifest, letterOutOfScopePrefs))).assertTrue();

      const outOfScopePhoto: TravelPhoto = {
        id: 'p1',
        path: 'travel_photos/a.jpg',
        takenDate: '2026-12-26',
        place: '测试地点',
        theme: '冬'
      };
      const travelOutOfScopePrefs: BackupPreferences = {
        settings: { themeMode: 'dark' },
        letters: [],
        travelPhotos: [outOfScopePhoto]
      };
      expect(rejected(() => validateBackupConsistency(settingsManifest, travelOutOfScopePrefs))).assertTrue();
    })

    it('validatesSafeRelativePathsAndBackupFileName', 0, () => {
      expect(isSafeBackupRelativePath('travel_photos/a.jpg')).assertTrue();
      expect(isSafeBackupRelativePath('letter_photos/letter1/b.jpg')).assertTrue();
      expect(isSafeBackupRelativePath('/travel_photos/a.jpg')).assertFalse();
      expect(isSafeBackupRelativePath('travel_photos/../a.jpg')).assertFalse();
      expect(isSafeBackupRelativePath('travel_photos//a.jpg')).assertFalse();
      expect(isSafeBackupRelativePath('travel_photos/a\\b.jpg')).assertFalse();
      const name: string = buildBackupFileName(new Date(2026, 11, 26, 9, 5, 7));
      expect(name === 'yiguang_backup_20261226_090507.yiguang').assertTrue();
    })
  })
}
