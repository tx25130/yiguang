import { image } from '@kit.ImageKit';
import { TravelPhoto, photoLabel } from '../common/TravelLibrary';
import { KEY_PHOTO_LOADING_ANIMATION, DEFAULT_PHOTO_LOADING_ANIMATION } from '../common/PhotoLoadingAnimation';
import { PhotoPreloader } from '../common/PhotoPreloader';

const PHOTO_SELECTION_SIZE: number = 16;
const PHOTO_SELECTION_INSET: number = 5;
const SKELETON_SHIMMER_DURATION: number = 1200;

/**
 * @Reusable 照片卡片组件：支持组件复用，减少滚动时节点创建/销毁开销。
 * 适用于 LazyForEach 懒加载列表，快速滚动时从复用池取节点并更新数据。
 * 支持两种加载动画：占位图+LoadingProgress / 骨架屏。
 */
@Reusable
@Component
export struct PhotoCard {
  @Prop photo: TravelPhoto;
  @Prop positionInGroup: number = 0;
  @Prop isSelected: boolean = false;
  @Prop isMultiSelecting: boolean = false;
  @StorageLink(KEY_PHOTO_LOADING_ANIMATION) loadingAnimation: string = DEFAULT_PHOTO_LOADING_ANIMATION;
  @State private isLoading: boolean = true;
  @State private shimmerOpacity: number = 0.3;
  @State private cachedPixelMap: image.PixelMap | null = null;
  private shimmerStarted: boolean = false;
  onSelect: (photo: TravelPhoto) => void = () => {};

  /**
   * 从复用池取出时调用：更新所有 @Prop 和回调，避免重新创建节点。
   */
  aboutToReuse(params: Record<string, ESObject>): void {
    this.photo = params.photo as TravelPhoto;
    this.positionInGroup = params.positionInGroup as number;
    this.isSelected = params.isSelected as boolean;
    this.isMultiSelecting = params.isMultiSelecting as boolean;
    this.onSelect = params.onSelect as (photo: TravelPhoto) => void;
    // 尝试从缓存获取新照片的 PixelMap
    this.cachedPixelMap = PhotoPreloader.getInstance().getCached(this.photo.id);
    this.isLoading = !this.cachedPixelMap;
    // 不重置 shimmerStarted：复用节点上已启动的无限动画仍在运行，避免重复堆叠 animateTo；未启动过则由这里启动。
    this.startShimmer();
  }

  aboutToAppear(): void {
    // 尝试从预解码缓存获取 PixelMap
    this.cachedPixelMap = PhotoPreloader.getInstance().getCached(this.photo.id);
    if (this.cachedPixelMap) {
      // 缓存命中，0 延迟显示
      this.isLoading = false;
    }
    this.shimmerStarted = false;
    this.startShimmer();
  }

  private startShimmer(): void {
    // 仅骨架屏且在加载中启动一次，避免缓存命中仍跑无限动画或复用/onAppear 重复启动。
    if (this.loadingAnimation !== 'skeleton' || !this.isLoading || this.shimmerStarted) {
      return;
    }
    this.shimmerStarted = true;
    animateTo({
      duration: SKELETON_SHIMMER_DURATION,
      iterations: -1,
      curve: Curve.EaseInOut
    }, () => {
      this.shimmerOpacity = this.shimmerOpacity === 0.3 ? 0.6 : 0.3;
    });
  }

  @Builder
  placeholderLoading() {
    Stack({ alignContent: Alignment.Center }) {
      // 占位图背景（灰色）
      Rect()
        .width('100%')
        .height('100%')
        .fill($r('app.color.photo_placeholder_bg'))
        .borderRadius(8)
      
      // 加载指示器（旋转圆圈）
      LoadingProgress()
        .width(20)
        .height(20)
        .color($r('sys.color.icon_secondary'))
    }
    .width('100%')
    .aspectRatio(1)
  }

  @Builder
  skeletonLoading() {
    Stack() {
      // 骨架屏：灰色占位块 + 闪烁动画
      Rect()
        .width('100%')
        .height('100%')
        .fill($r('app.color.photo_skeleton_bg'))
        .borderRadius(8)
        .opacity(this.shimmerOpacity)
      
      // 骨架屏图标占位（图片图标）
      SymbolGlyph($r('sys.symbol.picture_fill'))
        .fontSize(32)
        .fontColor([$r('sys.color.icon_secondary')])
        .opacity(this.shimmerOpacity)
    }
    .width('100%')
    .aspectRatio(1)
    .alignContent(Alignment.Center)
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      // 真实图片（优先用缓存 PixelMap，否则用文件路径）
      Image(this.cachedPixelMap ?? ('file://' + this.photo.path))
        .width('100%')
        .aspectRatio(1)
        .objectFit(ImageFit.Cover)
        .borderRadius(8)
        .autoResize(true)
        .interpolation(ImageInterpolation.Medium)
        .alt(this.loadingAnimation === 'skeleton' ? 
          $r('app.color.photo_skeleton_bg') : 
          $r('app.color.photo_placeholder_bg'))
        .onComplete(() => {
          // 加载完成，隐藏加载动画覆盖层
          this.isLoading = false;
        })
        .onError(() => {
          // 加载失败，也隐藏加载动画（显示占位图）
          this.isLoading = false;
        })

      // 骨架屏模式的闪烁图标（覆盖在 Image 上）
      if (this.loadingAnimation === 'skeleton' && this.isLoading) {
        SymbolGlyph($r('sys.symbol.picture_fill'))
          .fontSize(32)
          .fontColor([$r('sys.color.icon_secondary')])
          .opacity(this.shimmerOpacity)
          .onAppear(() => {
            // 动画启动是幂等的（shimmerStarted 守卫），切到骨架屏档位时也能启动。
            this.startShimmer();
          })
      }

      // 占位图模式的 LoadingProgress（覆盖在 Image 上）
      if (this.loadingAnimation !== 'skeleton' && this.isLoading) {
        LoadingProgress()
          .width(20)
          .height(20)
          .color($r('sys.color.icon_secondary'))
      }

      // 选中态 Checkbox
      if (this.isMultiSelecting) {
        Checkbox()
          .shape(CheckBoxShape.CIRCLE)
          .select(this.isSelected)
          .unselectedColor($r('sys.color.icon_on_primary'))
          .width(PHOTO_SELECTION_SIZE)
          .height(PHOTO_SELECTION_SIZE)
          .borderRadius(PHOTO_SELECTION_SIZE / 2)
          .backgroundColor($r('sys.color.ohos_id_color_mask_light'))
          .margin({ right: PHOTO_SELECTION_INSET, bottom: PHOTO_SELECTION_INSET })
          .hitTestBehavior(HitTestMode.None)
          .accessibilityLevel('no')
          .accessibilityText($r('app.string.home_photo'))
      }
    }
    .width('100%')
    .accessibilityGroup(true)
    .accessibilityText(photoLabel(this.photo, this.positionInGroup))
    .accessibilitySelected(this.isMultiSelecting && this.isSelected)
    // 指针命中仍交给列表的滑选逻辑，焦点和辅助激活共用页面回调。
    .hitTestBehavior(HitTestMode.None)
    .focusable(true)
    .onClick(() => this.onSelect(this.photo))
  }
}