import { describe, it, expect } from '@ohos/hypium';
import { getFootprintLetters, LetterStatus, TimeLetter } from '../../../main/ets/common/TimeLetter';

function makeLetter(id: string, status: LetterStatus, arriveAt: number, createdAt: number,
  isRead?: boolean): TimeLetter {
  const letter: TimeLetter = {
    id: id,
    title: id,
    content: '',
    status: status,
    createdAt: createdAt,
    arriveAt: arriveAt,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
  if (isRead !== undefined) {
    letter.isRead = isRead;
  }
  return letter;
}

export default function timeLetterTest() {
  describe('TimeLetterTest', () => {
    it('keepsOnlyReadArrivedLetters', 0, () => {
      const letters: TimeLetter[] = [
        makeLetter('read', 'arrived', 100, 1, true),
        makeLetter('unread', 'arrived', 200, 2, false),
        makeLetter('legacyUnread', 'arrived', 300, 3),
        makeLetter('waitingRead', 'waiting', 400, 4, true),
        makeLetter('draft', 'draft', 500, 5, true)
      ];
      const footprints: TimeLetter[] = getFootprintLetters(letters);
      expect(footprints.length === 1).assertTrue();
      expect(footprints[0].id === 'read').assertTrue();
    })

    it('sortsByArriveAtThenCreatedAtDescending', 0, () => {
      const letters: TimeLetter[] = [
        makeLetter('older', 'arrived', 100, 10, true),
        makeLetter('tieOlder', 'arrived', 300, 20, true),
        makeLetter('tieNewer', 'arrived', 300, 30, true),
        makeLetter('newest', 'arrived', 500, 1, true)
      ];
      const ids: string = getFootprintLetters(letters)
        .map((letter: TimeLetter): string => letter.id).join(',');
      expect(ids === 'newest,tieNewer,tieOlder,older').assertTrue();
    })

    it('doesNotMutateInputOrder', 0, () => {
      const letters: TimeLetter[] = [
        makeLetter('a', 'arrived', 100, 1, true),
        makeLetter('b', 'arrived', 200, 2, true)
      ];
      const footprints: TimeLetter[] = getFootprintLetters(letters);
      expect(footprints.map((letter: TimeLetter): string => letter.id).join(',') === 'b,a').assertTrue();
      expect(letters.map((letter: TimeLetter): string => letter.id).join(',') === 'a,b').assertTrue();
      expect(getFootprintLetters([]).length === 0).assertTrue();
    })
  })
}
