/**
 * PhotoPreview — 全屏图片预览组件（点击展开 + 左右滑动切换 + 双指缩放 + 一镜到底飞入飞回）。
 *
 * 参考来源：purapily（com.pura.pili，v2.7.5，GPL-3.0-only，https://github.com/PuraPily）
 *   原文件：entry/src/main/ets/components/FullImagePreview.ets
 * 本工程按其思路裁剪适配：本地文件图片（无网络缩略图/原图分级）、去掉长按保存分享/minimap/页码滚轮，
 * 保留「未缩放=Swiper 左右滑动 + 单击关闭；缩放中=Pan 平移 + 单击关闭」与飞入飞回一镜到底。
 * 许可义务：本工程同以 GPL-3.0 开源，保留此出处声明。
 */
import { curves } from '@kit.ArkUI';
import { TravelPhoto } from '../common/TravelLibrary';
import { KEY_PREVIEW_SESSION } from '../common/PreviewSession';
import { previewSlideTransition } from '../common/HeroSwitchAnimation';
import {
  DEFAULT_PREVIEW_BACKDROP, KEY_PREVIEW_BACKDROP, PREVIEW_BACKDROP_BLUR,
  PREVIEW_BACKDROP_PAGE, normalizePreviewBackdropKey
} from '../common/PreviewBackdrop';

// 模糊遮罩：系统通用属性 backdropBlur 对背后首页做高斯模糊，再叠半透明主题底色。
const BLUR_BACKDROP_RADIUS: number = 20;

/** 预览打开时由 HomePage 传入的起点矩形（被点缩略图相对窗口的 vp 坐标与尺寸）。 */
export interface PhotoPreviewOrigin {
  x: number;
  y: number;
  w: number;
  h: number;
}

@Component
export struct PhotoPreview {
  /** 是否显示（@Prop 只读：bindContentCover 由父组件 HomePage 持有，本组件纯展示）。@Watch 叠加在状态变量上：isShow 变化时回调重置/收起。 */
  @Prop @Watch('onShowChange') isShow: boolean = false;
  /** 预览图片列表（本地文件路径）。 */
  @Prop photos: TravelPhoto[] = [];
  /** 打开时初始显示第几张（0 起）。 */
  @Prop initialIndex: number = 0;
  /** 一镜到底起点矩形（被点缩略图窗口坐标；全 0 退化为 0.6 中心缩放）。@Prop 值传递：打开瞬间父组件已先赋值。 */
  @Prop origin: PhotoPreviewOrigin;
  /** 预览关闭回调（父组件清理状态）。 */
  onPreviewDisappear?: () => void;

  @State private previewIndex: number = 0;
  /** 切图方向：1 下一张（右侧滑入），-1 上一张（左侧滑入）。 */
  @State private previewSlideDirection: number = 1;
  /** 图片预览背景方式（设置 → 首页 → 图片预览背景，3 档）。 */
  @StorageLink(KEY_PREVIEW_BACKDROP) previewBackdropKey: string = DEFAULT_PREVIEW_BACKDROP;
  /** 图片缩放倍数（1.0=原始，8.0=最大）。 */
  @State private zoomScale: number = 1.0;
  private zoomScaleStart: number = 1.0;
  /** 图片平移偏移量（缩放后拖动用）。 */
  @State private offsetX: number = 0;
  @State private offsetY: number = 0;
  /** 首/尾图继续向外滑动时的边界抵抗位移（松手后弹簧回位）。 */
  @State private edgeOffsetX: number = 0;
  private panStartX: number = 0;
  private panStartY: number = 0;
  private pinching: boolean = false;
  private rebasePan: boolean = false;
  private pinchAnchorX: number = 0;
  private pinchAnchorY: number = 0;
  /** 预览区域实际尺寸（计算拖动边界与飞入起点用）。 */
  @State private viewWidth: number = 360;
  @State private viewHeight: number = 780;
  /** 一镜到底：飞入/飞回偏移与缩放。 */
  @State private flyOffsetX: number = 0;
  @State private flyOffsetY: number = 0;
  @State private flyScale: number = 1.0;
  @State private flyInStarted: boolean = false;
  @State private failedPhotoId: string = '';
  @State private previewImgLoaded: boolean = false;
  private readonly swiperController: SwiperController = new SwiperController();
  // onTouch 切图/关闭会话状态：Swiper 内建横滑在 bindContentCover 内收不到注入手势（实机诊断 onChange 零触发），
  // 与首页滑动多选同因，故用可达的 onTouch 事件流自行切图（Down 记起点/Move 超阈值锁横向/Up 轻点关闭）。
  private previewStartX: number = 0;
  private previewStartY: number = 0;
  private previewSwipeLocked: boolean = false;
  private previewSwiping: boolean = false;
  private showIndexTimer: number = -1;
  private flyInTimer: number = -1;

