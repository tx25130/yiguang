import { describe, it, expect } from '@ohos/hypium';
import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { abilityDelegatorRegistry } from '@kit.TestKit';
import { common, Want } from '@kit.AbilityKit';
import {
  SelfCard, SelfEvent, SelfEventType, BirthdayCalendar, LetterRecommendationTrigger, SolarDate,
  createDefaultSelfCard, normalizeSelfCard, parseSelfCard, collectLetterRecommendationTriggers,
  lunarDatePartsForSolar, isValidLunarDate, findLunarSolarDate, isValidBirthdayDate,
  copySelfCard, selfCardSolarBirthday, SELF_EVENT_TYPES, loadSelfCard, parseSolarDate, formatIsoDate
} from '../../../main/ets/common/SelfCard';
import {
  getAllPaperTemplates, getPaperCategories, getPaperRecommendations, TimePaperCategory, TimePaperRecommendation,
  TimePaperTemplate
} from '../../../main/ets/common/TimePaper';
import {
  planBackfillWritingReminders, planWritingReminderDays, WritingBackfillReminder, WritingReminderDay
} from '../../../main/ets/common/WritingRecommendationReminder';
import {
  isTimeMailboxReminderTarget, REMINDER_ROUTE_TIME_WRITE, writingReminderDate,
  writingReminderRecommendationId
} from '../../../main/ets/common/ReminderRoute';

interface LifeEventDateCase {
  event: SelfEvent;
  month: number;
  day: number;
}

function makeEvent(id: string, type: SelfEventType, date: string, name: string = '', recordedOn?: string): SelfEvent {
  return { id, type, date, name, recordedOn };
}

function makeCard(nickName: string, birthday: string, calendar: BirthdayCalendar, leapMonth: boolean,
  events: SelfEvent[]): SelfCard {
  return { nickName, birthday, birthdayCalendar: calendar, birthdayLeapMonth: leapMonth, events };
}

function localDate(year: number, month: number, day: number): Date {
  return new Date(year, month - 1, day, 12, 0, 0, 0);
}

function hasTrigger(triggers: LetterRecommendationTrigger[], kind: string, years: number): boolean {
  return triggers.some((trigger: LetterRecommendationTrigger): boolean =>
    trigger.kind === kind && trigger.years === years);
}

function triggerOf(triggers: LetterRecommendationTrigger[], kind: string): LetterRecommendationTrigger | undefined {
  return triggers.find((trigger: LetterRecommendationTrigger): boolean => trigger.kind === kind);
}

