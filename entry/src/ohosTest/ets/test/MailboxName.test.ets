import { describe, it, expect } from '@ohos/hypium';
import {
  MAILBOX_NAME_MAX_LENGTH, normalizeMailboxName
} from '../../../main/ets/common/MailboxName';

export default function mailboxNameTest() {
  describe('MailboxNameTest', () => {
    it('trimsNameAndBlankMeansDefault', 0, () => {
      expect(normalizeMailboxName('  我de时光邮箱  ') === '我de时光邮箱').assertTrue();
      expect(normalizeMailboxName('   ') === '').assertTrue();
      expect(normalizeMailboxName('') === '').assertTrue();
      expect(normalizeMailboxName('\n\t') === '').assertTrue();
    })

    it('clampsNameToMaxLength', 0, () => {
      const longName: string = '一二三四五六七八九十'.repeat(3);
      const normalized: string = normalizeMailboxName(longName);
      expect(normalized.length === MAILBOX_NAME_MAX_LENGTH).assertTrue();
      expect(normalized === longName.slice(0, MAILBOX_NAME_MAX_LENGTH)).assertTrue();
    })
  })
}
