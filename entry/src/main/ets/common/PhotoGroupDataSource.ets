import { PhotoPreloader } from './PhotoPreloader';
import { PhotoGroup, TravelPhoto } from './TravelLibrary';
import { IDataSourcePrefetching } from '@kit.ArkUI';

/**
 * LazyForEach 数据源：按需加载照片分组数据。
 * 解决 ForEach 一次性挂载全量 ListItem 导致的卡顿和内存峰值。
 * 实现 IDataSourcePrefetching 支持动态预加载。
 */
export class PhotoGroupDataSource implements IDataSourcePrefetching {
  private groups: PhotoGroup[] = [];
  private firstVisible: number = 0;
  private prefetching: Map<PhotoGroup, Promise<void>> = new Map<PhotoGroup, Promise<void>>();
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
    this.cancelPrefetches();
    this.firstVisible = 0;
    this.groups = newGroups;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }

  leadingPhotos(limit: number): TravelPhoto[] {
    const photos: TravelPhoto[] = [];
    for (const group of this.groups) {
      for (const photo of group.photos) {
        photos.push(photo);
        if (photos.length >= limit) return photos;
      }
    }
    return photos;
  }

  setFirstVisible(index: number): void {
    this.firstVisible = index;
  }

  async prefetch(index: number): Promise<void> {
    const group = this.groups[index];
    if (group === undefined) return;
    const active = this.prefetching.get(group);
    if (active !== undefined) return active;
    // 向上滚动会先看到前一组的末尾，大组只预取靠近视口的部分。
    const limit: number = 24;
    const photos = index < this.firstVisible ? group.photos.slice(-limit).reverse() : group.photos;
    const task = PhotoPreloader.getInstance().preload(photos, limit, group);
    this.prefetching.set(group, task);
    await task;
    if (this.prefetching.get(group) === task) this.prefetching.delete(group);
  }

  cancel(index: number): void {
    const group = this.groups[index];
    if (group !== undefined && this.prefetching.delete(group)) {
      PhotoPreloader.getInstance().cancelGroup(group);
    }
  }

  cancelPrefetches(): void {
    for (const group of this.prefetching.keys()) {
      PhotoPreloader.getInstance().cancelGroup(group);
    }
    this.prefetching.clear();
  }
}
