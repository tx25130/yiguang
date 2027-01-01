import { describe, it, expect } from '@ohos/hypium';
import {
  BackupManifest, BackupPreferences, BackupScope, BACKUP_FORMAT_VERSION, buildBackupFileName,
  buildRestoreScope, isSafeBackupRelativePath, mergeLettersIncremental, mergeTravelPhotosIncremental,
  normalizeBackupScope, parseBackupManifest, parseBackupPreferences,
  remapBackupPreferencesForRestore, validateBackupConsistency
} from '../../../main/ets/common/LocalBackup';
import { getLetterPhotoPaths, TimeLetter } from '../../../main/ets/common/TimeLetter';
import { PHOTO_DIM_THEME, PHOTO_DIM_TIME, TravelPhoto } from '../../../main/ets/common/TravelLibrary';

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
    settings: {
      themeMode: 'light', showDiscoverTab: false, mailboxWriteFabLeft: 12, mailboxName: '我de时光邮箱',
      confirmDialogMaterialStyle: 'thick'
    },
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
      expect(prefs.settings.confirmDialogMaterialStyle === 'thick').assertTrue();
    })

    it('acceptsOptionalBooleanPreviewLongTake', 0, () => {
      const prefs: BackupPreferences = samplePreferences();
      expect(parseBackupPreferences(JSON.stringify(prefs)).settings.previewLongTake === undefined).assertTrue();
      prefs.settings.previewLongTake = true;
      expect(parseBackupPreferences(JSON.stringify(prefs)).settings.previewLongTake === true).assertTrue();
      prefs.settings.previewLongTake = false;
      expect(parseBackupPreferences(JSON.stringify(prefs)).settings.previewLongTake === false).assertTrue();
      const invalid: string = '{"settings":{"previewLongTake":"false"},"letters":[],"travelPhotos":[]}';
      expect(rejected(() => parseBackupPreferences(invalid))).assertTrue();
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

      const badConfirmDialogRaw: string =
        '{"settings":{"confirmDialogMaterialStyle":123},"letters":[],"travelPhotos":[]}';
      expect(rejected(() => parseBackupPreferences(badConfirmDialogRaw))).assertTrue();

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

    it('keepsTripAnchorDuringRestore', 0, () => {
      const prefs = samplePreferences();
      prefs.travelPhotos[0].importTarget = {
        dimension: PHOTO_DIM_THEME, name: '2026-03-11 ~ 2026-03-12', basisId: 'trip', tripAnchorId: 'a'
      };
      const parsed = parseBackupPreferences(JSON.stringify(prefs));
      const restored = remapBackupPreferencesForRestore(parsed, '/data/restore');
      expect(mergeTravelPhotosIncremental([], restored.travelPhotos)[0].importTarget?.tripAnchorId === 'a').assertTrue();
    })

    it('keepsCustomImportGroupDuringRestore', 0, () => {
      const prefs: BackupPreferences = samplePreferences();
      prefs.travelPhotos[0].importTarget = { dimension: PHOTO_DIM_TIME, name: '2025-05-04', basisId: '' };
      const parsed: BackupPreferences = parseBackupPreferences(JSON.stringify(prefs));
      const restored: BackupPreferences = remapBackupPreferencesForRestore(parsed, '/data/restore');
      const merged: TravelPhoto[] = mergeTravelPhotosIncremental([], restored.travelPhotos);
      expect(merged[0].importTarget?.dimension === PHOTO_DIM_TIME &&
        merged[0].importTarget?.name === '2025-05-04').assertTrue();
      expect(merged[0].takenDate === prefs.travelPhotos[0].takenDate).assertTrue();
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

    it('buildsRestoreScopeOnlyFromAvailableCategories', 0, () => {
      const all: BackupScope = { settings: true, letters: true, letterPhotos: true, travelLibrary: true };
      const subset: BackupScope = buildRestoreScope(all, false, true, false);
      expect(subset.settings).assertFalse();
      expect(subset.letters).assertTrue();
      expect(subset.letterPhotos).assertTrue();
      expect(subset.travelLibrary).assertFalse();
      const noPhotos: BackupScope = buildRestoreScope(
        { settings: true, letters: true, letterPhotos: false, travelLibrary: true }, true, true, true);
      expect(noPhotos.letterPhotos).assertFalse();
      expect(noPhotos.settings).assertTrue();
      expect(noPhotos.travelLibrary).assertTrue();
      const unavailable: BackupScope = buildRestoreScope(
        { settings: false, letters: false, letterPhotos: false, travelLibrary: false }, true, true, true);
      expect(unavailable.settings).assertFalse();
      expect(unavailable.letters).assertFalse();
      expect(unavailable.letterPhotos).assertFalse();
      expect(unavailable.travelLibrary).assertFalse();
    })

    it('mergesIncrementalLettersWithoutDeletingCurrent', 0, () => {
      const current: TimeLetter = plainLetter();
      current.id = 'current';
      current.title = '当前信件';
      const sameIdBackup: TimeLetter = plainLetter();
      sameIdBackup.id = 'current';
      sameIdBackup.title = '备份旧标题';
      const newBackup: TimeLetter = sampleLetter();
      newBackup.id = 'backupOnly';
      const currentList: TimeLetter[] = [current];
      const incomingList: TimeLetter[] = [sameIdBackup, newBackup];
      const merged: TimeLetter[] = mergeLettersIncremental(currentList, incomingList);
      expect(merged.length === 2).assertTrue();
      expect(merged[0].id === 'current').assertTrue();
      expect(merged[0].title === '当前信件').assertTrue();
      expect(merged[1].id === 'backupOnly').assertTrue();
      expect(currentList.length === 1).assertTrue();
      expect(incomingList.length === 2).assertTrue();
    })

    it('mergesIncrementalTravelPhotosWithoutDeletingCurrent', 0, () => {
      const current: TravelPhoto = samplePhoto();
      current.id = 'p1';
      current.place = '当前地点';
      const duplicateBackup: TravelPhoto = samplePhoto();
      duplicateBackup.id = 'p1';
      duplicateBackup.place = '备份旧地点';
      const newBackup: TravelPhoto = samplePhoto();
      newBackup.id = 'p2';
      newBackup.path = 'travel_photos/b.jpg';
      newBackup.place = '备份新地点';
      const currentList: TravelPhoto[] = [current];
      const incomingList: TravelPhoto[] = [duplicateBackup, newBackup];
      const merged: TravelPhoto[] = mergeTravelPhotosIncremental(currentList, incomingList);
      expect(merged.length === 2).assertTrue();
      expect(merged[0].id === 'p1').assertTrue();
      expect(merged[0].place === '当前地点').assertTrue();
      expect(merged[1].id === 'p2').assertTrue();
      expect(merged[1].place === '备份新地点').assertTrue();
      expect(currentList.length === 1).assertTrue();
      expect(incomingList.length === 2).assertTrue();
    })

    it('validatesSafeRelativePathsAndBackupFileName', 0, () => {
      expect(isSafeBackupRelativePath('travel_photos/a.jpg')).assertTrue();
      expect(isSafeBackupRelativePath('letter_photos/letter1/b.jpg')).assertTrue();
      expect(isSafeBackupRelativePath('/travel_photos/a.jpg')).assertFalse();
      expect(isSafeBackupRelativePath('travel_photos/../a.jpg')).assertFalse();
      expect(isSafeBackupRelativePath('travel_photos//a.jpg')).assertFalse();
      expect(isSafeBackupRelativePath('travel_photos/a\\b.jpg')).assertFalse();
      const name: string = buildBackupFileName(new Date(2026, 11, 26, 9, 5, 7));
      expect(name === 'yiguang_backup_20261226_090507.yiguangbackup').assertTrue();
    })
  })
}