  /** 首次创建时同步初始索引：bindContentCover 内容可能在打开瞬间才构建，此时 isShow 初值不会触发 @Watch，
   *  若不同步则 previewIndex 恒为 0，导致点任意图片都展开第一张。 */
  aboutToAppear(): void {
    this.previewIndex = this.initialIndex;
  }

  aboutToDisappear(): void {
    this.clearPendingTimers();
  }

  private clearPendingTimers(): void {
    if (this.showIndexTimer !== -1) {
      clearTimeout(this.showIndexTimer);
      this.showIndexTimer = -1;
    }
    if (this.flyInTimer !== -1) {
      clearTimeout(this.flyInTimer);
      this.flyInTimer = -1;
    }
  }

  private backdropMode(): string {
    return normalizePreviewBackdropKey(this.previewBackdropKey);
  }

  /** 打开时重置状态（由 @Link @Watch 在 isShow 变化时调用）。 */
  onShowChange(_propName: string): void {
    if (this.isShow) {
      // 预览打开：递增会话标记（Index 在预览期间忽略 avoid area 事件）。
      // 不切换窗口布局/系统栏：预览为纯透明浮层，改动窗口布局会让透过来的首页重排、看起来「布局乱」。
      const prevSession: number = AppStorage.get<number>(KEY_PREVIEW_SESSION) ?? 0;
      AppStorage.setOrCreate(KEY_PREVIEW_SESSION, prevSession + 1);
      this.previewIndex = this.initialIndex;
      this.previewSlideDirection = 1;
      this.resetPose();
      this.flyInStarted = false;
      this.previewImgLoaded = false;
      this.failedPhotoId = '';
      this.clearPendingTimers();
      this.showIndexTimer = setTimeout(() => {
        this.showIndexTimer = -1;
        if (this.isShow) {
          this.swiperController.changeIndex(this.initialIndex, false);
        }
      }, 0);
    } else {
      // 预览关闭：复位会话标记（Index @Watch 触发延迟重读修正 navigationIndicatorHeight）。
      this.clearPendingTimers();
      AppStorage.setOrCreate(KEY_PREVIEW_SESSION, 0);
      this.flyInStarted = false;
      // 收起：图片从全屏飞回缩略图矩形起点（配合 contentCover 淡出）。
      const o: number[] = this.calcFlyOrigin();
      animateTo({ curve: curves.interpolatingSpring(0, 1, 228, 22) }, () => {
        this.flyOffsetX = o[0];
        this.flyOffsetY = o[1];
        this.flyScale = o[2];
      });
      this.onPreviewDisappear?.();
    }
  }

  /** 图片解码完成（可显示）后：隐藏加载指示器、从缩略图矩形起点飞入全屏；防重复触发。 */
  private playFlyIn(): void {
    if (this.flyInStarted) return;
    this.flyInStarted = true;
    this.previewImgLoaded = true;
    const o: number[] = this.calcFlyOrigin();
    this.flyOffsetX = o[0];
    this.flyOffsetY = o[1];
    this.flyScale = o[2];
    animateTo({ curve: curves.interpolatingSpring(0, 1, 228, 22) }, () => {
      this.flyOffsetX = 0;
      this.flyOffsetY = 0;
      this.flyScale = 1.0;
    });
  }

  /** 计算图片起点（缩略图矩形中心→全屏中心偏移 + 尺寸缩放）；返回 [offX, offY, scale]。 */
  private calcFlyOrigin(): number[] {
    const vw: number = this.viewWidth - 32;
    const vh: number = this.viewHeight - 32;
    let offX: number = 0;
    let offY: number = 0;
    let scale: number = 0.6;
    if (this.origin.w > 0 && this.origin.h > 0) {
      scale = Math.min(this.origin.w / vw, this.origin.h / vh);
      offX = (this.origin.x + this.origin.w / 2) - this.viewWidth / 2;
      offY = (this.origin.y + this.origin.h / 2) - this.viewHeight / 2;
    }
    return [offX, offY, scale];
  }

  private resetPose(): void {
    this.pinching = false;
    this.zoomScale = 1;
    this.offsetX = 0;
    this.offsetY = 0;
    this.edgeOffsetX = 0;
  }

