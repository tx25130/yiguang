import { describe, it, expect } from '@ohos/hypium';
import {
  SystemCalendarEvent,
  YIGUANG_CALENDAR_ACCOUNT_NAME,
  formatSystemEventTimeRange,
  isYiguangCalendarEvent,
  systemEventOverlapsDay,
  systemEventsOnDay
} from '../../../main/ets/common/SystemCalendar';

function makeEvent(key: string, startTime: number, endTime: number, isAllDay: boolean = false,
  title: string = '', accountName: string = YIGUANG_CALENDAR_ACCOUNT_NAME): SystemCalendarEvent {
  return {
    key: key,
    calendarId: 1,
    eventId: 1,
    calendarName: '本地日历',
    accountName: accountName,
    title: title,
    startTime: startTime,
    endTime: endTime,
    isAllDay: isAllDay,
    location: ''
  };
}

export default function systemCalendarTest() {
  describe('SystemCalendarTest', () => {
    it('matchesEventsToLocalDays', 0, () => {
      const day: number = new Date(2026, 11, 25, 9).getTime();
      const nextDay: number = new Date(2026, 11, 26, 9).getTime();
      const sameDay: SystemCalendarEvent = makeEvent('same',
        new Date(2026, 11, 25, 8).getTime(), new Date(2026, 11, 25, 9, 30).getTime());
      const multiDay: SystemCalendarEvent = makeEvent('multi',
        new Date(2026, 11, 25, 23).getTime(), new Date(2026, 11, 26, 1).getTime());
      const allDay: SystemCalendarEvent = makeEvent('allDay',
        new Date(2026, 11, 25, 0).getTime(), new Date(2026, 11, 26, 0).getTime(), true);
      expect(systemEventOverlapsDay(sameDay, day)).assertTrue();
      expect(systemEventOverlapsDay(sameDay, nextDay)).assertFalse();
      expect(systemEventOverlapsDay(multiDay, day)).assertTrue();
      expect(systemEventOverlapsDay(multiDay, nextDay)).assertTrue();
      expect(systemEventOverlapsDay(allDay, day)).assertTrue();
      const dayEvents: SystemCalendarEvent[] = systemEventsOnDay([sameDay, multiDay, allDay], day);
      expect(dayEvents.length === 3).assertTrue();
      expect(dayEvents[0].key === 'allDay').assertTrue();
      expect(dayEvents[1].key === 'same').assertTrue();
    })

    it('sortsAllDayThenTimeAndTitle', 0, () => {
      const day: number = new Date(2026, 11, 25, 9).getTime();
      const later: SystemCalendarEvent = makeEvent('later',
        new Date(2026, 11, 25, 14).getTime(), new Date(2026, 11, 25, 15).getTime(), false, 'B');
      const earlierB: SystemCalendarEvent = makeEvent('earlierB',
        new Date(2026, 11, 25, 10).getTime(), new Date(2026, 11, 25, 11).getTime(), false, 'B');
      const earlierA: SystemCalendarEvent = makeEvent('earlierA',
        new Date(2026, 11, 25, 10).getTime(), new Date(2026, 11, 25, 11).getTime(), false, 'A');
      const allDay: SystemCalendarEvent = makeEvent('allDay',
        new Date(2026, 11, 25, 0).getTime(), new Date(2026, 11, 26, 0).getTime(), true);
      const sorted: SystemCalendarEvent[] = systemEventsOnDay([later, earlierB, allDay, earlierA], day);
      expect(sorted.map((event: SystemCalendarEvent): string => event.key).join(',') ===
        'allDay,earlierA,earlierB,later').assertTrue();
    })

    it('formatsSameDayAndCrossDayRanges', 0, () => {
      const sameDay: SystemCalendarEvent = makeEvent('same',
        new Date(2026, 11, 25, 9, 5).getTime(), new Date(2026, 11, 25, 10, 30).getTime());
      const crossDay: SystemCalendarEvent = makeEvent('cross',
        new Date(2026, 11, 25, 23, 0).getTime(), new Date(2026, 11, 26, 1, 30).getTime());
      const allDay: SystemCalendarEvent = makeEvent('all',
        new Date(2026, 11, 25, 0).getTime(), new Date(2026, 11, 26, 0).getTime(), true);
      expect(formatSystemEventTimeRange(sameDay) === '09:05 - 10:30').assertTrue();
      expect(formatSystemEventTimeRange(crossDay) === '12-25 23:00 - 12-26 01:30').assertTrue();
      expect(formatSystemEventTimeRange(allDay) === '').assertTrue();
    })

    it('recognizesYiguangCalendarEvents', 0, () => {
      const own: SystemCalendarEvent = makeEvent('own',
        new Date(2026, 11, 25, 9).getTime(), new Date(2026, 11, 25, 10).getTime());
      const other: SystemCalendarEvent = makeEvent('other',
        new Date(2026, 11, 25, 9).getTime(), new Date(2026, 11, 25, 10).getTime(), false, '', 'system.default');
      const unnamed: SystemCalendarEvent = makeEvent('unnamed',
        new Date(2026, 11, 25, 9).getTime(), new Date(2026, 11, 25, 10).getTime(), false, '', '');
      expect(isYiguangCalendarEvent(own)).assertTrue();
      expect(isYiguangCalendarEvent(other)).assertFalse();
      expect(isYiguangCalendarEvent(unnamed)).assertFalse();
      expect(YIGUANG_CALENDAR_ACCOUNT_NAME === 'com.tx.yiguang.schedule').assertTrue();
    })
  })
}
