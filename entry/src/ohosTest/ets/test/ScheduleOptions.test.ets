import { describe, it, expect } from '@ohos/hypium';
import { calendarManager } from '@kit.CalendarKit';
import {
  DEFAULT_SCHEDULE_REMINDER_KEY,
  DEFAULT_SCHEDULE_REPEAT_KEY,
  recurrenceRuleFor,
  reminderMinutesBefore,
  ScheduleReminderKey,
  ScheduleRepeatKey
} from '../../../main/ets/common/ScheduleStore';
import {
  normalizeAllDayEventRange,
  SystemCalendarEvent,
  systemEventsOnDay
} from '../../../main/ets/common/SystemCalendar';

export default function scheduleOptionsTest() {
  describe('ScheduleOptionsTest', () => {
    it('defaultsMatchCalendarApp', 0, () => {
      expect(DEFAULT_SCHEDULE_REMINDER_KEY).assertEqual('10m');
      expect(DEFAULT_SCHEDULE_REPEAT_KEY).assertEqual('none');
      expect(reminderMinutesBefore(DEFAULT_SCHEDULE_REMINDER_KEY)).assertEqual(10);
      expect(recurrenceRuleFor(DEFAULT_SCHEDULE_REPEAT_KEY) === undefined).assertTrue();
    })

    it('mapsReminderPresetsToMinutes', 0, () => {
      const cases: ScheduleReminderKey[] = ['none', 'at_start', '5m', '10m', '15m', '30m', '1h', '2h', '1d', '2d', '1w'];
      const expected: number[] = [-1, 0, 5, 10, 15, 30, 60, 120, 1440, 2880, 10080];
      for (let i = 0; i < cases.length; i++) {
        const minutes: number | undefined = reminderMinutesBefore(cases[i]);
        if (expected[i] < 0) {
          expect(minutes === undefined).assertTrue();
        } else {
          expect(minutes).assertEqual(expected[i]);
        }
      }
    })

    it('mapsRepeatPresetsToRecurrenceRules', 0, () => {
      expect(recurrenceRuleFor('none') === undefined).assertTrue();
      expect(recurrenceRuleFor('daily')?.recurrenceFrequency)
        .assertEqual(calendarManager.RecurrenceFrequency.DAILY);
      expect(recurrenceRuleFor('weekly')?.recurrenceFrequency)
        .assertEqual(calendarManager.RecurrenceFrequency.WEEKLY);
      expect(recurrenceRuleFor('monthly')?.recurrenceFrequency)
        .assertEqual(calendarManager.RecurrenceFrequency.MONTHLY);
      expect(recurrenceRuleFor('yearly')?.recurrenceFrequency)
        .assertEqual(calendarManager.RecurrenceFrequency.YEARLY);
      const weekly: calendarManager.RecurrenceRule | undefined = recurrenceRuleFor('weekly');
      expect(weekly?.interval === undefined).assertTrue();
      const keys: ScheduleRepeatKey[] = ['none', 'daily', 'weekly', 'monthly', 'yearly'];
      expect(keys.length).assertEqual(5);
    })

    it('normalizesAllDayEventRangesToLocalDates', 0, () => {
      const expectedStart: number = new Date(2026, 11, 27).getTime();
      const expectedEnd: number = new Date(2026, 11, 28).getTime();
      const utcRange: number[] = normalizeAllDayEventRange(Date.UTC(2026, 11, 27), Date.UTC(2026, 11, 28));
      expect(utcRange[0]).assertEqual(expectedStart);
      expect(utcRange[1]).assertEqual(expectedEnd);
      const localRange: number[] = normalizeAllDayEventRange(expectedStart, expectedEnd);
      expect(localRange[0]).assertEqual(expectedStart);
      expect(localRange[1]).assertEqual(expectedEnd);
      const event: SystemCalendarEvent = {
        key: 'cal:1:all-day',
        calendarId: 1,
        eventId: 1,
        calendarName: '驿光',
        accountName: 'com.tx.yiguang.schedule',
        title: '全天测试',
        startTime: localRange[0],
        endTime: localRange[1],
        isAllDay: true,
        location: ''
      };
      expect(systemEventsOnDay([event], new Date(2026, 11, 27, 9).getTime()).length).assertEqual(1);
      expect(systemEventsOnDay([event], new Date(2026, 11, 28, 9).getTime()).length).assertEqual(0);
    })
  })
}
