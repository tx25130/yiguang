/**
 * PhotoPreview — 全屏图片预览组件（点击展开 + 左右滑动切换 + 双指缩放 + 一镜到底飞入飞回）。
 *
 * 参考来源：purapily（com.pura.pili，v2.7.5，GPL-3.0-only，https://github.com/PuraPily）
 *   原文件：entry/src/main/ets/components/FullImagePreview.ets
 * 本工程按其思路裁剪适配：本地文件图片（无网络缩略图/原图分级）、去掉长按保存分享/minimap/页码滚轮，
 * 保留滑动切图、缩放与平移。首页展开和收回采用 ArkUI 官方 shareTransition/template7。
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

@Component
export struct PhotoPreview {
  @Prop isShow: boolean = false;
  /** 预览图片列表（本地文件路径）。 */
  @Prop photos: TravelPhoto[] = [];
  /** 打开时初始显示第几张（0 起）。 */
  @Prop initialIndex: number = 0;
  @Prop geometryId: string = '';
  /** 首页提供原图宽高比，信件影像库没有关联缩略图，使用默认的居中缩放。 */
  @Prop initialRatio: number = 0;
  @State private photoRatio: number = 0;
  /** 首页回传当前照片序号，信件附图没有网格起点。 */
  onIndexChange?: (index: number) => void;
  onImageReady?: () => void;
  /** 轻点回调：首页可反转当前方向，信件预览直接关闭。 */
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
  /** 预览区域实际尺寸（计算拖动边界用）。 */
  @State private viewWidth: number = 360;
  @State private viewHeight: number = 780;
  // 信件从「影像库」按钮进入，沿用原来的居中缩放。
  @State private entranceScale: number = 1;
  @State private failedPhotoId: string = '';
  @State private previewImgLoaded: boolean = false;
  private readonly swiperController: SwiperController = new SwiperController();
  // onTouch 切图/关闭会话状态：Swiper 内建横滑在 bindContentCover 内收不到注入手势（实机诊断 onChange 零触发），
  // 与首页滑动多选同因，故用可达的 onTouch 事件流自行切图（Down 记起点/Move 超阈值锁横向/Up 轻点关闭）。
  private previewStartX: number = 0;
  private previewStartY: number = 0;
  private previewSwipeLocked: boolean = false;
  private previewSwiping: boolean = false;
  private tapPending: boolean = false;

  aboutToAppear(): void {
    this.photoRatio = this.initialRatio;
    this.previewIndex = this.initialIndex;
    if (this.initialRatio === 0) this.entranceScale = 0.6;
    const session: number = AppStorage.get<number>(KEY_PREVIEW_SESSION) ?? 0;
    AppStorage.setOrCreate(KEY_PREVIEW_SESSION, session + 1);
  }

  aboutToDisappear(): void {
    AppStorage.setOrCreate(KEY_PREVIEW_SESSION, 0);
  }

  private backdropMode(): string {
    return normalizePreviewBackdropKey(this.previewBackdropKey);
  }

  private changePhoto(index: number): void {
    if (!this.isShow || this.zoomScale > 1 || !Number.isInteger(index) || index < 0 || index >= this.photos.length ||
      index === this.previewIndex) return;
    this.previewSlideDirection = index > this.previewIndex ? 1 : -1;
    this.previewIndex = index;
    this.photoRatio = 0;
    this.onIndexChange?.(index);
    this.resetPose();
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
    this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 228, 22) }, () => {
      this.edgeOffsetX = 0;
    });
  }

  /** 顶层触摸捕获：未缩放时水平滑动切图、轻点关闭；缩放中交给 Pinch/Pan 手势。
   *  Swiper 内建横滑在 bindContentCover 内收不到注入手势（实机诊断 onChange 零触发），故用 onTouch 事件流。 */
  private onPreviewTouch(event: TouchEvent): void {
    if (event.type === TouchType.Cancel || event.touches.length > 1 || this.pinching || this.zoomScale > 1.0) {
      this.tapPending = false;
      this.previewSwiping = false;
      this.previewSwipeLocked = false;
      this.springBackEdge();
      return;
    }
    const touch: TouchObject | undefined = event.touches[0] ?? event.changedTouches[0];
    if (touch === undefined) {
      return;
    }
    const x: number = touch.windowX;
    const y: number = touch.windowY;
    if (event.type === TouchType.Down) {
      this.tapPending = true;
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
          this.tapPending = false;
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
    if (event.type === TouchType.Up) {
      const dx: number = x - this.previewStartX;
      if (this.previewSwiping) {
        // 水平滑动切图：右滑上一张、左滑下一张（边界不循环）；首尾越界给出阻尼回弹反馈。
        if (this.isBoundaryDrag(dx)) {
          this.springBackEdge();
        } else if (Math.abs(dx) > 30) {
          const next: number = dx > 0 ? this.previewIndex - 1 : this.previewIndex + 1;
          this.changePhoto(next);
        }
      } else {
        // 未达滑动阈值视为轻点，由父页面决定转场方向。
        this.onPreviewTap();
      }
      this.tapPending = false;
      this.previewSwiping = false;
      this.previewSwipeLocked = false;
    }
  }

  /** onTouch 和 TapGesture 可能同时回报一次轻点，反向切换只消费一次。 */
  private onPreviewTap(): void {
    if (!this.tapPending) return;
    this.tapPending = false;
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
    // 官方 shareTransition/template6：if 分支的首节点直接声明稳定 id，便于中断时复用。
    // 信件预览没有共享转场，图片随整个覆盖层淡出。
    if (this.isShow || this.initialRatio === 0) {
      Image('file://' + photo.path)
        .id('photo-preview-img-' + index)
        .geometryTransition(this.geometryId)
        .transition(this.geometryId ? TransitionEffect.opacity(0.99) : TransitionEffect.IDENTITY)
        .width('100%')
        .height(this.photoRatio > 0 ? undefined : '100%')
        .aspectRatio(this.photoRatio > 0 ? this.photoRatio : undefined)
        .constraintSize({ maxHeight: '100%' })
        .objectFit(this.geometryId ? ImageFit.Cover : ImageFit.Contain)
        .draggable(false)
        .onError(() => {
          if (this.isShow && this.photos[this.previewIndex]?.id === photo.id) {
            this.failedPhotoId = photo.id;
            this.previewImgLoaded = true;
          }
        })
        .onComplete((event) => {
          if (!this.isShow || this.photos[this.previewIndex]?.id !== photo.id) return;
          if (this.initialRatio > 0 && event && event.width > 0 && event.height > 0) {
            this.photoRatio = event.width / event.height;
          }
          // loadingStatus 0 仅表示读到数据，1 才能接替缩略图。
          if (event?.loadingStatus === 1) this.onImageReady?.();
          this.failedPhotoId = '';
          this.previewImgLoaded = true;
          if (this.entranceScale !== 1) {
            this.getUIContext().animateTo({ curve: curves.interpolatingSpring(0, 1, 228, 22) }, () => {
              this.entranceScale = 1;
            });
          }
        })
    }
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
        .transition(this.initialRatio > 0 ? TransitionEffect.OPACITY : TransitionEffect.IDENTITY)
        .hitTestBehavior(HitTestMode.None)
    } else if (this.backdropMode() === PREVIEW_BACKDROP_BLUR) {
      Column()
        .width('100%')
        .height('100%')
        .margin({ top: -200, bottom: -200 })
        .backgroundColor($r('app.color.preview_backdrop_blur'))
        .backdropBlur(BLUR_BACKDROP_RADIUS)
        .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP, SafeAreaEdge.BOTTOM])
        .transition(this.initialRatio > 0 ? TransitionEffect.OPACITY : TransitionEffect.IDENTITY)
        .hitTestBehavior(HitTestMode.None)
    }
  }

  @Builder
  previewBuilder() {
    Stack() {
      if (this.isShow || this.initialRatio === 0) {
        this.backdropLayer()
      }

      // 图片解码期间显示加载指示器（避免空白像卡住）。
      if (this.isShow && !this.previewImgLoaded && !this.geometryId) {
        LoadingProgress()
          .width(36)
          .height(36)
          .color($r('app.color.on_accent'))
          .align(Alignment.Center)
      }

      // 左右切图仍用原有滑动转场。共享元素进出时避免父节点再从屏幕边缘滑入。
      Swiper(this.swiperController) {
        ForEach([this.photos[this.previewIndex]], (photo: TravelPhoto | undefined) => {
          if (photo !== undefined) {
            Stack() {
              this.imageLayer(photo, this.previewIndex)
            }
            .width('100%').height('100%')
            .padding(16)
            .scale({ x: this.zoomScale * this.entranceScale, y: this.zoomScale * this.entranceScale })
            .offset({ x: this.offsetX + this.edgeOffsetX, y: this.offsetY })
            .transition(this.geometryId ? TransitionEffect.opacity(0.99) :
              previewSlideTransition(this.previewSlideDirection, this.viewWidth))
          }
        }, (photo: TravelPhoto | undefined): string => (this.previewIndex).toString() + ':' + (photo?.id ?? 'none'))
      }
      .index(this.previewIndex)
      .cachedCount(1)
      .clip(false)
      .disableSwipe(this.zoomScale > 1)
      .onChange((index: number | string) => {
        this.changePhoto(typeof index === 'number' ? index : Number(index));
      })
      .indicator(false)
      .width('100%')
      .height('100%')

      if (this.isShow && this.failedPhotoId !== '' && this.failedPhotoId === this.photos[this.previewIndex]?.id) {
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
    .transition(this.initialRatio > 0 ? TransitionEffect.opacity(0.99) : TransitionEffect.IDENTITY)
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
