import { describe, it, expect } from '@ohos/hypium';
import {
  HomeCardSchedulePick,
  compactTitleOnSecondLine,
  computeCompactLeftWidth,
  computeCompactMaxChars,
  selectHomeCardSchedules,
  todayArrivedLetters
} from '../../../main/ets/common/HomeCard';
import { isHolidayCalendar } from '../../../main/ets/common/HolidayCalendar';
import { parseScheduleList, scheduleCacheKey, YiguangSchedule } from '../../../main/ets/common/ScheduleStore';
import { TimeLetter } from '../../../main/ets/common/TimeLetter';
import { isTimeMailboxReminderTarget } from '../../../main/ets/common/ReminderRoute';
import { isTimeCalendarWidgetTarget } from '../../../main/ets/common/WidgetRoute';

function schedule(id: number, title: string, start: Date, end: Date, allDay: boolean = false): YiguangSchedule {
  return {
    id: id,
    title: title,
    startTime: start.getTime(),
    endTime: end.getTime(),
    isAllDay: allDay
  };
}

function letter(id: string, status: 'waiting' | 'arrived' | 'draft', arriveAt: Date, createdAt: number = 1): TimeLetter {
  return {
    id: id,
    title: id,
    content: '',
    status: status,
    createdAt: createdAt,
    arriveAt: arriveAt.getTime(),
    isFavorited: false,
    isReplied: false,
    paperId: 'default',
    moodId: 'calm'
  };
}