  /** 首图向右滑 / 末图向左滑时视为边界过度滑动。 */
  private isBoundaryDrag(dx: number): boolean {
    if (dx === 0) return false;
    if (dx > 0) return this.previewIndex <= 0;
    return this.previewIndex >= this.photos.length - 1;
  }

  /** 边界跟随阻尼：位移越大越拉不动，最多约 48vp。 */
  private boundaryResist(dx: number): number {
    const maxOffset: number = 48;
    const absDx: number = Math.abs(dx);
    const damped: number = maxOffset * (1 - 1 / (absDx * 0.015 + 1));
    return dx > 0 ? damped : -damped;
  }

  private springBackEdge(): void {
    if (this.edgeOffsetX === 0) return;
    animateTo({ curve: curves.interpolatingSpring(0, 1, 228, 22) }, () => {
      this.edgeOffsetX = 0;
    });
  }

  /** 顶层触摸捕获：未缩放时水平滑动切图、轻点关闭；缩放中交给 Pinch/Pan 手势。
   *  Swiper 内建横滑在 bindContentCover 内收不到注入手势（实机诊断 onChange 零触发），故用 onTouch 事件流。 */
  private onPreviewTouch(event: TouchEvent): void {
    if (this.zoomScale > 1.0) {
      return;
    }
    const touch: TouchObject | undefined = event.touches[0] ?? event.changedTouches[0];
    if (touch === undefined) {
      return;
    }
    const x: number = touch.windowX;
    const y: number = touch.windowY;
    if (event.type === TouchType.Down) {
      this.previewStartX = x;
      this.previewStartY = y;
      this.previewSwipeLocked = false;
      this.previewSwiping = false;
      this.edgeOffsetX = 0;
      return;
    }
    if (event.type === TouchType.Move) {
      if (!this.previewSwipeLocked) {
        // 横向位移超过阈值才判定为滑动（与首页 SLIDE_SELECT_THRESHOLD 同值）。
        if (Math.abs(x - this.previewStartX) > 12 && Math.abs(x - this.previewStartX) > Math.abs(y - this.previewStartY)) {
          this.previewSwipeLocked = true;
          this.previewSwiping = true;
        }
      }
      if (this.previewSwipeLocked) {
        const dx: number = x - this.previewStartX;
        // 滑动过程中先更新方向，让当前图片的退场转场也在松手切图前同步到正确方向，
        // 避免首次反向切图时旧图仍按上一次方向退场而出现左右滑入不一致。
        if (dx !== 0) {
          const direction: number = dx > 0 ? -1 : 1;
          if (this.previewSlideDirection !== direction) {
            this.previewSlideDirection = direction;
          }
        }
        this.edgeOffsetX = this.isBoundaryDrag(dx) ? this.boundaryResist(dx) : 0;
      }
      return;
    }
    if (event.type === TouchType.Up || event.type === TouchType.Cancel) {
      const dx: number = x - this.previewStartX;
      if (this.previewSwiping) {
        // 水平滑动切图：右滑上一张、左滑下一张（边界不循环）；首尾越界给出阻尼回弹反馈。
        if (this.isBoundaryDrag(dx)) {
          this.springBackEdge();
        } else if (Math.abs(dx) > 30) {
          const next: number = dx > 0 ? this.previewIndex - 1 : this.previewIndex + 1;
          if (next >= 0 && next < this.photos.length) {
            this.previewSlideDirection = dx > 0 ? -1 : 1;
            this.previewIndex = next;
            this.resetPose();
            if (!this.previewImgLoaded) this.playFlyIn();
          }
        }
      } else if (event.type === TouchType.Up) {
        // 未达滑动阈值视为轻点：关闭预览。
        this.onPreviewTap();
      }
      this.previewSwiping = false;
      this.previewSwipeLocked = false;
    }
  }

  /** 轻点关闭：经回调通知父组件翻 isShow（bindContentCover 由父组件持有）。 */
  private onPreviewTap(): void {
    this.onPreviewDisappear?.();
  }

  /** 图片 Contain 在带 16vp 内边距的视口里；只有实际画面超出屏幕才可移动，黑边不算。 */
  private fittedWidth(): number {
    const w: number = Math.max(1, this.viewWidth - 32);
    return w;
  }

  private fittedHeight(): number {
    return Math.max(1, this.viewHeight - 32);
  }

