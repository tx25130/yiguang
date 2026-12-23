import { PhotoGroup } from './TravelLibrary';
import { IDataSourcePrefetching } from '@kit.ArkUI';

/**
 * LazyForEach 数据源：按需加载照片分组数据。
 * 解决 ForEach 一次性挂载全量 ListItem 导致的卡顿和内存峰值。
 * 实现 IDataSourcePrefetching 支持动态预加载。
 */
export class PhotoGroupDataSource implements IDataSourcePrefetching {
  private groups: PhotoGroup[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.groups.length;
  }

  getData(index: number): PhotoGroup {
    return this.groups[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }

  /**
   * 更新分组数据并通知 LazyForEach 刷新。
   * @param newGroups 新的分组数组
   */
  notifyDataReload(newGroups: PhotoGroup[]): void {
    this.groups = newGroups;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }

  /**
   * 动态预加载：提前加载即将进入可视区的数据项。
   * 本地文件场景下，预加载图片数据以减少白块。
   * @param index 预取数据项索引值
   */
  prefetch(index: number): Promise<void> | void {
    // 本地文件场景：预加载图片数据（实际已由 Image 组件自动处理）
    // 此处可扩展为网络图片预加载、PixelMap 预解码等
    return Promise.resolve();
  }

  /**
   * 取消预加载：快速滚动时取消已滑出可视区的数据项预取。
   * @param index 取消预取数据项索引值
   */
  cancel?(index: number): Promise<void> | void {
    // 本地文件场景：无需取消（Image 组件自动管理）
    // 此处可扩展为取消网络请求、释放预解码内存等
    return Promise.resolve();
  }
}