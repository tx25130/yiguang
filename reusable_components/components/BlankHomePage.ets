import { BlurredTitlePage } from './BlurredTitlePage';

/**
 * 首页骨架（已删除所有内容）——参考模板，复制后使用；本目录不参与编译、禁止 import。
 *
 * 结构：渐变模糊顶栏（BlurredTitlePage）+ 空内容区。
 * - titleContent：可放页签、右上角 GlassCapsule 等；默认空。
 * - pageContent：固定为空（原首页的卡片/影像库全部删除）。
 *
 * ── 接回「页签 + 玻璃胶囊」的示例（注释，复制后按需启用）──────────────
 *
 * // 1) 页签状态
 * @State currentTab: number = 0;
 * private tabsScroller: Scroller = new Scroller();
 *
 * // 2) 单个页签（选中：缩放 1.1 + 透明度 1，未选 0.58，280ms）
 * @Builder tabItem(label: ResourceStr, index: number) {
 *   Text(label)
 *     .fontSize(16).fontWeight(FontWeight.Medium).maxLines(1).height('100%')
 *     .fontColor(this.currentTab === index ? $r('sys.color.font_emphasize')
 *       : $r('app.color.floating_card_text'))
 *     .opacity(this.currentTab === index ? 1 : 0.58)
 *     .scale({ x: this.currentTab === index ? 1.1 : 1, y: this.currentTab === index ? 1.1 : 1 })
 *     .animation({ duration: 280, curve: Curve.EaseOut })
 *     .textAlign(TextAlign.Center)
 *     .onClick(() => { this.currentTab = index; })
 * }
 *
 * // 3) 页签条（超宽横向滚动，配合 Scroller.scrollToIndex 自动居中）
 * @Builder tabStrip() {
 *   List({ space: 0, scroller: this.tabsScroller }) {
 *     ListItem() { this.tabItem('时间', 0) }.width(88)
 *     ListItem() { this.tabItem('地点', 1) }.width(88)
 *     ListItem() { this.tabItem('主题', 2) }.width(88)
 *   }
 *   .listDirection(Axis.Horizontal).scrollBar(BarState.Off)
 *   .layoutWeight(1).height('100%')
 * }
 *
 * // 4) 右上角胶囊内容（图标按钮）
 * @Builder capsuleActions() {
 *   Row() {
 *     Button({ type: ButtonType.Capsule, buttonStyle: ButtonStyleMode.TEXTUAL }) {
 *       SymbolGlyph($r('sys.symbol.plus')).fontSize(20)
 *     }.width(40).height(36).padding(0)
 *   }.height('100%').padding({ left: 4, right: 4 })
 * }
 *
 * // 5) 组合：页签在左、胶囊在右
 * Button 之外还需：import { GlassCapsule } from './GlassCapsule';
 * BlankHomePage({
 *   titleContent: (): void => {
 *     Row() {
 *       this.tabStrip()
 *       GlassCapsule({
 *         capsuleWidth: 128, capsuleHeight: 36,
 *         content: (): void => { this.capsuleActions(); }
 *       }).margin({ left: 8 })
 *     }
 *     .width('100%').height('100%').alignItems(VerticalAlign.Center)
 *   }
 * })
 * ───────────────────────────────────────────────────────────────
 */
@Component
export struct BlankHomePage {
  @Prop titleBarHeight: number = 56;
  scrollers: Scroller[] = [];
  @BuilderParam titleContent: () => void = this.emptyTitle;

  @Builder
  emptyTitle() {
  }

  build() {
    BlurredTitlePage({
      titleBarHeight: this.titleBarHeight,
      scrollers: this.scrollers,
      titleContent: (): void => {
        this.titleContent();
      },
      pageContent: (): void => {
        // 首页内容已全部删除
      }
    })
  }
}