  private clampPan(x: number, y: number): void {
    const maxX: number = Math.max(0, (this.fittedWidth() * this.zoomScale - this.viewWidth) / 2);
    const maxY: number = Math.max(0, (this.fittedHeight() * this.zoomScale - this.viewHeight) / 2);
    this.offsetX = maxX === 0 ? 0 : Math.max(-maxX, Math.min(maxX, x));
    this.offsetY = maxY === 0 ? 0 : Math.max(-maxY, Math.min(maxY, y));
  }

  private beginPinch(event: PinchGestureEvent): void {
    this.pinching = true;
    this.rebasePan = true;
    this.zoomScaleStart = this.zoomScale;
    this.pinchAnchorX = (event.pinchCenterX - this.viewWidth / 2 - this.offsetX) / this.zoomScale;
    this.pinchAnchorY = (event.pinchCenterY - this.viewHeight / 2 - this.offsetY) / this.zoomScale;
  }

  private updatePinch(event: PinchGestureEvent): void {
    if (!this.pinching) return;
    this.zoomScale = Math.min(8, Math.max(1, this.zoomScaleStart * event.scale));
    this.clampPan(event.pinchCenterX - this.viewWidth / 2 - this.pinchAnchorX * this.zoomScale,
      event.pinchCenterY - this.viewHeight / 2 - this.pinchAnchorY * this.zoomScale);
  }

  private finishPinch(): void {
    this.pinching = false;
    if (this.zoomScale <= 1.05) this.resetPose();
  }

  /** 当前页图片：始终加载原图文件（200×200 预解码缩略图仅用于首页网格，避免全屏预览被放大变糊）。 */
  @Builder
  imageLayer(photo: TravelPhoto, index: number) {
    Image('file://' + photo.path)
      .id('photo-preview-img-' + index)
      .width('100%')
      .height('100%')
      .objectFit(ImageFit.Contain)
      .padding(16)
      .draggable(false)
      .onError(() => {
        if (this.isShow && this.photos[this.previewIndex]?.id === photo.id) {
          this.failedPhotoId = photo.id;
          this.previewImgLoaded = true;
        }
      })
      .onComplete(() => {
        if (this.photos[this.previewIndex]?.id === photo.id) this.failedPhotoId = '';
        if (this.flyInTimer !== -1) {
          clearTimeout(this.flyInTimer);
        }
        this.flyInTimer = setTimeout(() => {
          this.flyInTimer = -1;
          if (this.isShow && index === this.previewIndex) {
            this.playFlyIn();
          }
        }, 0);
      })
  }

