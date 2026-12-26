import { describe, it, expect } from '@ohos/hypium';
import { defaultEndClock, ScheduleClockTime } from '../../../main/ets/common/ScheduleStore';

export default function scheduleTimeTest() {
  describe('ScheduleTimeTest', () => {
    it('defaultEndClockAddsOneHour', 0, () => {
      const morning: ScheduleClockTime = defaultEndClock(9, 0);
      expect(morning.hour === 10 && morning.minute === 0).assertTrue();
      const halfHour: ScheduleClockTime = defaultEndClock(14, 30);
      expect(halfHour.hour === 15 && halfHour.minute === 30).assertTrue();
      const noon: ScheduleClockTime = defaultEndClock(12, 45);
      expect(noon.hour === 13 && noon.minute === 45).assertTrue();
    })

    it('defaultEndClockClampsAtEndOfDay', 0, () => {
      const late: ScheduleClockTime = defaultEndClock(23, 15);
      expect(late.hour === 23 && late.minute === 59).assertTrue();
      const last: ScheduleClockTime = defaultEndClock(23, 59);
      expect(last.hour === 23 && last.minute === 59).assertTrue();
    })
  })
}
