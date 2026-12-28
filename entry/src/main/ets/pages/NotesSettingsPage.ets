import { SettingsPageLayout } from '../components/SettingsPageLayout';
import { getKnownIssueGroups, KnownIssue, KnownIssueGroup } from '../common/KnownIssues';

@Entry
@Component
struct NotesSettingsPage {
  @Builder
  issueCard(issue: KnownIssue) {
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

    ForEach(getKnownIssueGroups(), (group: KnownIssueGroup): void => {
      ListItem() {
        Text(group.header)
          .width('100%')
          .padding({ left: 0, top: 8, bottom: 8 })
          .fontSize(12)
          .fontColor($r('sys.color.font_secondary'))
      }

      ForEach(group.issues, (issue: KnownIssue): void => {
        ListItem() {
          this.issueCard(issue)
        }
      }, (issue: KnownIssue): string => issue.key)
    }, (group: KnownIssueGroup): string => group.key)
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
}
