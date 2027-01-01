import { PHOTO_DIM_THEME, PhotoGroup, TravelPhoto } from './TravelLibrary';
import { CHINA_REGION_LINES } from './ChinaRegions';

/**
 * 首页「主题」页签的分组规则。
 *
 * 设计要点：
 * 1. 「分组依据」(ThemeBasis) 与「该依据下的分组标签」分开：依据负责把照片解析成若干标签，
 *    标签只描述分组名，不感知 UI；新增依据时往 THEME_BASES 追加一项，并在 UI 补对应标题资源。
 * 2. 一张照片在一个依据下可以命中多个标签；不同依据之间也互不排斥，因此同一张照片会
 *    同时出现在多个依据的分组中。
 * 3. 每个依据内没有命中任何标签的照片不生成分组、不在主题页显示。
 *
 * 依据与判定来源：
 * - trip（行程）：拍摄日期 + EXIF GPS。按时间排序，相邻照片间隔 > 2 天或距离 > 300km
 *   视为新行程段；标签为「起止日期 · 城市」。仅单日的行程段不生成标签，归入「未分组」。
 * - city（城市/景点）：景点命中归属主题页：按各景点自己的半径命中「城市·景点」；
 *   非景点地点命中归属地点页（区县边界标签），主题城市/景点依据不生成城市级分组；台湾地区沿用城市兜底表。
 *   行程主导地点仍取城市级标签（景点用「城市·景点」，非景点只用城市名）。
 * - holiday（节假日/节气）：内置 2024-2030 农历节日假期表（春节 8 天、端午/中秋 3 天）、
 *   公历固定假期（元旦 3 天、劳动节 5 天、国庆节 7 天）+ 24 节气天文公式（纯本地计算）。
 * - custom（自定义）：只使用用户导入时指定的分组名。
 */

export const THEME_BASIS_TRIP: string = 'trip';
export const THEME_BASIS_CITY: string = 'city';
export const THEME_BASIS_HOLIDAY: string = 'holiday';
export const THEME_BASIS_CUSTOM: string = 'custom';
export const UNGROUPED_LABEL: string = '未分组';

const TRIP_MAX_GAP_DAYS: number = 2;
const TRIP_MAX_DISTANCE_KM: number = 300;
const REGION_FALLBACK_RADIUS_KM: number = 50;
const LEGACY_CITY_MATCH_RADIUS_KM: number = 150;
const EARTH_RADIUS_KM: number = 6371;
const DAY_MILLIS: number = 86400000;

export interface Coordinates {
  lat: number;
  lon: number;
}

export interface DateParts {
  year: number;
  month: number;
  day: number;
  dayNumber: number;
}

interface CityEntry {
  name: string;
  lat: number;
  lon: number;
}

interface PoiEntry {
  name: string;
  city: string;
  lat: number;
  lon: number;
  radiusKm: number;
}

interface RegionEntry {
  district: string;
  city: string;
  minLon: number;
  minLat: number;
  maxLon: number;
  maxLat: number;
  lon: number;
  lat: number;
  polygon: string;
}

interface PlaceLabels {
  location: string;
  spot: string;
  city: string;
}

interface FestivalEntry {
  name: string;
  date: string;
  spanDays: number;
}

interface SolarFestivalEntry {
  name: string;
  month: number;
  day: number;
  spanDays: number;
}

interface SolarTermEntry {
  name: string;
  month: number;
  day: number;
}

interface TripItem {
  photo: TravelPhoto;
  date: DateParts;
}

/**
 * 分组依据定义：resolveAll 一次性算出「照片 id -> 该依据下的标签列表」。
 * 返回空数组表示该照片在此依据下未命中，归入「未分组」。
 */
export interface ThemeBasis {
  id: string;
  resolveAll: (photos: TravelPhoto[]) => Map<string, string[]>;
}

const LEGACY_CITIES: CityEntry[] = [
  { name: '香港', lat: 22.3193, lon: 114.1694 },
  { name: '澳门', lat: 22.1987, lon: 113.5439 },
  { name: '台北', lat: 25.0330, lon: 121.5654 },
  { name: '高雄', lat: 22.6273, lon: 120.3014 },
  { name: '南投', lat: 23.9609, lon: 120.9719 },
  { name: '嘉义', lat: 23.4801, lon: 120.4491 },
  { name: '屏东', lat: 22.6760, lon: 120.4942 }
];

