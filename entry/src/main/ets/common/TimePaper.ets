import { collectLetterRecommendationTriggers, LetterRecommendationTrigger, SelfCard } from './SelfCard';

/**
 * 信纸模板定义（沉浸信纸单一样式；模板只在写信浮层底部工具条内选择）。
 * 历史遗留的 saveSelectedPaper/loadSelectedPaper（selectedPaper 持久化）无调用方，已移除。
 */
export interface TimePaperTemplate {
  id: string;
  name: Resource;
  opening: Resource;
  image: Resource;
  days: number;
}

export interface TimePaperCategory {
  id: string;
  title: Resource;
  paperIds: string[];
}

export interface TimePaperRecommendation {
  id: string;
  paperId: string;
  title: Resource;
  opening: Resource;
}

export function getPaperCategories(): TimePaperCategory[] {
  return [
    { id: 'everyday', title: $r('app.string.time_paper_group_everyday'), paperIds: ['default', 'blank', 'ruled'] },
    { id: 'future', title: $r('app.string.time_paper_group_future'), paperIds: ['grid', 'vintage', 'minimal', 'snow'] },
    { id: 'travel', title: $r('app.string.time_paper_group_travel'), paperIds: ['trail'] }
  ];
}

export function getAllPaperTemplates(): TimePaperTemplate[] {
  return [
    { id: 'default', name: $r('app.string.time_default'), opening: $r('app.string.time_open_default'),
      image: $r('app.media.paper_default'), days: 1 },
    { id: 'blank', name: $r('app.string.time_blank'), opening: $r('app.string.time_open_blank'),
      image: $r('app.media.paper_blank'), days: 7 },
    { id: 'ruled', name: $r('app.string.time_ruled'), opening: $r('app.string.time_open_ruled'),
      image: $r('app.media.paper_ruled'), days: 0 },
    { id: 'grid', name: $r('app.string.time_grid'), opening: $r('app.string.time_open_grid'),
      image: $r('app.media.paper_grid'), days: 100 },
    { id: 'vintage', name: $r('app.string.time_vintage'), opening: $r('app.string.time_open_vintage'),
      image: $r('app.media.paper_vintage'), days: 180 },
    { id: 'minimal', name: $r('app.string.time_minimal'), opening: $r('app.string.time_open_minimal'),
      image: $r('app.media.paper_minimal'), days: 365 },
    { id: 'trail', name: $r('app.string.time_trail'), opening: $r('app.string.time_open_trail'),
      image: $r('app.media.paper_trail'), days: 14 },
    { id: 'snow', name: $r('app.string.time_snow'), opening: $r('app.string.time_open_snow'),
      image: $r('app.media.paper_snow'), days: 90 },
  ];
}

function birthdayPaper(trigger: LetterRecommendationTrigger): TimePaperRecommendation {
  const age: number = trigger.years;
  return {
    id: trigger.id,
    paperId: 'minimal',
    title: $r('app.string.time_paper_recommend_birthday', age),
    opening: trigger.kind === 'turning_eighteen' ? $r('app.string.time_paper_prompt_eighteen') :
      $r('app.string.time_paper_prompt_birthday')
  };
}

function eventPaper(trigger: LetterRecommendationTrigger): TimePaperRecommendation | undefined {
  const isAnniversary: boolean = trigger.years > 0;
  const years: number = trigger.years;
  let paperId: string;
  let title: Resource;
  let opening: Resource;
  switch (trigger.kind) {
    case 'school_start':
      paperId = 'grid';
      title = isAnniversary ? $r('app.string.time_paper_recommend_school_years', years) :
        $r('app.string.time_paper_recommend_school_today');
      opening = $r('app.string.time_paper_prompt_school');
      break;
    case 'work_start':
      paperId = 'grid';
      title = isAnniversary ? $r('app.string.time_paper_recommend_work_years', years) :
        $r('app.string.time_paper_recommend_work_today');
      opening = $r('app.string.time_paper_prompt_work');
      break;
    case 'graduation':
      paperId = 'ruled';
      title = isAnniversary ? $r('app.string.time_paper_recommend_graduation_years', years) :
        $r('app.string.time_paper_recommend_graduation_today');
      opening = $r('app.string.time_paper_prompt_graduation');
      break;
    case 'retirement':
      paperId = 'ruled';
      title = $r('app.string.time_paper_recommend_retirement');
      opening = $r('app.string.time_paper_prompt_retirement');
      break;
    case 'marriage':
      paperId = 'vintage';
      title = isAnniversary ? $r('app.string.time_paper_recommend_marriage_years', years) :
        $r('app.string.time_paper_recommend_marriage_today');
      opening = $r('app.string.time_paper_prompt_marriage');
      break;
    case 'custom':
      paperId = 'blank';
      title = isAnniversary ? $r('app.string.time_paper_recommend_custom_years', trigger.eventName, years) :
        $r('app.string.time_paper_recommend_custom_today', trigger.eventName);
      opening = $r('app.string.time_paper_prompt_custom');
      break;
    default:
      return undefined;
  }
  return { id: trigger.id, paperId, title, opening };
}

/** 同一天的生日里程碑优先于普通生日，各个事件仍独立展示。 */
export function getPaperRecommendations(card: SelfCard | null | undefined, now: Date,
  includeRecordedEvents: boolean = true): TimePaperRecommendation[] {
  const triggers: LetterRecommendationTrigger[] = collectLetterRecommendationTriggers(card, now, includeRecordedEvents);
  const birthday: LetterRecommendationTrigger | undefined =
    triggers.find((trigger: LetterRecommendationTrigger): boolean => trigger.kind === 'turning_eighteen') ??
    triggers.find((trigger: LetterRecommendationTrigger): boolean => trigger.kind === 'decade_birthday') ??
    triggers.find((trigger: LetterRecommendationTrigger): boolean => trigger.kind === 'birthday');
  const recommendations: TimePaperRecommendation[] = birthday === undefined ? [] : [birthdayPaper(birthday)];
  for (const trigger of triggers) {
    const recommendation: TimePaperRecommendation | undefined = eventPaper(trigger);
    if (recommendation !== undefined) {
      recommendations.push(recommendation);
    }
  }
  return recommendations;
}
