import { describe, it, expect } from '@ohos/hypium';
import {
  FIRST_LAUNCH_LETTER_ID,
  mergeFirstLaunchLetter
} from '../../../main/ets/common/FirstLaunchLetter';
import { LetterStatus, TimeLetter } from '../../../main/ets/common/TimeLetter';

function makeLetter(id: string, status: LetterStatus): TimeLetter {
  return {
    id: id,
    title: id,
    content: '',
    status: status,
    createdAt: 1,
    arriveAt: 2,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
}

export default function firstLaunchLetterTest() {
  describe('FirstLaunchLetterTest', () => {
    it('mergesFirstLaunchLetterOnceAtTop', 0, () => {
      const other: TimeLetter = makeLetter('other', 'arrived');
      const welcome: TimeLetter = makeLetter(FIRST_LAUNCH_LETTER_ID, 'arrived');
      const merged: TimeLetter[] = mergeFirstLaunchLetter([other], welcome);
      expect(merged.length === 2).assertTrue();
      expect(merged[0].id === FIRST_LAUNCH_LETTER_ID).assertTrue();
      expect(merged[1].id === 'other').assertTrue();
      const again: TimeLetter[] = mergeFirstLaunchLetter(merged, welcome);
      expect(again.length === 2).assertTrue();
      expect(again[0].id === FIRST_LAUNCH_LETTER_ID).assertTrue();
      expect(again[1].id === 'other').assertTrue();
    })
  })
}