// radiusKm 按景区实际范围逐项配置（大型景区 10–25km、城市小景点 0.5–3km），不再使用统一半径；重叠时取最近命中。
const POIS: PoiEntry[] = [
  { name: '故宫', city: '北京', lat: 39.9163, lon: 116.3972, radiusKm: 1.5 },
  { name: '天安门', city: '北京', lat: 39.9087, lon: 116.3975, radiusKm: 1.0 },
  { name: '颐和园', city: '北京', lat: 39.9999, lon: 116.2755, radiusKm: 2.5 },
  { name: '八达岭长城', city: '北京', lat: 40.3598, lon: 116.0200, radiusKm: 4.0 },
  { name: '天坛', city: '北京', lat: 39.8822, lon: 116.4066, radiusKm: 1.5 },
  { name: '外滩', city: '上海', lat: 31.2400, lon: 121.4900, radiusKm: 1.0 },
  { name: '东方明珠', city: '上海', lat: 31.2397, lon: 121.4998, radiusKm: 0.8 },
  { name: '上海迪士尼', city: '上海', lat: 31.1440, lon: 121.6570, radiusKm: 3.5 },
  { name: '西湖', city: '杭州', lat: 30.2431, lon: 120.1500, radiusKm: 5.0 },
  { name: '灵隐寺', city: '杭州', lat: 30.2407, lon: 120.1020, radiusKm: 1.2 },
  { name: '千岛湖', city: '杭州', lat: 29.6000, lon: 119.0400, radiusKm: 18.0 },
  { name: '乌镇', city: '嘉兴', lat: 30.7450, lon: 120.4870, radiusKm: 1.5 },
  { name: '拙政园', city: '苏州', lat: 31.3242, lon: 120.6295, radiusKm: 0.8 },
  { name: '周庄', city: '苏州', lat: 31.1140, lon: 120.8500, radiusKm: 1.5 },
  { name: '夫子庙', city: '南京', lat: 32.0206, lon: 118.7880, radiusKm: 1.0 },
  { name: '中山陵', city: '南京', lat: 32.0600, lon: 118.8500, radiusKm: 2.5 },
  { name: '鼋头渚', city: '无锡', lat: 31.5210, lon: 120.2240, radiusKm: 3.0 },
  { name: '普陀山', city: '舟山', lat: 30.0100, lon: 122.3900, radiusKm: 6.0 },
  { name: '雁荡山', city: '温州', lat: 28.4000, lon: 121.0500, radiusKm: 12.0 },
  { name: '鼓浪屿', city: '厦门', lat: 24.4470, lon: 118.0670, radiusKm: 2.0 },
  { name: '武夷山', city: '南平', lat: 27.7500, lon: 117.6800, radiusKm: 15.0 },
  { name: '开元寺', city: '泉州', lat: 24.9130, lon: 118.5850, radiusKm: 1.0 },
  { name: '滕王阁', city: '南昌', lat: 28.6820, lon: 115.8800, radiusKm: 0.8 },
  { name: '庐山', city: '九江', lat: 29.5500, lon: 115.9800, radiusKm: 15.0 },
  { name: '三清山', city: '上饶', lat: 28.9000, lon: 118.0600, radiusKm: 10.0 },
  { name: '婺源', city: '上饶', lat: 29.2480, lon: 117.8610, radiusKm: 8.0 },
  { name: '泰山', city: '泰安', lat: 36.2550, lon: 117.1000, radiusKm: 8.0 },
  { name: '曲阜三孔', city: '济宁', lat: 35.5900, lon: 116.9900, radiusKm: 2.5 },
  { name: '崂山', city: '青岛', lat: 36.1600, lon: 120.6300, radiusKm: 12.0 },
  { name: '栈桥', city: '青岛', lat: 36.0610, lon: 120.3200, radiusKm: 1.0 },
  { name: '八大关', city: '青岛', lat: 36.0530, lon: 120.3500, radiusKm: 1.5 },
  { name: '蓬莱阁', city: '烟台', lat: 37.8300, lon: 120.7600, radiusKm: 2.0 },
  { name: '云台山', city: '焦作', lat: 35.4200, lon: 113.3800, radiusKm: 12.0 },
  { name: '龙门石窟', city: '洛阳', lat: 34.5550, lon: 112.4700, radiusKm: 3.0 },
  { name: '少林寺', city: '郑州', lat: 34.5070, lon: 112.9350, radiusKm: 3.0 },
  { name: '清明上河园', city: '开封', lat: 34.8000, lon: 114.3100, radiusKm: 1.5 },
  { name: '黄鹤楼', city: '武汉', lat: 30.5440, lon: 114.2990, radiusKm: 0.8 },
  { name: '三峡大坝', city: '宜昌', lat: 30.8230, lon: 111.0030, radiusKm: 5.0 },
  { name: '橘子洲', city: '长沙', lat: 28.1900, lon: 112.9600, radiusKm: 2.5 },
  { name: '岳麓山', city: '长沙', lat: 28.1800, lon: 112.9300, radiusKm: 3.0 },
  { name: '张家界国家森林公园', city: '张家界', lat: 29.3150, lon: 110.4340, radiusKm: 20.0 },
  { name: '天门山', city: '张家界', lat: 29.0500, lon: 110.4750, radiusKm: 6.0 },
  { name: '漓江', city: '桂林', lat: 25.2700, lon: 110.2900, radiusKm: 15.0 },
  { name: '阳朔西街', city: '桂林', lat: 24.7780, lon: 110.4960, radiusKm: 1.5 },
  { name: '涠洲岛', city: '北海', lat: 21.0400, lon: 109.1200, radiusKm: 4.0 },
  { name: '天涯海角', city: '三亚', lat: 18.3000, lon: 109.3300, radiusKm: 2.5 },
  { name: '亚龙湾', city: '三亚', lat: 18.2300, lon: 109.6300, radiusKm: 4.0 },
  { name: '蜈支洲岛', city: '三亚', lat: 18.3100, lon: 109.7600, radiusKm: 2.0 },
  { name: '宽窄巷子', city: '成都', lat: 30.6630, lon: 104.0550, radiusKm: 0.8 },
  { name: '锦里', city: '成都', lat: 30.6420, lon: 104.0430, radiusKm: 0.8 },
  { name: '大熊猫基地', city: '成都', lat: 30.7350, lon: 104.1450, radiusKm: 2.5 },
  { name: '都江堰', city: '成都', lat: 31.0000, lon: 103.6000, radiusKm: 3.5 },
  { name: '青城山', city: '成都', lat: 30.9000, lon: 103.5700, radiusKm: 8.0 },
  { name: '九寨沟', city: '阿坝', lat: 33.2600, lon: 103.9180, radiusKm: 22.0 },
  { name: '四姑娘山', city: '阿坝', lat: 31.1000, lon: 102.9000, radiusKm: 22.0 },
  { name: '峨眉山', city: '乐山', lat: 29.5440, lon: 103.3340, radiusKm: 12.0 },
  { name: '乐山大佛', city: '乐山', lat: 29.5470, lon: 103.7700, radiusKm: 2.0 },
  { name: '稻城亚丁', city: '甘孜', lat: 28.4500, lon: 100.3300, radiusKm: 18.0 },
  { name: '泸沽湖', city: '丽江', lat: 27.7000, lon: 100.7800, radiusKm: 8.0 },
  { name: '玉龙雪山', city: '丽江', lat: 27.1000, lon: 100.1750, radiusKm: 12.0 },
  { name: '丽江古城', city: '丽江', lat: 26.8720, lon: 100.2340, radiusKm: 2.0 },
  { name: '洱海', city: '大理', lat: 25.9000, lon: 100.1900, radiusKm: 12.0 },
  { name: '布达拉宫', city: '拉萨', lat: 29.6558, lon: 91.1175, radiusKm: 1.0 },
  { name: '大昭寺', city: '拉萨', lat: 29.6530, lon: 91.1320, radiusKm: 0.8 },
  { name: '青海湖', city: '海北', lat: 36.9000, lon: 100.2000, radiusKm: 25.0 },
  { name: '茶卡盐湖', city: '海西', lat: 36.7000, lon: 99.0800, radiusKm: 5.0 },
  { name: '莫高窟', city: '敦煌', lat: 40.0350, lon: 94.8090, radiusKm: 3.0 },
  { name: '鸣沙山月牙泉', city: '敦煌', lat: 40.0900, lon: 94.6800, radiusKm: 4.0 },
  { name: '喀纳斯', city: '阿勒泰', lat: 48.7000, lon: 87.0000, radiusKm: 25.0 },
  { name: '火焰山', city: '吐鲁番', lat: 42.9500, lon: 89.5300, radiusKm: 10.0 },
  { name: '长白山', city: '延边', lat: 42.0000, lon: 128.0600, radiusKm: 20.0 },
  { name: '哈尔滨冰雪大世界', city: '哈尔滨', lat: 45.7800, lon: 126.5700, radiusKm: 2.5 },
  { name: '中央大街', city: '哈尔滨', lat: 45.7710, lon: 126.6170, radiusKm: 1.0 },
  { name: '亚布力', city: '哈尔滨', lat: 44.7000, lon: 128.6000, radiusKm: 15.0 },
  { name: '沈阳故宫', city: '沈阳', lat: 41.7960, lon: 123.4550, radiusKm: 1.0 },
  { name: '星海广场', city: '大连', lat: 38.8800, lon: 121.5900, radiusKm: 1.5 },
  { name: '平遥古城', city: '晋中', lat: 37.2010, lon: 112.1740, radiusKm: 2.0 },
  { name: '云冈石窟', city: '大同', lat: 40.1100, lon: 113.1200, radiusKm: 2.0 },
  { name: '五台山', city: '忻州', lat: 39.0000, lon: 113.5900, radiusKm: 15.0 },
  { name: '华山', city: '渭南', lat: 34.4800, lon: 110.0800, radiusKm: 10.0 },
  { name: '兵马俑', city: '西安', lat: 34.3841, lon: 109.2785, radiusKm: 2.5 },
  { name: '大雁塔', city: '西安', lat: 34.2186, lon: 108.9642, radiusKm: 1.0 },
  { name: '大唐不夜城', city: '西安', lat: 34.2200, lon: 108.9600, radiusKm: 1.0 },
  { name: '广州塔', city: '广州', lat: 23.1060, lon: 113.3240, radiusKm: 0.8 },
  { name: '长隆', city: '广州', lat: 23.0000, lon: 113.3300, radiusKm: 3.0 },
  { name: '世界之窗', city: '深圳', lat: 22.5360, lon: 113.9740, radiusKm: 1.0 },
  { name: '开平碉楼', city: '江门', lat: 22.3700, lon: 112.5700, radiusKm: 8.0 },
  { name: '丹霞山', city: '韶关', lat: 25.0300, lon: 113.7400, radiusKm: 12.0 },
  { name: '香港迪士尼', city: '香港', lat: 22.3130, lon: 114.0410, radiusKm: 1.5 },
  { name: '维多利亚港', city: '香港', lat: 22.2930, lon: 114.1690, radiusKm: 2.0 },
  { name: '大三巴', city: '澳门', lat: 22.1970, lon: 113.5410, radiusKm: 0.5 },
  { name: '日月潭', city: '南投', lat: 23.8500, lon: 120.9200, radiusKm: 4.0 },
  { name: '阿里山', city: '嘉义', lat: 23.5100, lon: 120.8000, radiusKm: 10.0 },
  { name: '垦丁', city: '屏东', lat: 21.9500, lon: 120.7700, radiusKm: 8.0 },
];

