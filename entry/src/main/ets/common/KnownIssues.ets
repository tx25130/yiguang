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
  const discover: KnownIssue[] = [];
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
  const ungrouped: KnownIssue[] = [];
  ungrouped.push({
    key: 'scan',
    title: $r('app.string.settings_notes_issue_scan'),
    detail: $r('app.string.settings_notes_issue_scan_detail'),
    fixed: false
  });
  const groups: KnownIssueGroup[] = [];
  groups.push({ key: 'discover', header: $r('app.string.settings_notes_group_discover'), issues: discover });
  groups.push({ key: 'time', header: $r('app.string.settings_notes_group_time'), issues: time });
  groups.push({ key: 'ungrouped', header: $r('app.string.settings_notes_group_ungrouped'), issues: ungrouped });
  return groups;
}
