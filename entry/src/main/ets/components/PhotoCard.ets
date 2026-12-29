import { image } from '@kit.ImageKit';
import { TravelPhoto, photoLabel } from '../common/TravelLibrary';
import { PhotoPreloader } from '../common/PhotoPreloader';

const PHOTO_SELECTION_SIZE: number = 16;
const PHOTO_SELECTION_INSET: number = 5;

/**
 * @Reusable 照片卡片组件：支持组件复用，减少滚动时节点创建/销毁开销。
 * 适用于 LazyForEach 懒加载列表，快速滚动时从复用池取节点并更新数据。
 */
@Reusable
@Component
export struct PhotoCard {
  @Prop photo: TravelPhoto;
  @Prop geometryId: string = '';
  @Prop positionInGroup: number = 0;
  @Prop isSelected: boolean = false;
  @Prop isMultiSelecting: boolean = false;
  @State private isLoading: boolean = true;
  @State private cachedPixelMap: image.PixelMap | null = null;
  onSelect: (photo: TravelPhoto) => void = () => {};

  /**
   * 从复用池取出时调用：更新所有 @Prop 和回调，避免重新创建节点。
   */
  aboutToReuse(params: Record<string, ESObject>): void {
    this.photo = params.photo as TravelPhoto;
    this.geometryId = params.geometryId as string;
    this.positionInGroup = params.positionInGroup as number;
    this.isSelected = params.isSelected as boolean;
    this.isMultiSelecting = params.isMultiSelecting as boolean;
    this.onSelect = params.onSelect as (photo: TravelPhoto) => void;
    // 尝试从缓存获取新照片的 PixelMap
    this.cachedPixelMap = PhotoPreloader.getInstance().getCached(this.photo.id);
    this.isLoading = !this.cachedPixelMap;
  }

  aboutToAppear(): void {
    // 尝试从预解码缓存获取 PixelMap
    this.cachedPixelMap = PhotoPreloader.getInstance().getCached(this.photo.id);
    if (this.cachedPixelMap) {
      // 缓存命中，0 延迟显示
      this.isLoading = false;
    }
  }

  build() {
    Stack({ alignContent: Alignment.BottomEnd }) {
      // 真实图片（优先用缓存 PixelMap，否则用文件路径）
      Image(this.cachedPixelMap ?? ('file://' + this.photo.path))
        // 只有已经解码的缩略图同步显示。文件路径仍由 Image 异步加载。
        .syncLoad(this.cachedPixelMap !== null)
        .width('100%')
        .aspectRatio(1)
        .objectFit(ImageFit.Cover)
        .borderRadius(8)
        .geometryTransition(this.geometryId, { follow: true })
        // 原图异步解码时缩略图仍要承托画面，避免它先淡出而露出后面的网格。
        .transition(this.geometryId ? TransitionEffect.opacity(0.99) : TransitionEffect.IDENTITY)
        .autoResize(true)
        .interpolation(ImageInterpolation.Medium)
        .alt($r('app.color.photo_placeholder_bg'))
        .onComplete(() => {
          // 加载完成，隐藏加载占位
          this.isLoading = false;
        })
        .onError(() => {
          // 加载失败，也隐藏加载占位（显示占位图）
          this.isLoading = false;
        })

      // 占位图 + 加载指示器（覆盖在 Image 上）
      if (this.isLoading) {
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