/** 农历节日（2024-2030），日期为公历、spanDays 为含起始日的假期天数；按需追加年份即可扩展。 */
const FESTIVALS: FestivalEntry[] = [
  { name: '春节', date: '2024-02-10', spanDays: 8 },
  { name: '元宵节', date: '2024-02-24', spanDays: 1 },
  { name: '端午节', date: '2024-06-10', spanDays: 3 },
  { name: '中秋节', date: '2024-09-17', spanDays: 3 },
  { name: '春节', date: '2025-01-28', spanDays: 8 },
  { name: '元宵节', date: '2025-02-12', spanDays: 1 },
  { name: '端午节', date: '2025-05-31', spanDays: 3 },
  { name: '中秋节', date: '2025-10-06', spanDays: 3 },
  { name: '春节', date: '2026-02-16', spanDays: 8 },
  { name: '元宵节', date: '2026-03-03', spanDays: 1 },
  { name: '端午节', date: '2026-06-19', spanDays: 3 },
  { name: '中秋节', date: '2026-09-25', spanDays: 3 },
  { name: '春节', date: '2027-02-05', spanDays: 8 },
  { name: '元宵节', date: '2027-02-20', spanDays: 1 },
  { name: '端午节', date: '2027-06-09', spanDays: 3 },
  { name: '中秋节', date: '2027-09-15', spanDays: 3 },
  { name: '春节', date: '2028-01-25', spanDays: 8 },
  { name: '元宵节', date: '2028-02-09', spanDays: 1 },
  { name: '端午节', date: '2028-05-28', spanDays: 3 },
  { name: '中秋节', date: '2028-10-03', spanDays: 3 },
  { name: '春节', date: '2029-02-12', spanDays: 8 },
  { name: '元宵节', date: '2029-02-27', spanDays: 1 },
  { name: '端午节', date: '2029-06-16', spanDays: 3 },
  { name: '中秋节', date: '2029-09-22', spanDays: 3 },
  { name: '春节', date: '2030-02-02', spanDays: 8 },
  { name: '元宵节', date: '2030-02-17', spanDays: 1 },
  { name: '端午节', date: '2030-06-05', spanDays: 3 },
  { name: '中秋节', date: '2030-09-12', spanDays: 3 }
];

