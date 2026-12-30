import { describe, it, expect } from '@ohos/hypium';
import { arrivedImportedLetterIds, withoutLetterIds } from '../../../main/ets/common/MailboxReveal';
import { TimeLetter } from '../../../main/ets/common/TimeLetter';

function letter(id: string, status: 'waiting' | 'arrived' | 'draft'): TimeLetter {
  return {
    id: id,
    title: '测试信-' + id,
    content: '正文-' + id,
    status: status,
    createdAt: 100,
    arriveAt: 200,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
}

export default function mailboxRevealTest() {
  describe('MailboxRevealTest', () => {
    it('collectsOnlyArrivedImportedLetterIds', 0, () => {
      const ids: string[] = arrivedImportedLetterIds([
        letter('a1', 'arrived'),
        letter('w1', 'waiting'),
        letter('d1', 'draft'),
        letter('a2', 'arrived'),
        letter('a1', 'arrived'),
        letter('', 'arrived')
      ]);
      expect(ids.length === 2).assertTrue();
      expect(ids[0] === 'a1' && ids[1] === 'a2').assertTrue();
    })

    it('removesRevealHistoryIdsKeepingOrder', 0, () => {
      const source: string[] = ['old1', 'a1', 'old2', 'a2'];
      const next: string[] = withoutLetterIds(source, ['a1', 'a2']);
      expect(next.length === 2).assertTrue();
      expect(next[0] === 'old1' && next[1] === 'old2').assertTrue();
      expect(withoutLetterIds(source, []).length === 4).assertTrue();
    })
  })
}
