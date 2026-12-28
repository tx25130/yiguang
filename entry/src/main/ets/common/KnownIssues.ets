/** 「我的 → 已知问题」列表与首次启动说明信共用的已知问题数据。 */

export interface KnownIssue {
  key: string;
  title: Resource;
  detail: Resource;
  fixed: boolean;
}

export interface KnownIssueGroup {
  key: string;
  header: Resource;
  issues: KnownIssue[];
}

export function getKnownIssueGroups(): KnownIssueGroup[] {
  const home: KnownIssue[] = [];
  home.push({
    key: 'multi_select',
    title: $r('app.string.settings_notes_issue_multi_select'),
    detail: $r('app.string.settings_notes_issue_multi_select_detail'),
    fixed: false
  });
  home.push({
    key: 'custom_import',
    title: $r('app.string.settings_notes_issue_custom_import'),
    detail: $r('app.string.settings_notes_issue_custom_import_detail'),
    fixed: false
  });
  const discover: KnownIssue[] = [];
  discover.push({
    key: 'hero_animation',
    title: $r('app.string.settings_notes_issue_hero_animation'),
    detail: $r('app.string.settings_notes_issue_hero_animation_detail'),
    fixed: false
  });
  discover.push({
    key: 'discover_map',
    title: $r('app.string.settings_notes_issue_discover_map'),
    detail: $r('app.string.settings_notes_issue_discover_map_detail'),
    fixed: false
  });
  const time: KnownIssue[] = [];
  time.push({
    key: 'mailbox_design',
    title: $r('app.string.settings_notes_issue_mailbox_design'),
    detail: $r('app.string.settings_notes_issue_mailbox_design_detail'),
    fixed: false
  });
  time.push({
    key: 'voice_input',
    title: $r('app.string.settings_notes_issue_voice_input'),
    detail: $r('app.string.settings_notes_issue_voice_input_detail'),
    fixed: false
  });
  time.push({
    key: 'reply_handling',
    title: $r('app.string.settings_notes_issue_reply_handling'),
    detail: $r('app.string.settings_notes_issue_reply_handling_detail'),
    fixed: false
  });
  time.push({
    key: 'paper_classification',
    title: $r('app.string.settings_notes_issue_paper_classification'),
    detail: $r('app.string.settings_notes_issue_paper_classification_detail'),
    fixed: false
  });
  time.push({
    key: 'letter_share',
    title: $r('app.string.settings_notes_issue_letter_share'),
    detail: $r('app.string.settings_notes_issue_letter_share_detail'),
    fixed: false
  });
  time.push({
    key: 'agent_notification',
    title: $r('app.string.settings_notes_issue_agent_notification'),
    detail: $r('app.string.settings_notes_issue_agent_notification_detail'),
    fixed: false
  });
  time.push({
    key: 'live_view_notification',
    title: $r('app.string.settings_notes_issue_live_view_notification'),
    detail: $r('app.string.settings_notes_issue_live_view_notification_detail'),
    fixed: false
  });
  const ungrouped: KnownIssue[] = [];
  ungrouped.push({
    key: 'tap_share_mail',
    title: $r('app.string.settings_notes_issue_tap_share_mail'),
    detail: $r('app.string.settings_notes_issue_tap_share_mail_detail'),
    fixed: false
  });
  ungrouped.push({
    key: 'scan',
    title: $r('app.string.settings_notes_issue_scan'),
    detail: $r('app.string.settings_notes_issue_scan_detail'),
    fixed: false
  });
  const groups: KnownIssueGroup[] = [];
  groups.push({ key: 'home', header: $r('app.string.settings_notes_group_home'), issues: home });
  groups.push({ key: 'discover', header: $r('app.string.settings_notes_group_discover'), issues: discover });
  groups.push({ key: 'time', header: $r('app.string.settings_notes_group_time'), issues: time });
  groups.push({ key: 'ungrouped', header: $r('app.string.settings_notes_group_ungrouped'), issues: ungrouped });
  return groups;
}