/** 公历固定节日，每年重复。 */
const SOLAR_FESTIVALS: SolarFestivalEntry[] = [
  { name: '元旦', month: 1, day: 1, spanDays: 3 },
  { name: '劳动节', month: 5, day: 1, spanDays: 5 },
  { name: '国庆节', month: 10, day: 1, spanDays: 7 }
];

const SOLAR_TERM_INFO: number[] = [
  0, 21208, 42467, 63836, 85337, 107014, 128867, 150921,
  173149, 195551, 218072, 240693, 263343, 285989, 308563, 331033,
  353350, 375494, 397447, 419210, 440795, 462224, 483532, 504758
];

const SOLAR_TERM_NAMES: string[] = [
  '小寒', '大寒', '立春', '雨水', '惊蛰', '春分', '清明', '谷雨',
  '立夏', '小满', '芒种', '夏至', '小暑', '大暑', '立秋', '处暑',
  '白露', '秋分', '寒露', '霜降', '立冬', '小雪', '大雪', '冬至'
];

const solarTermCache: Map<number, SolarTermEntry[]> = new Map<number, SolarTermEntry[]>();

export function parseCoordinates(place: string): Coordinates | null {
  const parts: string[] = place.split(',');
  if (parts.length !== 2) {
    return null;
  }
  const lat: number = Number(parts[0].trim());
  const lon: number = Number(parts[1].trim());
  if (!Number.isFinite(lat) || !Number.isFinite(lon) ||
    lat < -90 || lat > 90 || lon < -180 || lon > 180 ||
    (lat === 0 && lon === 0)) {
    return null;
  }
  return { lat, lon };
}

export function parseDate(dateStr: string): DateParts | null {
  if (!/^\d{4}-\d{2}-\d{2}$/.test(dateStr)) {
    return null;
  }
  const parts: string[] = dateStr.split('-');
  const year: number = Number(parts[0]);
  const month: number = Number(parts[1]);
  const day: number = Number(parts[2]);
  if (!Number.isFinite(year) || !Number.isFinite(month) || !Number.isFinite(day)) {
    return null;
  }
  const date: Date = new Date(Date.UTC(year, month - 1, day));
  if (date.getUTCFullYear() !== year || date.getUTCMonth() !== month - 1 || date.getUTCDate() !== day) {
    return null;
  }
  return { year, month, day, dayNumber: Math.floor(date.getTime() / DAY_MILLIS) };
}