  /** 图片预览背景层：3 档由设置切换（页面底色 / 模糊 / 无遮罩）。 */
  @Builder
  backdropLayer() {
    if (this.backdropMode() === PREVIEW_BACKDROP_PAGE) {
      Column()
        .width('100%')
        .height('100%')
        .margin({ top: -200, bottom: -200 })
        .backgroundColor($r('app.color.floating_page_bg'))
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .hitTestBehavior(HitTestMode.None)
    } else if (this.backdropMode() === PREVIEW_BACKDROP_BLUR) {
      Column()
        .width('100%')
        .height('100%')
        .margin({ top: -200, bottom: -200 })
        .backgroundColor($r('app.color.preview_backdrop_blur'))
        .backdropBlur(BLUR_BACKDROP_RADIUS)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  previewBuilder() {
    Stack() {
      this.backdropLayer()

      // 图片解码期间显示加载指示器（避免空白像卡住）。
      if (!this.previewImgLoaded) {
        LoadingProgress()
          .width(36)
          .height(36)
          .color($r('app.color.on_accent'))
          .align(Alignment.Center)
      }

      // 图片层常驻 Swiper：未缩放时左右滑动切图，缩放中禁止滑动（disableSwipe）。
      // 照发现页 heroCard 同款模式：ForEach 只渲染当前索引的单个节点（key 含索引，切图即重建节点），
      // 图片节点挂 heroSwitchTransition——滑动切图动画走项目「图片切换动画」5 档（设置可调，与发现页/写信页同源）。
      Swiper(this.swiperController) {
        ForEach([this.photos[this.previewIndex]], (photo: TravelPhoto | undefined) => {
          if (photo !== undefined) {
            Stack() {
              this.imageLayer(photo, this.previewIndex)
            }
            .width('100%').height('100%')
            .scale({ x: this.zoomScale * this.flyScale, y: this.zoomScale * this.flyScale })
            .offset({ x: this.offsetX + this.flyOffsetX + this.edgeOffsetX, y: this.offsetY + this.flyOffsetY })
            // 图片层不挂手势：切图/关闭/缩放统一由顶层 onTouch 捕获层处理（Swiper 内建横滑与图片层手势
            // 在 bindContentCover 内均收不到/争抢注入手势，实机诊断 onChange 零触发、左滑变关闭）。
            // 首页展开图片统一按切换方向左右滑动滑入。
            .transition(previewSlideTransition(this.previewSlideDirection,
              this.viewWidth > 0 ? this.viewWidth : 360))
          }
        }, (photo: TravelPhoto | undefined): string => (this.previewIndex).toString() + ':' + (photo?.id ?? 'none'))
      }
      .index(this.previewIndex)
      .cachedCount(1)
      .disableSwipe(this.zoomScale > 1)
      .onChange((index: number | string) => {
        if (!this.isShow || this.zoomScale > 1) return;
        const i: number = typeof index === 'number' ? index : Number(index);
        if (i < 0 || i >= this.photos.length || i === this.previewIndex) return;
        this.previewSlideDirection = i > this.previewIndex ? 1 : -1;
        this.previewIndex = i;
        this.resetPose();
        if (!this.previewImgLoaded) this.playFlyIn();
      })
      .indicator(false)
      .width('100%')
      .height('100%')

      if (this.failedPhotoId !== '' && this.failedPhotoId === this.photos[this.previewIndex]?.id) {
        Text($r('app.string.photo_unavailable'))
          .fontColor($r('app.color.floating_card_text'))
          .padding(16)
          .backgroundColor($r('app.color.floating_card_bg'))
          .borderRadius(16)
      }

      // 顶层触摸捕获层：onTouch 事件流自行处理切图/关闭/缩放（bindContentCover 内 Swiper 内建横滑
      // 与手势识别均收不到注入手势，实机诊断确认；onTouch 流可达已在首页滑动多选证实）。
      // 未缩放：水平滑动切图、轻点关闭；缩放中：双指缩放、单指平移。
      Stack().width('100%').height('100%')
        .onTouch((event: TouchEvent): void => this.onPreviewTouch(event))
        .priorityGesture(
          GestureGroup(GestureMode.Exclusive,
            // 双指缩放常驻（两态都挂；缩放中叠加单指平移）。
            PinchGesture({ fingers: 2 })
              .onActionStart((event: PinchGestureEvent) => { this.beginPinch(event); })
              .onActionUpdate((event: PinchGestureEvent) => { this.updatePinch(event); })
              .onActionEnd(() => { this.finishPinch(); })
              .onActionCancel(() => { this.finishPinch(); }),
            // 缩放态单指平移（未缩放时水平滑由 onTouch 切图，不挂 Pan 避免争抢）。
            this.zoomScale > 1.0
              ? PanGesture({ fingers: 1, distance: 1 })
                .onActionStart(() => {
                  this.rebasePan = this.pinching;
                  this.panStartX = this.offsetX;
                  this.panStartY = this.offsetY;
                })
                .onActionUpdate((event: GestureEvent) => {
                  if (this.pinching) return;
                  if (this.rebasePan) {
                    this.panStartX = this.offsetX - event.offsetX;
                    this.panStartY = this.offsetY - event.offsetY;
                    this.rebasePan = false;
                  }
                  this.clampPan(this.panStartX + event.offsetX, this.panStartY + event.offsetY);
                })
              : TapGesture({ count: 1 }).onAction(() => { this.onPreviewTap(); })
          )
        )

      // 页码指示器已按要求移除（原顶部居中 n/N 计数）。
    }
    .width('100%')
    .height('100%')
    // 全屏覆盖层配方（照 MinePage letterScreen / PROJECT_MAP §4A）：滚动面自身 expandSafeArea 扩进
    // 状态栏与手势区，深色底才铺满整屏（否则内容被裁在安全区内、状态栏/底栏透出）。
    // 注意：bindContentCover 的 ModalPage 容器本身裁切在安全区，子节点 expandSafeArea 无法突破容器；
    // 此处扩展的是内容面，容器层级由系统决定（与 letterScreen 同机制）。
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
    .onAreaChange((_oldValue: Area, newValue: Area) => {
      const w: number = Number(newValue.width);
      const h: number = Number(newValue.height);
      if (!(w > 0 && h > 0)) return;
      this.viewWidth = w;
      this.viewHeight = h;
      this.clampPan(this.offsetX, this.offsetY);
    })
  }

  build() {
    // 直接渲染全屏预览内容：本组件由 HomePage 的 bindContentCover 承载（$$ 双向绑定在父组件侧合法），
    // 故 build 即预览 UI 本身，不再是零尺寸占位。
    this.previewBuilder()
  }
}