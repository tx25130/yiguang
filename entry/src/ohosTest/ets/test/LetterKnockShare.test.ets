import { describe, it, expect } from '@ohos/hypium';
import { knockShareTargetKey, LETTER_SHARE_CUSTOM_UTD } from '../../../main/ets/common/LetterKnockShare';
import { TimeLetter } from '../../../main/ets/common/TimeLetter';

function letter(id: string): TimeLetter {
  return {
    id: id,
    title: '测试信-' + id,
    content: '正文-' + id,
    status: 'arrived',
    createdAt: 100,
    arriveAt: 200,
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
}

export default function letterKnockShareTest() {
  describe('LetterKnockShareTest', () => {
    it('buildsStableKnockShareTargetKey', 0, () => {
      expect(knockShareTargetKey([letter('a'), letter('b')]) === 'a\u001fb').assertTrue();
      expect(knockShareTargetKey([letter('b'), letter('a')]) === 'b\u001fa').assertTrue();
      expect(knockShareTargetKey([]) === '').assertTrue();
      expect(LETTER_SHARE_CUSTOM_UTD === 'com.tx.yiguang.archive').assertTrue();
    })
  })
}