function distanceKm(left: Coordinates, right: Coordinates): number {
  const rad: number = Math.PI / 180;
  const dLat: number = (right.lat - left.lat) * rad;
  const dLon: number = (right.lon - left.lon) * rad;
  const sinLat: number = Math.sin(dLat / 2);
  const sinLon: number = Math.sin(dLon / 2);
  const h: number = sinLat * sinLat + Math.cos(left.lat * rad) * Math.cos(right.lat * rad) * sinLon * sinLon;
  return 2 * EARTH_RADIUS_KM * Math.asin(Math.sqrt(h));
}

let regionIndex: RegionEntry[] = [];
let regionIndexLoaded: boolean = false;
const placeLabelCache: Map<string, PlaceLabels> = new Map<string, PlaceLabels>();

function vlqDigit(code: number): number {
  if (code >= 65 && code <= 90) {
    return code - 65;
  }
  if (code >= 97 && code <= 122) {
    return code - 71;
  }
  if (code >= 48 && code <= 57) {
    return code + 4;
  }
  return code === 45 ? 62 : 63;
}

function decodeRing(encoded: string): number[] {
  const values: number[] = [];
  let index: number = 0;
  while (index < encoded.length) {
    let result: number = 0;
    let shift: number = 0;
    let continuation: boolean = true;
    while (continuation && index < encoded.length) {
      const digit: number = vlqDigit(encoded.charCodeAt(index));
      index++;
      continuation = (digit & 32) !== 0;
      result += (digit & 31) * Math.pow(2, shift);
      shift += 5;
    }
    const value: number = (result & 1) === 1 ? -Math.floor((result + 1) / 2) : Math.floor(result / 2);
    values.push(value);
  }
  const ring: number[] = [];
  let x: number = 0;
  let y: number = 0;
  for (let pointIndex: number = 0; pointIndex + 1 < values.length; pointIndex += 2) {
    if (pointIndex === 0) {
      x = values[0];
      y = values[1];
    } else {
      x += values[pointIndex];
      y += values[pointIndex + 1];
    }
    ring.push(x / 10000);
    ring.push(y / 10000);
  }
  return ring;
}

function pointInRing(lon: number, lat: number, ring: number[]): boolean {
  let inside: boolean = false;
  const count: number = ring.length;
  let previous: number = count - 2;
  for (let current: number = 0; current < count; current += 2) {
    const xi: number = ring[current];
    const yi: number = ring[current + 1];
    const xj: number = ring[previous];
    const yj: number = ring[previous + 1];
    if ((yi > lat) !== (yj > lat) &&
      lon < (xj - xi) * (lat - yi) / (yj - yi) + xi) {
      inside = !inside;
    }
    previous = current;
  }
  return inside;
}

function loadRegionIndex(): RegionEntry[] {
  if (regionIndexLoaded) {
    return regionIndex;
  }
  for (const line of CHINA_REGION_LINES) {
    const fields: string[] = line.split('\t');
    if (fields.length < 9) {
      continue;
    }
    regionIndex.push({
      district: fields[0],
      city: fields[1],
      minLon: Number(fields[2]),
      minLat: Number(fields[3]),
      maxLon: Number(fields[4]),
      maxLat: Number(fields[5]),
      lon: Number(fields[6]),
      lat: Number(fields[7]),
      polygon: fields[8]
    });
  }
  regionIndexLoaded = true;
  return regionIndex;
}

function findRegion(point: Coordinates): RegionEntry | null {
  const entries: RegionEntry[] = loadRegionIndex();
  let best: RegionEntry | null = null;
  let bestDistance: number = 0;
  for (const region of entries) {
    if (point.lon < region.minLon || point.lon > region.maxLon ||
      point.lat < region.minLat || point.lat > region.maxLat) {
      continue;
    }
    const rings: string[] = region.polygon.split('|');
    let inside: boolean = false;
    for (const encoded of rings) {
      if (pointInRing(point.lon, point.lat, decodeRing(encoded))) {
        inside = true;
        break;
      }
    }
    if (!inside) {
      continue;
    }
    const distance: number = distanceKm(point, { lat: region.lat, lon: region.lon });
    if (best === null || distance < bestDistance) {
      best = region;
      bestDistance = distance;
    }
  }
  return best;
}

function nearestRegion(point: Coordinates, maxKm: number): RegionEntry | null {
  const entries: RegionEntry[] = loadRegionIndex();
  let best: RegionEntry | null = null;
  let bestDistance: number = maxKm;
  for (const region of entries) {
    const distance: number = distanceKm(point, { lat: region.lat, lon: region.lon });
    if (distance <= bestDistance) {
      bestDistance = distance;
      best = region;
    }
  }
  return best;
}

function regionLabelOf(region: RegionEntry): string {
  return region.district === '' ? region.city : region.city + '·' + region.district;
}