export default function homeCardTest() {
  describe('HomeCardTest', () => {
    it('selectsTodaySchedulesExcludingEnded', 0, () => {
      const now: number = new Date(2026, 11, 26, 12, 0).getTime();
      const schedules: YiguangSchedule[] = [
        schedule(2, '下午会', new Date(2026, 11, 26, 14, 0), new Date(2026, 11, 26, 15, 0)),
        schedule(1, '早会', new Date(2026, 11, 26, 9, 0), new Date(2026, 11, 26, 10, 0)),
        schedule(4, '刚结束', new Date(2026, 11, 26, 11, 0), new Date(2026, 11, 26, 12, 0)),
        schedule(3, '明天', new Date(2026, 11, 27, 9, 0), new Date(2026, 11, 27, 10, 0))
      ];
      const pick: HomeCardSchedulePick = selectHomeCardSchedules(schedules, now);
      expect(pick.today.length === 1).assertTrue();
      expect(pick.today[0].title === '下午会').assertTrue();
      expect(pick.next === undefined).assertTrue();
    })

    it('keepsOngoingAndAllDaySchedulesAsToday', 0, () => {
      const now: number = new Date(2026, 11, 26, 12, 0).getTime();
      const schedules: YiguangSchedule[] = [
        schedule(1, '进行中', new Date(2026, 11, 26, 11, 0), new Date(2026, 11, 26, 13, 0)),
        schedule(2, '全天', new Date(2026, 11, 26, 0, 0), new Date(2026, 11, 27, 0, 0), true),
        schedule(3, '已结束', new Date(2026, 11, 26, 9, 0), new Date(2026, 11, 26, 10, 0))
      ];
      const pick: HomeCardSchedulePick = selectHomeCardSchedules(schedules, now);
      expect(pick.today.length === 2).assertTrue();
      expect(pick.today[0].title === '全天').assertTrue();
      expect(pick.today[1].title === '进行中').assertTrue();
      expect(pick.next === undefined).assertTrue();
    })

    it('fallsBackToNearestScheduleWithinSevenDays', 0, () => {
      const now: number = new Date(2026, 11, 26, 12, 0).getTime();
      const schedules: YiguangSchedule[] = [
        schedule(1, '昨天', new Date(2026, 11, 25, 9, 0), new Date(2026, 11, 25, 10, 0)),
        schedule(4, '八天后', new Date(2027, 0, 3, 9, 0), new Date(2027, 0, 3, 10, 0)),
        schedule(2, '明天', new Date(2026, 11, 27, 9, 0), new Date(2026, 11, 27, 10, 0)),
        schedule(3, '后天', new Date(2026, 11, 28, 9, 0), new Date(2026, 11, 28, 10, 0))
      ];
      const pick: HomeCardSchedulePick = selectHomeCardSchedules(schedules, now);
      expect(pick.today.length === 0).assertTrue();
      expect(pick.next !== undefined).assertTrue();
      expect(pick.next?.title === '明天').assertTrue();
      expect(pick.nextDays === 1).assertTrue();

      const boundary: HomeCardSchedulePick = selectHomeCardSchedules([
        schedule(5, '八天后', new Date(2027, 0, 3, 9, 0), new Date(2027, 0, 3, 10, 0)),
        schedule(6, '七天后', new Date(2027, 0, 2, 9, 0), new Date(2027, 0, 2, 10, 0))
      ], now);
      expect(boundary.next?.title === '七天后').assertTrue();
      expect(boundary.nextDays === 7).assertTrue();

      const expired: HomeCardSchedulePick = selectHomeCardSchedules([
        schedule(7, '已结束', new Date(2026, 11, 26, 9, 0), new Date(2026, 11, 26, 10, 0)),
        schedule(8, '八天后', new Date(2027, 0, 3, 9, 0), new Date(2027, 0, 3, 10, 0))
      ], now);
      expect(expired.today.length === 0).assertTrue();
      expect(expired.next === undefined).assertTrue();

      const empty: HomeCardSchedulePick = selectHomeCardSchedules([], now);
      expect(empty.today.length === 0).assertTrue();
      expect(empty.next === undefined).assertTrue();
    })

    it('filtersTodayArrivedLetters', 0, () => {
      const now: number = new Date(2026, 11, 26, 12, 0).getTime();
      const letters: TimeLetter[] = [
        letter('arrivedLate', 'arrived', new Date(2026, 11, 26, 10, 0)),
        letter('arrivedEarly', 'arrived', new Date(2026, 11, 26, 8, 0)),
        letter('waitingDue', 'waiting', new Date(2026, 11, 26, 11, 0)),
        letter('waitingFuture', 'waiting', new Date(2026, 11, 26, 18, 0)),
        letter('yesterday', 'arrived', new Date(2026, 11, 25, 12, 0)),
        letter('draft', 'draft', new Date(2026, 11, 26, 9, 0))
      ];
      const today: TimeLetter[] = todayArrivedLetters(letters, now);
      expect(today.length === 3).assertTrue();
      expect(today[0].id === 'arrivedEarly').assertTrue();
      expect(today[1].id === 'arrivedLate').assertTrue();
      expect(today[2].id === 'waitingDue').assertTrue();
    })

    it('parsesScheduleCacheAndSkipsInvalidItems', 0, () => {
      const raw: string = '[{"id":2,"title":"B","startTime":200,"endTime":300,"isAllDay":false},' +
        '{"id":"bad","title":"X","startTime":1,"endTime":2,"isAllDay":false},' +
        '{"id":1,"title":"A","startTime":100,"endTime":150,"isAllDay":true}]';
      const list: YiguangSchedule[] = parseScheduleList(raw);
      expect(list.length === 2).assertTrue();
      expect(list[0].id === 1).assertTrue();
      expect(list[1].id === 2).assertTrue();
      expect(parseScheduleList('not-json').length === 0).assertTrue();
    })

    it('keepsCrossCalendarScheduleIdsAndDedupesByCalendar', 0, () => {
      const raw: string = '[' +
        '{"id":7,"calendarId":10,"title":"系统日程","startTime":100,"endTime":200,"isAllDay":false},' +
        '{"id":7,"calendarId":20,"title":"驿光日程","startTime":100,"endTime":200,"isAllDay":false},' +
        '{"id":7,"calendarId":"bad","title":"坏数据","startTime":100,"endTime":200,"isAllDay":false}' +
        ']';
      const list: YiguangSchedule[] = parseScheduleList(raw);
      expect(list.length === 2).assertTrue();
      expect(list[0].calendarId === 10 && list[1].calendarId === 20).assertTrue();
      expect(scheduleCacheKey(10, 7, 100) !== scheduleCacheKey(20, 7, 100)).assertTrue();
      expect(scheduleCacheKey(10, 7, 100)).assertEqual('10:7:100');
    })

    it('recognizesHolidayCalendarAccounts', 0, () => {
      expect(isHolidayCalendar('CN', 'holiday', '常用节假日')).assertTrue();
      expect(isHolidayCalendar('CN', 'HOLIDAY', '')).assertTrue();
      expect(isHolidayCalendar('CN', 'local', '常用节假日')).assertTrue();
      expect(isHolidayCalendar('phone', 'local', 'Phone')).assertFalse();
      expect(isHolidayCalendar('CN', 'local', '个人日历')).assertFalse();
    })

    it('computesCompactMaxCharsFromActualCardWidth', 0, () => {
      expect(computeCompactMaxChars(150, true) === 8).assertTrue();
      expect(computeCompactMaxChars(150, false) === 11).assertTrue();
      expect(computeCompactMaxChars(180, true) === 11).assertTrue();
      expect(computeCompactMaxChars(120, true) === 6).assertTrue();
      expect(computeCompactMaxChars(0, true) === 8).assertTrue();
      expect(computeCompactLeftWidth(150, true) === 103).assertTrue();
      expect(computeCompactLeftWidth(150, false) === 134).assertTrue();
      expect(computeCompactLeftWidth(0, true) === 103).assertTrue();
    })

    it('placesCompactScheduleTitleOnSecondLineWithinMaxChars', 0, () => {
      expect(compactTitleOnSecondLine('一二三四五六七八', 8)).assertTrue();
      expect(compactTitleOnSecondLine(' 一二三四五六七八 ', 8)).assertTrue();
      expect(compactTitleOnSecondLine('一二三四五六七八九', 8)).assertFalse();
      expect(compactTitleOnSecondLine('abcdefgh', 8)).assertTrue();
      expect(compactTitleOnSecondLine('abcdefghi', 8)).assertFalse();
    })

    it('recognizesTimeCalendarWidgetTarget', 0, () => {
      const match: Record<string, Object> = JSON.parse('{"target":"time_calendar"}') as Record<string, Object>;
      const other: Record<string, Object> = JSON.parse('{"message":"open","target":"other"}') as Record<string, Object>;
      expect(isTimeCalendarWidgetTarget(match)).assertTrue();
      expect(isTimeCalendarWidgetTarget(other)).assertFalse();
      expect(isTimeCalendarWidgetTarget(undefined)).assertFalse();
    })

    it('recognizesReminderMailboxTarget', 0, () => {
      const match: Record<string, Object> = JSON.parse('{"target":"time_mailbox"}') as Record<string, Object>;
      const other: Record<string, Object> = JSON.parse('{"target":"time_calendar"}') as Record<string, Object>;
      expect(isTimeMailboxReminderTarget(match)).assertTrue();
      expect(isTimeMailboxReminderTarget(other)).assertFalse();
      expect(isTimeMailboxReminderTarget(undefined)).assertFalse();
    })
  })
}