export default function selfCardTest() {
  describe('WritingRecommendationDemo', () => {
    it('postsOneShortRecommendationNotification', 0, async (): Promise<void> => {
      const appContext: common.Context = abilityDelegatorRegistry.getAbilityDelegator().getAppContext();
      const delegator = abilityDelegatorRegistry.getAbilityDelegator();
      let cardContext: common.Context = appContext;
      try {
        const want: Want = { bundleName: 'com.tx.yiguang', abilityName: 'EntryAbility' };
        await delegator.startAbility(want);
        await sleep(1200);
        const topAbility = await delegator.getCurrentTopAbility();
        cardContext = topAbility.context;
      } catch (err) {
        console.info('[WritingRecommendationDemo] launch failed: ' + JSON.stringify(err));
      }
      let card: SelfCard = loadSelfCard(cardContext);
      const now: Date = new Date();
      const plans: WritingReminderDay[] = planWritingReminderDays(card, now);
      const target: WritingReminderDay | undefined = plans.find((item: WritingReminderDay): boolean =>
        item.fireAt > now.getTime());
      // 卡片没有未来推荐时，用一个当天生效的演示事件验证通知与推荐页联动，不改动持久化数据。
      const demoDate: string = formatIsoDate(now.getFullYear(), now.getMonth() + 1, now.getDate());
      const demoCard: SelfCard = {
        nickName: card.nickName, birthday: card.birthday, birthdayCalendar: card.birthdayCalendar,
        birthdayLeapMonth: card.birthdayLeapMonth,
        events: card.events.concat({ id: 'writing-demo-event', type: 'school_start', name: '', date: demoDate })
      };
      const fallbackTarget: WritingReminderDay = { date: demoDate, fireAt: now.getTime() };
      const effectiveCard: SelfCard = target === undefined ? demoCard : card;
      const effectiveTarget: WritingReminderDay = target === undefined ? fallbackTarget : target;
      expect(effectiveCard.events.length > 0 || effectiveCard.birthday.length > 0).assertTrue();
      console.info('[WritingRecommendationDemo] fallback=' + (target === undefined).toString() +
        ' targetDate=' + effectiveTarget.date);
      const day: SolarDate | null = parseSolarDate(effectiveTarget.date);
      expect(day !== null).assertTrue();
      if (day === null) {
        return;
      }
      const recommendations: TimePaperRecommendation[] = getPaperRecommendations(effectiveCard,
        new Date(day.year, day.month - 1, day.day, 12), false);
      expect(recommendations.length > 0).assertTrue();
      if (recommendations.length === 0) {
        return;
      }
      const targetPaper: TimePaperRecommendation = recommendations[0];
      const title: string = appContext.resourceManager.getStringByNameSync('writing_reminder_title');
      const content: string = appContext.resourceManager.getStringByNameSync('writing_reminder_content');
      const request: reminderAgentManager.ReminderRequestTimer = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
        triggerTimeInSeconds: 20,
        wantAgent: {
          pkgName: 'com.tx.yiguang', abilityName: 'EntryAbility',
          parameters: { target: REMINDER_ROUTE_TIME_WRITE, recommendationDate: effectiveTarget.date }
        },
        title: title,
        content: content,
        ringDuration: 0,
        slotType: notificationManager.SlotType.SERVICE_INFORMATION,
        groupId: 'writing-demo:' + effectiveTarget.date + ':' + now.getTime().toString(),
        notificationId: 1900280300 + now.getSeconds()
      };
      try {
        const id: number = await reminderAgentManager.publishReminder(request);
        console.info('[WritingRecommendationDemo] date=' + effectiveTarget.date + ' paper=' + targetPaper.paperId +
          ' reminderId=' + id.toString());
        expect(id > 0).assertTrue();
      } catch (err) {
        const businessError: BusinessError = err as BusinessError;
        throw new Error('demo publish failed code=' + businessError.code.toString() +
          ' message=' + businessError.message);
      }
    })
  })
  describe('WritingReminderTapProbe', () => {
    it('publishesShortLivedWritingReminderProbes', 0, async (): Promise<void> => {
      const now: Date = new Date();
      const date: string = formatProbeDate(now);
      const valid: reminderAgentManager.ReminderInfo[] = await reminderAgentManager.getAllValidReminders();
      expect(valid.some((item: reminderAgentManager.ReminderInfo): boolean =>
        item.reminderReq.groupId === 'writing:' + date)).assertTrue();
      for (let index: number = 0; index < 2; index++) {
        const request: reminderAgentManager.ReminderRequestTimer = {
          reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_TIMER,
          triggerTimeInSeconds: index === 0 ? 35 : 95,
          wantAgent: {
            pkgName: 'com.tx.yiguang', abilityName: 'EntryAbility',
            parameters: { target: 'time_write_recommendation', recommendationDate: date }
          },
          title: '写信推荐验证',
          content: '写信跳转临时测试 ' + (index + 1).toString(),
          ringDuration: 0,
          slotType: notificationManager.SlotType.SERVICE_INFORMATION,
          groupId: 'writing-test-probe:' + index.toString(),
          notificationId: 1900280190 + index
        };
        try {
          const id: number = await reminderAgentManager.publishReminder(request);
          console.info('[WritingReminderTapProbe] ' + index.toString() + ' id=' + id.toString());
          expect(id > 0).assertTrue();
        } catch (err) {
          const businessError: BusinessError = err as BusinessError;
          throw new Error('probe publish failed code=' + businessError.code.toString() +
            ' message=' + businessError.message);
        }
      }
    })
  })
  describe('SelfCardTest', () => {
    it('convertsLegacyBirthdaysForTheSolarEditor', 0, () => {
      const legacy: SelfCard = makeCard('我', '2025-06-01', 'lunar', true, []);
      expect(selfCardSolarBirthday(legacy) === '2025-07-25').assertTrue();
      expect(legacy.birthday === '2025-06-01' && legacy.birthdayCalendar === 'lunar').assertTrue();
      expect(selfCardSolarBirthday(makeCard('我', '2026-08-15', 'lunar', false, [])) === '2026-09-25').assertTrue();
      expect(selfCardSolarBirthday(makeCard('我', '1990-05-20', 'solar', false, [])) === '1990-05-20').assertTrue();
      expect(selfCardSolarBirthday(makeCard('我', '', 'lunar', false, [])) === '').assertTrue();
    })

    it('normalizesDefaultsAndInvalidFields', 0, () => {
      const defaults: SelfCard = createDefaultSelfCard();
      expect(defaults.nickName === '我' && defaults.birthday === '' &&
        defaults.birthdayCalendar === 'solar' && !defaults.birthdayLeapMonth &&
        defaults.events.length === 0).assertTrue();

      const raw: SelfCard = {
        nickName: '   ',
        birthday: '2025-07-01',
        birthdayCalendar: 'lunar',
        birthdayLeapMonth: true,
        events: [
          makeEvent('school', 'school_start', '2010-09-01', '应忽略'),
          makeEvent('custom', 'custom', '2022-08-08', '  第一次看海  '),
          makeEvent('badCustom', 'custom', '2022-08-08', '   '),
          makeEvent('badDate', 'work_start', '2022-02-30', '')
        ]
      };
      const normalized: SelfCard = normalizeSelfCard(raw);
      expect(normalized.nickName === '我').assertTrue();
      expect(normalized.birthday === '' && !normalized.birthdayLeapMonth).assertTrue();
      expect(normalized.events.length === 2).assertTrue();
      expect(normalized.events[0].type === 'school_start' && normalized.events[0].name === '').assertTrue();
      expect(normalized.events[1].type === 'custom' && normalized.events[1].name === '第一次看海').assertTrue();
      const badType: SelfCard = parseSelfCard(
        '{"nickName":"小驿","birthday":"","birthdayCalendar":"solar","birthdayLeapMonth":false,' +
        '"events":[{"id":"badType","type":"unknown","name":"","date":"2022-01-01"}]}');
      expect(badType.events.length === 0).assertTrue();

      const roundTrip: SelfCard = parseSelfCard(JSON.stringify(normalized));
      expect(roundTrip.nickName === normalized.nickName &&
        roundTrip.events.length === normalized.events.length &&
        roundTrip.events[1].name === '第一次看海').assertTrue();
      expect(parseSelfCard('{bad json').nickName === '我').assertTrue();
      const copy: SelfCard = copySelfCard(normalized);
      copy.events[0].name = 'changed';
      expect(normalized.events[0].name === '').assertTrue();

      expect(SELF_EVENT_TYPES.length === 6 &&
        SELF_EVENT_TYPES.includes('retirement') && SELF_EVENT_TYPES.includes('custom')).assertTrue();
    })

    it('computesSolarBirthdayTriggers', 0, () => {
      const card: SelfCard = makeCard('小驿', '1990-05-20', 'solar', false, []);
      expect(hasTrigger(collectLetterRecommendationTriggers(card, localDate(2027, 5, 20)), 'birthday', 37))
        .assertTrue();
      expect(collectLetterRecommendationTriggers(card, localDate(2027, 5, 20)).length === 1).assertTrue();

      const eighteen: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2008, 5, 20));
      expect(eighteen.length === 2).assertTrue();
      expect(hasTrigger(eighteen, 'birthday', 18) && hasTrigger(eighteen, 'turning_eighteen', 18)).assertTrue();
      expect(triggerOf(eighteen, 'turning_eighteen')?.birthdayCalendar === 'solar').assertTrue();

      const decade: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2020, 5, 20));
      expect(decade.length === 2).assertTrue();
      expect(hasTrigger(decade, 'birthday', 30) && hasTrigger(decade, 'decade_birthday', 30)).assertTrue();
      expect(triggerOf(decade, 'turning_eighteen') === undefined).assertTrue();

      expect(collectLetterRecommendationTriggers(card, localDate(2027, 5, 21)).length === 0).assertTrue();
      expect(collectLetterRecommendationTriggers(makeCard('小驿', '', 'solar', false, []),
        localDate(2027, 5, 20)).length === 0).assertTrue();
      expect(collectLetterRecommendationTriggers(makeCard('小驿', '2030-05-20', 'solar', false, []),
        localDate(2027, 5, 20)).length === 0).assertTrue();
    })

    it('computesLunarBirthdayAndLeapMonthTriggers', 0, () => {
      const lunarParts = lunarDatePartsForSolar(2026, 9, 25);
      expect(lunarParts !== null && lunarParts.year === 2026 && lunarParts.month === 8 &&
        lunarParts.day === 15 && !lunarParts.leapMonth).assertTrue();
      const leapParts = lunarDatePartsForSolar(2025, 7, 25);
      expect(leapParts !== null && leapParts.year === 2025 && leapParts.month === 6 &&
        leapParts.day === 1 && leapParts.leapMonth).assertTrue();
      expect(isValidLunarDate(2025, 6, 1, true)).assertTrue();
      expect(isValidLunarDate(2026, 6, 1, true)).assertFalse();
      const leapSolar = findLunarSolarDate(2017, 6, 1, true);
      expect(leapSolar !== null && leapSolar.year === 2017 && leapSolar.month === 7 &&
        leapSolar.day === 23).assertTrue();
      expect(isValidBirthdayDate('2017-06-01', 'lunar', true)).assertTrue();
      expect(isValidBirthdayDate('2017-06-01', 'lunar', false)).assertTrue();
      expect(isValidBirthdayDate('2026-06-01', 'lunar', true)).assertFalse();

      const card: SelfCard = makeCard('小驿', '1990-08-15', 'lunar', false, []);
      const annual: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2026, 9, 25));
      expect(annual.length === 1 && hasTrigger(annual, 'birthday', 36)).assertTrue();
      expect(triggerOf(annual, 'birthday')?.birthdayCalendar === 'lunar').assertTrue();

      const eighteen: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(
        makeCard('小驿', '2008-08-15', 'lunar', false, []), localDate(2026, 9, 25));
      expect(hasTrigger(eighteen, 'birthday', 18) && hasTrigger(eighteen, 'turning_eighteen', 18)).assertTrue();

      const decade: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2020, 10, 1));
      expect(hasTrigger(decade, 'birthday', 30) && hasTrigger(decade, 'decade_birthday', 30)).assertTrue();
      expect(collectLetterRecommendationTriggers(card, localDate(2026, 9, 26)).length === 0).assertTrue();

      // 2017 年有闰六月：2025 年同样是闰六月，按真实农历年份差计算为 8 岁。
      const leapBirth: SelfCard = makeCard('小驿', '2017-06-01', 'lunar', true, []);
      const leapAnnual: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(leapBirth, localDate(2025, 7, 25));
      expect(leapAnnual.length === 1 && hasTrigger(leapAnnual, 'birthday', 8)).assertTrue();
      const leapNotExist: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(leapBirth, localDate(2026, 9, 25));
      expect(leapNotExist.length === 0).assertTrue();
    })

    it('computesEventTriggersAndKeepsAllKinds', 0, () => {
      const events: SelfEvent[] = [
        makeEvent('school', 'school_start', '2010-05-20'),
        makeEvent('graduation', 'graduation', '2013-05-20'),
        makeEvent('work', 'work_start', '2018-05-20'),
        makeEvent('retire', 'retirement', '2026-05-20'),
        makeEvent('marriage', 'marriage', '2021-05-20'),
        makeEvent('trip', 'custom', '2022-05-20', '第一次看海')
      ];
      const card: SelfCard = makeCard('小驿', '', 'solar', false, events);
      const hit: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2026, 5, 20));
      expect(hit.length === 6).assertTrue();
      expect(hasTrigger(hit, 'school_start', 16) && hasTrigger(hit, 'graduation', 13)).assertTrue();
      expect(hasTrigger(hit, 'work_start', 8) && hasTrigger(hit, 'retirement', 0)).assertTrue();
      expect(hasTrigger(hit, 'marriage', 5) && hasTrigger(hit, 'custom', 4)).assertTrue();
      const custom: LetterRecommendationTrigger | undefined = triggerOf(hit, 'custom');
      expect(custom !== undefined && custom.eventName === '第一次看海' &&
        custom.eventId === 'trip' && custom.eventType === 'custom').assertTrue();
      expect(triggerOf(hit, 'retirement')?.eventId === 'retire').assertTrue();
      const ids: Set<string> = new Set<string>();
      for (const trigger of hit) ids.add(trigger.id);
      expect(ids.size === 6).assertTrue();

      const nextYear: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2027, 5, 20));
      expect(nextYear.length === 5).assertTrue();
      expect(triggerOf(nextYear, 'retirement') === undefined).assertTrue();
      expect(hasTrigger(nextYear, 'school_start', 17) && hasTrigger(nextYear, 'custom', 5)).assertTrue();
      expect(collectLetterRecommendationTriggers(card, localDate(2026, 5, 21)).length === 0).assertTrue();

      // 缺少日期或类型非法的条目在归一化与触发时被跳过，不影响其它条目。
      const partial: SelfCard = makeCard('小驿', '', 'solar', false, [
        makeEvent('school', 'school_start', ''),
        makeEvent('bad', 'graduation', '2022-02-30'),
        makeEvent('work', 'work_start', '2018-05-20')
      ]);
      const onlyWork: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(partial, localDate(2026, 5, 20));
      expect(onlyWork.length === 1 && onlyWork[0].eventId === 'work' && onlyWork[0].years === 8).assertTrue();

      const future: SelfCard = makeCard('小驿', '', 'solar', false, [
        makeEvent('future', 'custom', '2030-05-20', '未来重要日')
      ]);
      expect(collectLetterRecommendationTriggers(future, localDate(2027, 5, 20)).length === 0).assertTrue();
    })

    it('keepsSolarLeapBirthdaysOnFebruary29', 0, () => {
      const card: SelfCard = makeCard('测试', '2008-02-29', 'solar', false, []);
      expect(collectLetterRecommendationTriggers(card, localDate(2008, 2, 29)).length).assertEqual(0);
      expect(collectLetterRecommendationTriggers(card, localDate(2026, 2, 28)).length).assertEqual(0);
      expect(collectLetterRecommendationTriggers(card, localDate(2026, 3, 1)).length).assertEqual(0);

      const leapBirthday: LetterRecommendationTrigger[] =
        collectLetterRecommendationTriggers(card, localDate(2028, 2, 29));
      expect(leapBirthday.length).assertEqual(2);
      expect(triggerOf(leapBirthday, 'birthday')?.years ?? -1).assertEqual(20);
      expect(triggerOf(leapBirthday, 'decade_birthday')?.date ?? '').assertEqual('2028-02-29');
      expect(triggerOf(leapBirthday, 'turning_eighteen') === undefined).assertTrue();
    })

    it('matchesRecurringLifeEventsOnTheirOwnDateAndAnniversary', 0, () => {
      const cases: LifeEventDateCase[] = [
        { event: makeEvent('school', 'school_start', '2026-09-01'), month: 9, day: 1 },
        { event: makeEvent('graduation', 'graduation', '2026-06-30'), month: 6, day: 30 },
        { event: makeEvent('work', 'work_start', '2026-07-15'), month: 7, day: 15 },
        { event: makeEvent('marriage', 'marriage', '2026-10-10'), month: 10, day: 10 },
        { event: makeEvent('sea', 'custom', '2026-12-12', '第一次看海'), month: 12, day: 12 }
      ];
      const card: SelfCard = makeCard('测试', '', 'solar', false,
        cases.map((fixture: LifeEventDateCase): SelfEvent => fixture.event));

      for (const fixture of cases) {
        expect(collectLetterRecommendationTriggers(card, localDate(2025, fixture.month, fixture.day)).length)
          .assertEqual(0);
        expect(collectLetterRecommendationTriggers(card, localDate(2026, fixture.month, fixture.day - 1)).length)
          .assertEqual(0);
        expect(collectLetterRecommendationTriggers(card, localDate(2027, fixture.month, fixture.day + 1)).length)
          .assertEqual(0);

        const first: LetterRecommendationTrigger[] =
          collectLetterRecommendationTriggers(card, localDate(2026, fixture.month, fixture.day));
        expect(first.length).assertEqual(1);
        expect(first[0].kind).assertEqual(fixture.event.type);
        expect(first[0].eventId).assertEqual(fixture.event.id);
        expect(first[0].eventName).assertEqual(fixture.event.name);
        expect(first[0].date).assertEqual(fixture.event.date);
        expect(first[0].years).assertEqual(0);

        const anniversary: LetterRecommendationTrigger[] =
          collectLetterRecommendationTriggers(card, localDate(2027, fixture.month, fixture.day));
        expect(anniversary.length).assertEqual(1);
        expect(anniversary[0].eventId).assertEqual(fixture.event.id);
        expect(anniversary[0].years).assertEqual(1);
        expect(anniversary[0].id === first[0].id).assertFalse();
      }
    })

    it('onlyRecommendsRetirementOnTheRecordedDate', 0, () => {
      const card: SelfCard = makeCard('测试', '', 'solar', false, [
        makeEvent('retirement', 'retirement', '2027-01-01')
      ]);
      expect(collectLetterRecommendationTriggers(card, localDate(2026, 1, 1)).length).assertEqual(0);
      expect(collectLetterRecommendationTriggers(card, localDate(2026, 12, 31)).length).assertEqual(0);
      const hits: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2027, 1, 1));
      expect(hits.length).assertEqual(1);
      expect(hits[0].kind).assertEqual('retirement');
      expect(hits[0].years).assertEqual(0);
      expect(collectLetterRecommendationTriggers(card, localDate(2027, 1, 2)).length).assertEqual(0);
      expect(collectLetterRecommendationTriggers(card, localDate(2028, 1, 1)).length).assertEqual(0);
    })

    it('recommendsNewlyBackfilledEventsOnTheirEntryDay', 0, () => {
      const recordedOn: string = '2027-01-02';
      const events: SelfEvent[] = SELF_EVENT_TYPES.map((type: SelfEventType): SelfEvent =>
        makeEvent(type, type, '2022-06-30', type === 'custom' ? '第一次看海' : '', recordedOn));
      const original: SelfCard = makeCard('测试', '', 'solar', false, events);
      const saved: SelfCard = parseSelfCard(JSON.stringify(copySelfCard(original)));
      expect(saved.events.every((event: SelfEvent): boolean => event.recordedOn === recordedOn)).assertTrue();

      const day: Date = localDate(2027, 1, 2);
      const hits: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(saved, day);
      expect(hits.length).assertEqual(6);
      expect(hits.every((hit: LetterRecommendationTrigger): boolean => hit.years === 0)).assertTrue();
      expect(triggerOf(hits, 'custom')?.eventName ?? '').assertEqual('第一次看海');
      expect(getPaperRecommendations(saved, day).map((item: TimePaperRecommendation): string => item.paperId)
        .join(',')).assertEqual('grid,ruled,grid,ruled,vintage,blank');
      expect(getPaperRecommendations(saved, localDate(2027, 1, 1)).length).assertEqual(0);
      expect(getPaperRecommendations(saved, localDate(2027, 1, 3)).length).assertEqual(0);
      expect(getPaperRecommendations(saved, localDate(2028, 1, 2)).length).assertEqual(0);
      expect(triggerOf(collectLetterRecommendationTriggers(saved, localDate(2027, 6, 30)), 'retirement') === undefined)
        .assertTrue();
    })

    it('keepsTheAnniversaryWhenBackfilledOnTheSameDay', 0, () => {
      const card: SelfCard = makeCard('测试', '', 'solar', false, [
        makeEvent('graduation', 'graduation', '2022-01-02', '', '2027-01-02')
      ]);
      const day: Date = localDate(2027, 1, 2);
      const hits: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, day);
      expect(hits.length).assertEqual(1);
      expect(hits[0].years).assertEqual(5);
      expect(collectLetterRecommendationTriggers(card, day, false)[0].years).assertEqual(5);
      expect(collectLetterRecommendationTriggers(card, localDate(2028, 1, 2))[0].years).assertEqual(6);
    })

    it('ignoresLegacyAndInvalidBackfillDates', 0, () => {
      const original: SelfCard = makeCard('测试', '', 'solar', false, [
        makeEvent('legacy', 'work_start', '2022-06-30'),
        makeEvent('bad', 'graduation', '2022-06-30', '', '2026-02-30'),
        makeEvent('future', 'school_start', '2027-08-15', '', '2027-01-02')
      ]);
      const normalized: SelfCard = normalizeSelfCard(original);
      expect(normalized.events.length).assertEqual(3);
      expect(normalized.events.every((event: SelfEvent): boolean => event.recordedOn === undefined)).assertTrue();
      expect(getPaperRecommendations(normalized, localDate(2027, 1, 2)).length).assertEqual(0);
      expect(hasTrigger(collectLetterRecommendationTriggers(normalized, localDate(2027, 6, 30)), 'work_start', 5))
        .assertTrue();
    })

    it('keepsAllSameDayRecommendationsAfterCardRoundTrip', 0, () => {
      const card: SelfCard = makeCard('测试', '2008-09-01', 'solar', false, [
        makeEvent('primary', 'school_start', '2014-09-01'),
        makeEvent('college', 'school_start', '2026-09-01'),
        makeEvent('handwritten', 'custom', '2025-09-01', '  写第一封信  ')
      ]);
      const day: Date = localDate(2026, 9, 1);
      const saved: SelfCard = parseSelfCard(JSON.stringify(card));
      const hits: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(saved, day);
      expect(hits.length).assertEqual(5);
      expect(hasTrigger(hits, 'birthday', 18) && hasTrigger(hits, 'turning_eighteen', 18)).assertTrue();
      expect(hits.find((hit: LetterRecommendationTrigger): boolean => hit.eventId === 'primary')?.years ?? -1)
        .assertEqual(12);
      expect(hits.find((hit: LetterRecommendationTrigger): boolean => hit.eventId === 'college')?.years ?? -1)
        .assertEqual(0);
      expect(triggerOf(hits, 'custom')?.eventName ?? '').assertEqual('写第一封信');
      const ids: Set<string> = new Set<string>();
      for (const trigger of hits) {
        expect(trigger.date).assertEqual('2026-09-01');
        ids.add(trigger.id);
      }
      expect(ids.size).assertEqual(5);
      expect(JSON.stringify(hits)).assertEqual(JSON.stringify(collectLetterRecommendationTriggers(card, day)));
    })

    it('ignoresInvalidBirthdaysAndIncompleteEventsInMixedData', 0, () => {
      const card: SelfCard = makeCard('测试', '2008-02-30', 'solar', false, [
        makeEvent('undated', 'graduation', ''),
        makeEvent('bad-date', 'retirement', '2026-02-30'),
        makeEvent('unnamed', 'custom', '2026-02-28', '  '),
        makeEvent('future', 'marriage', '2027-02-28'),
        makeEvent('valid', 'work_start', '2020-02-28')
      ]);
      const hits: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, localDate(2026, 2, 28));
      expect(hits.length).assertEqual(1);
      expect(hits[0].eventId).assertEqual('valid');
      expect(hits[0].kind).assertEqual('work_start');
      expect(hits[0].years).assertEqual(6);
      expect(collectLetterRecommendationTriggers(card, new Date(NaN)).length).assertEqual(0);
    })

    it('switchesRecommendationsAtTheDeviceLocalMidnight', 0, () => {
      const card: SelfCard = makeCard('测试', '2016-09-01', 'solar', false, [
        makeEvent('school', 'school_start', '2022-09-01')
      ]);
      expect(collectLetterRecommendationTriggers(card, new Date(2026, 7, 31, 23, 59, 59)).length).assertEqual(0);
      const midnight: LetterRecommendationTrigger[] =
        collectLetterRecommendationTriggers(card, new Date(2026, 8, 1, 0, 0, 0));
      expect(midnight.length).assertEqual(3);
      expect(hasTrigger(midnight, 'birthday', 10) && hasTrigger(midnight, 'decade_birthday', 10)).assertTrue();
      expect(hasTrigger(midnight, 'school_start', 4)).assertTrue();
      expect(JSON.stringify(collectLetterRecommendationTriggers(card, new Date(2026, 8, 1, 23, 59, 59))))
        .assertEqual(JSON.stringify(midnight));
      expect(collectLetterRecommendationTriggers(card, new Date(2026, 8, 2, 0, 0, 0)).length).assertEqual(0);
    })

    it('classifiesEveryExistingPaperExactlyOnce', 0, () => {
      const ids: string[] = [];
      for (const category of getPaperCategories()) {
        for (const paperId of category.paperIds) {
          ids.push(paperId);
        }
      }
      const expected: string[] = getAllPaperTemplates().map((paper: TimePaperTemplate): string => paper.id);
      expect(JSON.stringify(ids.sort())).assertEqual(JSON.stringify(expected.sort()));
      expect(getPaperCategories().find((category: TimePaperCategory): boolean => category.id === 'travel')
        ?.paperIds.join(',') ?? '').assertEqual('trail');
    })

    it('combinesBirthdayMilestonesAndKeepsIndependentEventCards', 0, () => {
      const card: SelfCard = makeCard('测试', '2008-09-01', 'solar', false, [
        makeEvent('primary', 'school_start', '2014-09-01'),
        makeEvent('college', 'school_start', '2026-09-01'),
        makeEvent('work', 'work_start', '2025-09-01')
      ]);
      const day: Date = localDate(2026, 9, 1);
      const recommendations: TimePaperRecommendation[] = getPaperRecommendations(card, day);
      const triggers: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, day);
      expect(recommendations.length).assertEqual(4);
      expect(recommendations[0].id).assertEqual(triggerOf(triggers, 'turning_eighteen')?.id ?? '');
      expect(recommendations[0].paperId).assertEqual('minimal');
      const eventIds: string[] = triggers.filter((trigger: LetterRecommendationTrigger): boolean =>
        trigger.eventId.length > 0).map((trigger: LetterRecommendationTrigger): string => trigger.id);
      expect(JSON.stringify(recommendations.slice(1).map((item: TimePaperRecommendation): string => item.id)))
        .assertEqual(JSON.stringify(eventIds));
      expect(recommendations.slice(1).every((item: TimePaperRecommendation): boolean => item.paperId === 'grid'))
        .assertTrue();
      expect(getPaperRecommendations(card, localDate(2026, 9, 2)).length).assertEqual(0);
      expect(getPaperRecommendations(undefined, day).length).assertEqual(0);

      const decade: SelfCard = makeCard('测试', '1996-09-01', 'solar', false, []);
      const decadeTriggers: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(decade, day);
      const decadeRecommendations: TimePaperRecommendation[] = getPaperRecommendations(decade, day);
      expect(decadeRecommendations.length).assertEqual(1);
      expect(decadeRecommendations[0].id).assertEqual(triggerOf(decadeTriggers, 'decade_birthday')?.id ?? '');
    })

    it('mapsOtherEventsToExistingPapersWithoutExtendingRetirement', 0, () => {
      const card: SelfCard = makeCard('测试', '', 'solar', false, [
        makeEvent('graduation', 'graduation', '2020-01-02'),
        makeEvent('retirement', 'retirement', '2027-01-02'),
        makeEvent('marriage', 'marriage', '2024-01-02'),
        makeEvent('custom', 'custom', '2026-01-02', '第一次看海')
      ]);
      const retirementDay: TimePaperRecommendation[] = getPaperRecommendations(card, localDate(2027, 1, 2));
      const nextAnniversary: TimePaperRecommendation[] = getPaperRecommendations(card, localDate(2028, 1, 2));
      expect(retirementDay.map((item: TimePaperRecommendation): string => item.paperId).join(','))
        .assertEqual('ruled,ruled,vintage,blank');
      expect(nextAnniversary.map((item: TimePaperRecommendation): string => item.paperId).join(','))
        .assertEqual('ruled,vintage,blank');
    })

    it('plansOneWritingReminderPerDayAtNineLocalTime', 0, () => {
      const card: SelfCard = makeCard('测试', '1997-01-02', 'solar', false, [
        makeEvent('school', 'school_start', '2020-01-02'),
        makeEvent('retirement', 'retirement', '2027-01-03'),
        makeEvent('later', 'work_start', '2027-03-10')
      ]);
      const now: Date = new Date(2027, 0, 2, 8, 0);
      const plans: WritingReminderDay[] = planWritingReminderDays(card, now);
      expect(plans.filter((item: WritingReminderDay): boolean => item.date === '2027-01-02').length).assertEqual(1);
      expect(plans[0].fireAt).assertEqual(new Date(2027, 0, 2, 9, 0).getTime());
      expect(plans[1].date).assertEqual('2027-01-03');
      expect(plans[2].date).assertEqual('2027-03-10');
      const later: Date = new Date(2027, 0, 2, 9, 1);
      const remaining: WritingReminderDay[] = planWritingReminderDays(card, later)
        .filter((item: WritingReminderDay): boolean => item.fireAt > later.getTime());
      expect(remaining[0].date).assertEqual('2027-01-03');
      expect(planWritingReminderDays(createDefaultSelfCard(), now).length).assertEqual(0);
    })

    it('sendsOneBackfillReminderPerEventOnEntryDay', 0, () => {
      const card: SelfCard = makeCard('测试', '', 'solar', false, [
        makeEvent('past', 'graduation', '2022-06-30', '', '2027-01-02'),
        makeEvent('retired', 'retirement', '2026-10-08', '', '2027-01-02'),
        makeEvent('school', 'school_start', '2020-09-01', '', '2027-01-02')
      ]);
      const now: Date = new Date(2027, 0, 2, 8, 0);
      expect(getPaperRecommendations(card, now).length).assertEqual(3);
      const reminders: WritingBackfillReminder[] = planBackfillWritingReminders(card, now);
      expect(reminders.length).assertEqual(3);
      expect(reminders.map((item: WritingBackfillReminder): string => item.eventId).join(',')).assertEqual('past,retired,school');
      expect(reminders.every((item: WritingBackfillReminder): boolean =>
        item.date === '2027-01-02' && item.recommendationId.length > 0)).assertTrue();
      const uniqueRecommendations: Set<string> = new Set<string>();
      for (const item of reminders) {
        uniqueRecommendations.add(item.recommendationId);
      }
      expect(uniqueRecommendations.size).assertEqual(3);
      expect(planBackfillWritingReminders(card, new Date(2027, 0, 2, 18, 30)).length).assertEqual(3);
      expect(planBackfillWritingReminders(card, localDate(2027, 1, 3)).length).assertEqual(0);
      const plans: WritingReminderDay[] = planWritingReminderDays(card, now);
      expect(plans.map((item: WritingReminderDay): string => item.date).join(',')).assertEqual('2027-06-30,2027-09-01');
      expect(getPaperRecommendations(card, localDate(2027, 6, 30), false).length).assertEqual(1);
    })

    it('boundsTheNumberOfUpcomingWritingReminders', 0, () => {
      const events: SelfEvent[] = [];
      for (let day: number = 10; day < 22; day++) {
        events.push(makeEvent('day-' + day, 'school_start', '2026-01-' + day));
      }
      const plans: WritingReminderDay[] = planWritingReminderDays(
        makeCard('测试', '', 'solar', false, events), localDate(2027, 1, 1));
      expect(plans.length).assertEqual(8);
      expect(plans[0].date).assertEqual('2027-01-10');
      expect(plans[7].date).assertEqual('2027-01-17');
    })

    it('separatesWritingReminderWantsFromArrivalAndRejectsInvalidDates', 0, () => {
      const match: Record<string, Object> =
        JSON.parse('{"target":"time_write_recommendation","recommendationDate":"2027-01-02"}') as Record<string, Object>;
      expect(writingReminderDate(match)).assertEqual('2027-01-02');
      expect(isTimeMailboxReminderTarget(match)).assertFalse();
      match['recommendationDate'] = '2027-02-29';
      expect(writingReminderDate(match)).assertEqual('');
      match['recommendationDate'] = ' 2027-01-02';
      expect(writingReminderDate(match)).assertEqual('');
      const missing: Record<string, Object> =
        JSON.parse('{"target":"time_write_recommendation"}') as Record<string, Object>;
      expect(writingReminderDate(missing)).assertEqual('');
      match['recommendationDate'] = '2027-01-02';
      match['target'] = 'time_mailbox';
      expect(writingReminderDate(match)).assertEqual('');
      expect(isTimeMailboxReminderTarget(match)).assertTrue();
      const withRecommendation: Record<string, Object> =
        JSON.parse('{"target":"time_write_recommendation","recommendationId":"event:abc:0:2027-01-02"}') as Record<string, Object>;
      expect(writingReminderRecommendationId(withRecommendation)).assertEqual('event:abc:0:2027-01-02');
      expect(writingReminderRecommendationId(match)).assertEqual('');
      match['target'] = REMINDER_ROUTE_TIME_WRITE;
      expect(writingReminderRecommendationId(match)).assertEqual('');
    })
  })
}

function formatProbeDate(now: Date): string {
  return now.getFullYear().toString() + '-' + (now.getMonth() + 1).toString().padStart(2, '0') +
    '-' + now.getDate().toString().padStart(2, '0');
}

function sleep(ms: number): Promise<void> {
  return new Promise<void>((resolve: (value: void | PromiseLike<void>) => void): void => {
    setTimeout((): void => { resolve(); }, ms);
  });
}