function resolvePlaceLabels(place: string): PlaceLabels {
  const point: Coordinates | null = parseCoordinates(place);
  if (point === null) {
    return { location: '', spot: '', city: '' };
  }
  let poiName: string = '';
  let poiCity: string = '';
  let poiDistance: number = Number.MAX_VALUE;
  for (const poi of POIS) {
    const distance: number = distanceKm(point, { lat: poi.lat, lon: poi.lon });
    if (distance <= poi.radiusKm && distance < poiDistance) {
      poiDistance = distance;
      poiName = poi.name;
      poiCity = poi.city;
    }
  }
  const spotLabel: string = poiName === '' ? '' : poiCity + '·' + poiName;
  const region: RegionEntry | null = findRegion(point);
  if (region !== null) {
    return {
      location: regionLabelOf(region),
      spot: spotLabel,
      city: spotLabel === '' ? region.city : spotLabel
    };
  }
  const fallbackRegion: RegionEntry | null = nearestRegion(point, REGION_FALLBACK_RADIUS_KM);
  if (fallbackRegion !== null) {
    return {
      location: regionLabelOf(fallbackRegion),
      spot: spotLabel,
      city: spotLabel === '' ? fallbackRegion.city : spotLabel
    };
  }
  let cityName: string = '';
  let cityDistance: number = LEGACY_CITY_MATCH_RADIUS_KM;
  for (const city of LEGACY_CITIES) {
    const distance: number = distanceKm(point, { lat: city.lat, lon: city.lon });
    if (distance <= cityDistance) {
      cityDistance = distance;
      cityName = city.name;
    }
  }
  return { location: cityName, spot: spotLabel, city: spotLabel === '' ? cityName : spotLabel };
}

function cachedPlaceLabels(place: string): PlaceLabels {
  const cached: PlaceLabels | undefined = placeLabelCache.get(place);
  if (cached !== undefined) {
    return cached;
  }
  const labels: PlaceLabels = resolvePlaceLabels(place);
  placeLabelCache.set(place, labels);
  return labels;
}

/**
 * 地点页标签（按 place 坐标字符串计算）：景点命中不参与地点页，直接按离线区县边界/兜底定位；
 * 返回「城市·区县」（港澳返回城市）、台湾地区沿用城市兜底；坐标无效或都未命中返回空串。
 * 供首页地点维度与写信页影像库地点分组使用。
 */
export function placeLabelOf(place: string): string {
  return cachedPlaceLabels(place).location;
}

/** 主题·城市/景点标签：仅景点命中返回「城市·景点」，非景点返回空串（不生成城市级分组）。 */
function spotLabelOf(place: string): string {
  return cachedPlaceLabels(place).spot;
}

/** 主题·行程主导地点标签：景点返回「城市·景点」，非景点只返回城市名（不带区县）。 */
function cityLabelOf(photo: TravelPhoto): string {
  return cachedPlaceLabels(photo.place).city;
}

function resolveCityBasis(photos: TravelPhoto[]): Map<string, string[]> {
  const labels: Map<string, string[]> = new Map<string, string[]>();
  for (const photo of photos) {
    const label: string = spotLabelOf(photo.place);
    labels.set(photo.id, label === '' ? [] : [label]);
  }
  return labels;
}

function solarTermsOfYear(year: number): SolarTermEntry[] {
  const cached: SolarTermEntry[] | undefined = solarTermCache.get(year);
  if (cached !== undefined) {
    return cached;
  }
  const entries: SolarTermEntry[] = [];
  const base: number = Date.UTC(1900, 0, 6, 2, 5);
  for (let index: number = 0; index < SOLAR_TERM_INFO.length; index++) {
    const millis: number = 31556925974.7 * (year - 1900) + SOLAR_TERM_INFO[index] * 60000 + base;
    const date: Date = new Date(millis);
    entries.push({ name: SOLAR_TERM_NAMES[index], month: date.getUTCMonth() + 1, day: date.getUTCDate() });
  }
  solarTermCache.set(year, entries);
  return entries;
}

function dayNumber(year: number, month: number, day: number): number {
  return Math.floor(Date.UTC(year, month - 1, day) / DAY_MILLIS);
}

function holidayLabelsOf(date: DateParts): string[] {
  const labels: string[] = [];
  for (const festival of FESTIVALS) {
    const start: DateParts | null = parseDate(festival.date);
    if (start !== null) {
      const offset: number = date.dayNumber - start.dayNumber;
      if (offset >= 0 && offset < festival.spanDays) {
        labels.push(date.year.toString() + ' ' + festival.name);
      }
    }
  }
  for (const festival of SOLAR_FESTIVALS) {
    const startDay: number = dayNumber(date.year, festival.month, festival.day);
    const offset: number = date.dayNumber - startDay;
    if (offset >= 0 && offset < festival.spanDays) {
      labels.push(date.year.toString() + ' ' + festival.name);
    }
  }
  for (const term of solarTermsOfYear(date.year)) {
    if (term.month === date.month && term.day === date.day) {
      labels.push(date.year.toString() + ' ' + term.name);
    }
  }
  return labels;
}

function resolveHolidayBasis(photos: TravelPhoto[]): Map<string, string[]> {
  const labels: Map<string, string[]> = new Map<string, string[]>();
  for (const photo of photos) {
    const date: DateParts | null = parseDate(photo.takenDate);
    labels.set(photo.id, date === null ? [] : holidayLabelsOf(date));
  }
  return labels;
}

