import { PhotoGroup } from './TravelLibrary';

export const PLACE_CITY_ROW_KIND_CITY: number = 0;
export const PLACE_CITY_ROW_KIND_FALLBACK: number = 1;

/** 地点一级城市列表行：普通城市行或底部的其他/未标注兜底行。 */
export class PlaceCityRow {
  kind: number;
  name: string;
  photoCount: number;

  constructor(kind: number, name: string, photoCount: number) {
    this.kind = kind;
    this.name = name;
    this.photoCount = photoCount;
  }
}

/** 地点一级城市列表 LazyForEach 数据源：搜索过滤后整体重载。 */
export class PlaceCityRowDataSource implements IDataSource {
  private rows: PlaceCityRow[] = [];
  private listeners: DataChangeListener[] = [];

  totalCount(): number {
    return this.rows.length;
  }

  getData(index: number): PlaceCityRow {
    return this.rows[index];
  }

  registerDataChangeListener(listener: DataChangeListener): void {
    if (this.listeners.indexOf(listener) < 0) {
      this.listeners.push(listener);
    }
  }

  unregisterDataChangeListener(listener: DataChangeListener): void {
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }

  setRows(rows: PlaceCityRow[]): void {
    this.rows = rows;
    this.listeners.forEach((listener: DataChangeListener): void => {
      listener.onDataReloaded();
    });
  }
}

/** 自定义导入目标分组的 LazyForEach 数据源：搜索过滤后整体重载。 */
export class CustomImportTargetDataSource implements IDataSource {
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
    const pos: number = this.listeners.indexOf(listener);
    if (pos >= 0) {
      this.listeners.splice(pos, 1);
    }
  }

  setGroups(groups: PhotoGroup[]): void {
    this.groups = groups;
    this.listeners.forEach((listener: DataChangeListener): void => {
      listener.onDataReloaded();
    });
  }
}
