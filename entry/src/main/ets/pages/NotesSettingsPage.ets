import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { PAGE_FADE_CURVE, PAGE_FADE_DURATION } from '../common/PageTransitions';

interface NotesIssue {
  key: string;
  title: Resource;
  detail: Resource;
  fixed: boolean;
}

interface NotesIssueGroup {
  key: string;
  header: Resource;
  issues: NotesIssue[];
}

@Entry
@Component
struct NotesSettingsPage {
  private issueGroups(): NotesIssueGroup[] {
    const home: NotesIssue[] = [];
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
    const discover: NotesIssue[] = [];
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
    const time: NotesIssue[] = [];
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
      key: 'collection_footprints',
      title: $r('app.string.settings_notes_issue_collection_footprints'),
      detail: $r('app.string.settings_notes_issue_collection_footprints_detail'),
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
      key: 'calendar_connect',
      title: $r('app.string.settings_notes_issue_calendar_connect'),
      detail: $r('app.string.settings_notes_issue_calendar_connect_detail'),
      fixed: false
    });
    time.push({
      key: 'letter_share',
      title: $r('app.string.settings_notes_issue_letter_share'),
      detail: $r('app.string.settings_notes_issue_letter_share_detail'),
      fixed: false
    });
    const ungrouped: NotesIssue[] = [];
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
    ungrouped.push({
      key: 'huawei_one_click_login',
      title: $r('app.string.settings_notes_issue_huawei_one_click_login'),
      detail: $r('app.string.settings_notes_issue_huawei_one_click_login_detail'),
      fixed: false
    });
    const groups: NotesIssueGroup[] = [];
    groups.push({ key: 'home', header: $r('app.string.settings_notes_group_home'), issues: home });
    groups.push({ key: 'discover', header: $r('app.string.settings_notes_group_discover'), issues: discover });
    groups.push({ key: 'time', header: $r('app.string.settings_notes_group_time'), issues: time });
    groups.push({ key: 'ungrouped', header: $r('app.string.settings_notes_group_ungrouped'), issues: ungrouped });
    return groups;
  }

  @Builder
  issueCard(issue: NotesIssue) {
    Column({ space: 6 }) {
      Row({ space: 8 }) {
        Text(issue.title)
          .layoutWeight(1)
          .fontSize(16)
          .fontColor($r('app.color.floating_card_text'))
        Text(issue.fixed ? $r('app.string.settings_notes_status_fixed') :
          $r('app.string.settings_notes_status_known'))
          .fontSize(12)
          .fontColor(issue.fixed ? $r('sys.color.icon_emphasize') : $r('sys.color.font_secondary'))
      }
      .width('100%')

      Text(issue.detail)
        .width('100%')
        .fontSize(13)
        .fontColor($r('sys.color.font_secondary'))
    }
    .width('100%')
    .alignItems(HorizontalAlign.Start)
    .padding(16)
    .borderRadius($r('sys.float.corner_radius_level8'))
    .backgroundColor($r('app.color.floating_card_bg'))
  }

  @Builder
  notesContent() {
    ListItem() {
      Text($r('app.string.settings_notes_intro'))
        .width('100%')
        .padding({ left: 0, right: 0 })
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
    }

    ListItem() {
      Text($r('app.string.settings_notes_issues_header'))
        .width('100%')
        .padding({ left: 0, top: 8, bottom: 2 })
        .fontSize(14)
        .fontColor($r('sys.color.font_secondary'))
    }

    ForEach(this.issueGroups(), (group: NotesIssueGroup): void => {
      ListItem() {
        Text(group.header)
          .width('100%')
          .padding({ left: 0, top: 8, bottom: 8 })
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
      }

      ForEach(group.issues, (issue: NotesIssue): void => {
        ListItem() {
          this.issueCard(issue)
        }
      }, (issue: NotesIssue): string => issue.key)
    }, (group: NotesIssueGroup): string => group.key)
  }

  build() {
    Column() {
      SettingsPageLayout({
        title: $r('app.string.settings_notes_title'),
        listContent: (): void => this.notesContent()
      })
    }
    .width('100%')
    .height('100%')
  }

  pageTransition() {
    // 未指定路由类型（如 replaceUrl）时两端同时淡入淡出；Push/Pop 只让顶层页面做透明度，减少整页合成。
    PageTransitionEnter({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.None, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionEnter({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
    PageTransitionExit({ type: RouteType.Push, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionEnter({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(1)
    PageTransitionExit({ type: RouteType.Pop, duration: PAGE_FADE_DURATION, curve: PAGE_FADE_CURVE }).opacity(0)
  }
}