function tripLabelText(start: DateParts, end: DateParts, name: string): string {
  const startText: string = start.year.toString().padStart(4, '0') + '-' +
    start.month.toString().padStart(2, '0') + '-' + start.day.toString().padStart(2, '0');
  const endText: string = end.year.toString().padStart(4, '0') + '-' +
    end.month.toString().padStart(2, '0') + '-' + end.day.toString().padStart(2, '0');
  const range: string = startText === endText ? startText : startText + ' ~ ' + endText;
  return name === '' ? range : range + ' · ' + name;
}

/** 自定义行程与自动行程共用显示及合并键，日期只用于分组，不覆盖拍摄时间。 */
export function customTripLabel(startDate: string, endDate: string, input: string): string {
  const start = parseDate(startDate);
  const end = parseDate(endDate);
  const name = input.trim();
  if (start === null || end === null || end.dayNumber < start.dayNumber ||
    name.length === 0 || name === UNGROUPED_LABEL) return '';
  return tripLabelText(start, end, name);
}

function dominantCity(items: TripItem[], start: number, end: number): string {
  const counts: Map<string, number> = new Map<string, number>();
  for (let index: number = start; index <= end; index++) {
    const label: string = cityLabelOf(items[index].photo);
    if (label !== '') {
      const current: number = counts.get(label) ?? 0;
      counts.set(label, current + 1);
    }
  }
  let best: string = '';
  let bestCount: number = 0;
  for (const key of Array.from(counts.keys())) {
    const count: number = counts.get(key) ?? 0;
    if (count > bestCount) {
      bestCount = count;
      best = key;
    }
  }
  return best;
}

function resolveTripBasis(photos: TravelPhoto[]): Map<string, string[]> {
  const labels: Map<string, string[]> = new Map<string, string[]>();
  const items: TripItem[] = [];
  for (const photo of photos) {
    const date: DateParts | null = parseDate(photo.takenDate);
    if (date !== null) {
      items.push({ photo, date });
    } else {
      labels.set(photo.id, []);
    }
  }
  items.sort((left: TripItem, right: TripItem): number => left.date.dayNumber - right.date.dayNumber);
  let start: number = 0;
  for (let index: number = 1; index <= items.length; index++) {
    let breakTrip: boolean = false;
    if (index < items.length) {
      const previous: TripItem = items[index - 1];
      const current: TripItem = items[index];
      const gap: number = current.date.dayNumber - previous.date.dayNumber;
      const previousPoint: Coordinates | null = parseCoordinates(previous.photo.place);
      const currentPoint: Coordinates | null = parseCoordinates(current.photo.place);
      if (gap > TRIP_MAX_GAP_DAYS) {
        breakTrip = true;
      } else if (previousPoint !== null && currentPoint !== null &&
        distanceKm(previousPoint, currentPoint) > TRIP_MAX_DISTANCE_KM) {
        breakTrip = true;
      }
    } else {
      breakTrip = true;
    }
    if (breakTrip) {
      const last: number = index - 1;
      if (items[start].date.dayNumber === items[last].date.dayNumber) {
        for (let itemIndex: number = start; itemIndex <= last; itemIndex++) {
          labels.set(items[itemIndex].photo.id, []);
        }
      } else {
        const city: string = dominantCity(items, start, last);
        const label: string = tripLabelText(items[start].date, items[last].date, city);
        for (let itemIndex: number = start; itemIndex <= last; itemIndex++) {
          labels.set(items[itemIndex].photo.id, [label]);
        }
      }
      start = index;
    }
  }
  return labels;
}

/**
 * 写索引前更新手动行程。旧版仅有名称时，从变更前的行程找成员；
 * 锚点被删除或移出时，优先选原行程中仍在自动行程内的成员。
 * 无可用成员则保留最后名称，不把手动照片送回自动分组。
 */
export function syncTripTargets(previous: TravelPhoto[], next: TravelPhoto[]): void {
  const manual = next.filter((p: TravelPhoto): boolean => p.importTarget?.basisId === THEME_BASIS_TRIP);
  if (manual.length === 0) return;
  const automatic = (p: TravelPhoto): boolean => p.importTarget === undefined;
  const before = resolveTripBasis(previous.filter(automatic));
  const after = resolveTripBasis(next.filter(automatic));
  const anchors = new Map<string, string>();
  for (const id of Array.from(after.keys())) {
    const name = after.get(id)?.[0];
    if (name === undefined) continue;
    const oldName = before.get(id)?.[0];
    if (oldName !== undefined && !anchors.has(oldName)) anchors.set(oldName, id);
  }
  for (const photo of manual) {
    const target = photo.importTarget;
    if (target === undefined) continue;
    let anchor = target.tripAnchorId ?? '';
    if (!after.get(anchor)?.[0]) {
      const original = before.get(anchor)?.[0] ?? target.name;
      anchor = anchors.get(original) ?? (after.has(anchor) ? anchor : '');
    }
    const name = after.get(anchor)?.[0] ?? target.name;
    photo.importTarget = { dimension: PHOTO_DIM_THEME, basisId: THEME_BASIS_TRIP, name,
      tripAnchorId: anchor === '' ? undefined : anchor };
  }
}

