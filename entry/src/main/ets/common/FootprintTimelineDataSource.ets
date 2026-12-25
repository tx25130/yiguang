import { TimeLetter } from './TimeLetter';

/**
 * 足迹时间轴 LazyForEach 数据源：按需加载全部已读抵达信件。
 */
export class FootprintTimelineDataSource implements IDataSource {
  private items: TimeLetter[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.items.length;
  }

  getData(index: number): TimeLetter {
    return this.items[index];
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

  /** 更新全部足迹并通知 LazyForEach 重载；无变化时避免多余刷新。 */
  notifyDataReload(items: TimeLetter[]): void {
    if (this.isSameItems(items)) {
      return;
    }
    this.items = items;
    this.listeners.forEach((listener: DataChangeListener) => {
      listener.onDataReloaded();
    });
  }

  private isSameItems(items: TimeLetter[]): boolean {
    if (items.length !== this.items.length) {
      return false;
    }
    for (let i = 0; i < items.length; i++) {
      const next = items[i];
      const prev = this.items[i];
      if (next.id !== prev.id || next.arriveAt !== prev.arriveAt || next.createdAt !== prev.createdAt ||
        next.title !== prev.title || next.content !== prev.content || next.moodId !== prev.moodId ||
        next.isFavorited !== prev.isFavorited || next.isRead !== prev.isRead ||
        next.status !== prev.status) {
        return false;
      }
    }
    return true;
  }
}