const THEME_BASES: ThemeBasis[] = [
  { id: THEME_BASIS_TRIP, resolveAll: (photos: TravelPhoto[]): Map<string, string[]> => resolveTripBasis(photos) },
  { id: THEME_BASIS_CITY, resolveAll: (photos: TravelPhoto[]): Map<string, string[]> => resolveCityBasis(photos) },
  {
    id: THEME_BASIS_HOLIDAY,
    resolveAll: (photos: TravelPhoto[]): Map<string, string[]> => resolveHolidayBasis(photos)
  },
  // 自定义分组仅接收显式指定导入目标的照片。
  { id: THEME_BASIS_CUSTOM, resolveAll: (): Map<string, string[]> => new Map<string, string[]>() }
];

export function compareThemeLabels(left: string, right: string): number {
  if (left === UNGROUPED_LABEL) {
    return 1;
  }
  if (right === UNGROUPED_LABEL) {
    return -1;
  }
  return left.localeCompare(right);
}

function addPhoto(map: Map<string, TravelPhoto[]>, label: string, photo: TravelPhoto): void {
  const list: TravelPhoto[] | undefined = map.get(label);
  if (list === undefined) {
    map.set(label, [photo]);
  } else {
    list.push(photo);
  }
}

/**
 * 生成「主题」页签的分组：按依据顺序输出 PhotoGroup，每张照片可出现在多个依据的多个分组中。
 * 未命中任何标签的照片不生成分组（主题页不显示「未分组」）；showBasisHeader 标记该依据下的首个可见分组。
 */
export function resolveThemeGroups(photos: TravelPhoto[]): PhotoGroup[] {
  const groups: PhotoGroup[] = [];
  const automaticPhotos: TravelPhoto[] = photos.filter((photo: TravelPhoto): boolean => photo.importTarget === undefined);
  for (const basis of THEME_BASES) {
    const labelsByPhoto: Map<string, string[]> = basis.resolveAll(automaticPhotos);
    const photosByLabel: Map<string, TravelPhoto[]> = new Map<string, TravelPhoto[]>();
    for (const photo of photos) {
      if (photo.importTarget !== undefined) {
        if (photo.importTarget.dimension === PHOTO_DIM_THEME && photo.importTarget.basisId === basis.id) {
          const anchor = photo.importTarget.tripAnchorId;
          const current = basis.id === THEME_BASIS_TRIP && anchor !== undefined ?
            labelsByPhoto.get(anchor)?.[0] : undefined;
          addPhoto(photosByLabel, current ?? photo.importTarget.name, photo);
        }
        continue;
      }
      const labels: string[] = labelsByPhoto.get(photo.id) ?? [];
      for (const label of labels) {
        addPhoto(photosByLabel, label, photo);
      }
    }
    const groupNames: string[] = Array.from(photosByLabel.keys());
    groupNames.sort(compareThemeLabels);
    for (let index: number = 0; index < groupNames.length; index++) {
      const name: string = groupNames[index];
      groups.push({
        name,
        photos: photosByLabel.get(name) as TravelPhoto[],
        basisId: basis.id,
        showBasisHeader: index === 0
      });
    }
  }
  return groups;
}

/**
 * 规则内置的全部地点分组标签：与 placeLabelOf 的输出一致（离线区县边界表 + 台/港兜底城市）。
 * 仅描述地点规则本身能产生的标签，不含「其他地点 / 未标注地点」兜底分组（由 PhotoGrouping 追加）。
 */
export function builtinPlaceLabels(): string[] {
  const labels: Set<string> = new Set<string>();
  for (const line of CHINA_REGION_LINES) {
    const fields: string[] = line.split('\t');
    if (fields.length < 2 || fields[1] === '') {
      continue;
    }
    const district: string = fields[0];
    const city: string = fields[1];
    labels.add(district === '' ? city : city + '·' + district);
  }
  for (const city of LEGACY_CITIES) {
    labels.add(city.name);
  }
  return Array.from(labels.values());
}

/** 规则内置的全部主题·城市/景点分组标签（POIS 全量，格式「城市·景点」）。 */
export function builtinSpotLabels(): string[] {
  const labels: Set<string> = new Set<string>();
  for (const poi of POIS) {
    labels.add(poi.city + '·' + poi.name);
  }
  return Array.from(labels.values());
}

/**
 * 规则内置的全部节假日/节气主题标签：农历节日取内置表覆盖的年份范围，
 * 公历节日与 24 节气在该范围内逐年生成，标签格式与 holidayLabelsOf 一致（「年份 名称」）。
 */
export function builtinHolidayLabels(): string[] {
  const labels: Set<string> = new Set<string>();
  let minYear: number = Number.MAX_SAFE_INTEGER;
  let maxYear: number = 0;
  for (const festival of FESTIVALS) {
    const start: DateParts | null = parseDate(festival.date);
    if (start === null) {
      continue;
    }
    labels.add(start.year.toString() + ' ' + festival.name);
    if (start.year < minYear) {
      minYear = start.year;
    }
    if (start.year > maxYear) {
      maxYear = start.year;
    }
  }
  if (maxYear === 0) {
    return Array.from(labels.values());
  }
  for (let year: number = minYear; year <= maxYear; year++) {
    for (const festival of SOLAR_FESTIVALS) {
      labels.add(year.toString() + ' ' + festival.name);
    }
    for (const term of solarTermsOfYear(year)) {
      labels.add(year.toString() + ' ' + term.name);
    }
  }
  return Array.from(labels.values());
}
