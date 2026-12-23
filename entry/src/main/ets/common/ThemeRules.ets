import { PhotoGroup, TravelPhoto } from './TravelLibrary';

/**
 * 首页「主题」页签的分组规则。
 *
 * 设计要点：
 * 1. 「分组依据」(ThemeBasis) 与「该依据下的分组标签」分开：依据负责把照片解析成若干标签，
 *    标签只描述分组名，不感知 UI；新增依据时往 THEME_BASES 追加一项，并在 UI 补对应标题资源。
 * 2. 一张照片在一个依据下可以命中多个标签；不同依据之间也互不排斥，因此同一张照片会
 *    同时出现在多个依据的分组中。
 * 3. 每个依据内没有命中任何标签的照片统一归入「未分组」。
 *
 * 依据与判定来源：
 * - trip（行程）：拍摄日期 + EXIF GPS。按时间排序，相邻照片间隔 > 2 天或距离 > 300km
 *   视为新行程段；标签为「起止日期 · 城市」。
 * - city（城市/景点）：EXIF GPS 与内置离线坐标表匹配。25km 内命中景点用「城市·景点」，
 *   否则 150km 内最近城市用城市名。
 * - holiday（节假日/节气）：内置 2024-2030 农历节日假期表（春节 8 天、端午/中秋 3 天）、
 *   公历固定假期（元旦 3 天、劳动节 5 天、国庆节 7 天）+ 24 节气天文公式（纯本地计算）。
 */

export const THEME_BASIS_TRIP: string = 'trip';
export const THEME_BASIS_CITY: string = 'city';
export const THEME_BASIS_HOLIDAY: string = 'holiday';
export const UNGROUPED_LABEL: string = '未分组';

const TRIP_MAX_GAP_DAYS: number = 2;
const TRIP_MAX_DISTANCE_KM: number = 300;
const POI_MATCH_RADIUS_KM: number = 25;
const CITY_MATCH_RADIUS_KM: number = 150;
const EARTH_RADIUS_KM: number = 6371;
const DAY_MILLIS: number = 86400000;

export interface Coordinates {
  lat: number;
  lon: number;
}

interface DateParts {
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

const CITIES: CityEntry[] = [
  { name: '北京', lat: 39.9042, lon: 116.4074 },
  { name: '上海', lat: 31.2304, lon: 121.4737 },
  { name: '天津', lat: 39.0842, lon: 117.2009 },
  { name: '重庆', lat: 29.5630, lon: 106.5516 },
  { name: '广州', lat: 23.1291, lon: 113.2644 },
  { name: '深圳', lat: 22.5431, lon: 114.0579 },
  { name: '杭州', lat: 30.2741, lon: 120.1551 },
  { name: '南京', lat: 32.0603, lon: 118.7969 },
  { name: '苏州', lat: 31.2989, lon: 120.5853 },
  { name: '无锡', lat: 31.4912, lon: 120.3119 },
  { name: '宁波', lat: 29.8683, lon: 121.5440 },
  { name: '温州', lat: 27.9949, lon: 120.6994 },
  { name: '嘉兴', lat: 30.7461, lon: 120.7555 },
  { name: '湖州', lat: 30.8943, lon: 120.0868 },
  { name: '绍兴', lat: 30.0303, lon: 120.5802 },
  { name: '金华', lat: 29.0784, lon: 119.6474 },
  { name: '舟山', lat: 29.9853, lon: 122.2072 },
  { name: '合肥', lat: 31.8206, lon: 117.2272 },
  { name: '福州', lat: 26.0745, lon: 119.2965 },
  { name: '厦门', lat: 24.4798, lon: 118.0894 },
  { name: '泉州', lat: 24.8741, lon: 118.6757 },
  { name: '南平', lat: 26.6417, lon: 118.1777 },
  { name: '南昌', lat: 28.6820, lon: 115.8579 },
  { name: '九江', lat: 29.7051, lon: 116.0019 },
  { name: '上饶', lat: 28.4549, lon: 117.9433 },
  { name: '济南', lat: 36.6512, lon: 117.1201 },
  { name: '青岛', lat: 36.0671, lon: 120.3826 },
  { name: '烟台', lat: 37.4638, lon: 121.4479 },
  { name: '威海', lat: 37.5131, lon: 122.1204 },
  { name: '泰安', lat: 36.1994, lon: 117.0879 },
  { name: '济宁', lat: 35.4149, lon: 116.5871 },
  { name: '郑州', lat: 34.7466, lon: 113.6254 },
  { name: '洛阳', lat: 34.6197, lon: 112.4540 },
  { name: '开封', lat: 34.7971, lon: 114.3076 },
  { name: '焦作', lat: 35.2159, lon: 113.2418 },
  { name: '武汉', lat: 30.5928, lon: 114.3055 },
  { name: '宜昌', lat: 30.6919, lon: 111.2865 },
  { name: '长沙', lat: 28.2282, lon: 112.9388 },
  { name: '张家界', lat: 29.1170, lon: 110.4792 },
  { name: '桂林', lat: 25.2736, lon: 110.2900 },
  { name: '南宁', lat: 22.8170, lon: 108.3665 },
  { name: '北海', lat: 21.4811, lon: 109.1200 },
  { name: '海口', lat: 20.0440, lon: 110.1999 },
  { name: '三亚', lat: 18.2528, lon: 109.5119 },
  { name: '成都', lat: 30.5728, lon: 104.0668 },
  { name: '绵阳', lat: 31.4675, lon: 104.6796 },
  { name: '乐山', lat: 29.5521, lon: 103.7659 },
  { name: '宜宾', lat: 28.7513, lon: 104.6417 },
  { name: '阿坝', lat: 31.8994, lon: 102.2214 },
  { name: '甘孜', lat: 31.6220, lon: 99.9930 },
  { name: '贵阳', lat: 26.6470, lon: 106.6302 },
  { name: '昆明', lat: 25.0389, lon: 102.7183 },
  { name: '大理', lat: 25.6065, lon: 100.2676 },
  { name: '丽江', lat: 26.8721, lon: 100.2299 },
  { name: '景洪', lat: 22.0017, lon: 100.7979 },
  { name: '拉萨', lat: 29.6500, lon: 91.1000 },
  { name: '西安', lat: 34.3416, lon: 108.9398 },
  { name: '延安', lat: 36.5853, lon: 109.4898 },
  { name: '渭南', lat: 34.4994, lon: 109.5102 },
  { name: '晋中', lat: 37.6870, lon: 112.7530 },
  { name: '忻州', lat: 38.4167, lon: 112.7341 },
  { name: '兰州', lat: 36.0611, lon: 103.8343 },
  { name: '敦煌', lat: 40.1421, lon: 94.6619 },
  { name: '西宁', lat: 36.6171, lon: 101.7782 },
  { name: '海北', lat: 36.9541, lon: 100.9010 },
  { name: '海西', lat: 37.3747, lon: 97.3708 },
  { name: '银川', lat: 38.4872, lon: 106.2309 },
  { name: '乌鲁木齐', lat: 43.8256, lon: 87.6168 },
  { name: '喀什', lat: 39.4704, lon: 75.9898 },
  { name: '伊宁', lat: 43.9169, lon: 81.3241 },
  { name: '吐鲁番', lat: 42.9476, lon: 89.1841 },
  { name: '阿勒泰', lat: 47.8449, lon: 88.1413 },
  { name: '呼和浩特', lat: 40.8424, lon: 111.7490 },
  { name: '包头', lat: 40.6574, lon: 109.8403 },
  { name: '鄂尔多斯', lat: 39.6086, lon: 109.7813 },
  { name: '海拉尔', lat: 49.2122, lon: 119.7365 },
  { name: '哈尔滨', lat: 45.8038, lon: 126.5350 },
  { name: '长春', lat: 43.8171, lon: 125.3235 },
  { name: '沈阳', lat: 41.8057, lon: 123.4315 },
  { name: '大连', lat: 38.9140, lon: 121.6147 },
  { name: '延边', lat: 42.9048, lon: 129.5091 },
  { name: '石家庄', lat: 38.0428, lon: 114.5149 },
  { name: '保定', lat: 38.8740, lon: 115.4646 },
  { name: '承德', lat: 40.9515, lon: 117.9634 },
  { name: '秦皇岛', lat: 39.9354, lon: 119.6005 },
  { name: '太原', lat: 37.8706, lon: 112.5489 },
  { name: '大同', lat: 40.0768, lon: 113.3001 },
  { name: '平遥', lat: 37.2010, lon: 112.1740 },
  { name: '江门', lat: 22.5787, lon: 113.0819 },
  { name: '韶关', lat: 24.8105, lon: 113.5972 },
  { name: '香港', lat: 22.3193, lon: 114.1694 },
  { name: '澳门', lat: 22.1987, lon: 113.5439 },
  { name: '台北', lat: 25.0330, lon: 121.5654 },
  { name: '高雄', lat: 22.6273, lon: 120.3014 },
  { name: '南投', lat: 23.9609, lon: 120.9719 },
  { name: '嘉义', lat: 23.4801, lon: 120.4491 },
  { name: '屏东', lat: 22.6760, lon: 120.4942 }
];

const POIS: PoiEntry[] = [
  { name: '故宫', city: '北京', lat: 39.9163, lon: 116.3972 },
  { name: '天安门', city: '北京', lat: 39.9087, lon: 116.3975 },
  { name: '颐和园', city: '北京', lat: 39.9999, lon: 116.2755 },
  { name: '八达岭长城', city: '北京', lat: 40.3598, lon: 116.0200 },
  { name: '天坛', city: '北京', lat: 39.8822, lon: 116.4066 },
  { name: '外滩', city: '上海', lat: 31.2400, lon: 121.4900 },
  { name: '东方明珠', city: '上海', lat: 31.2397, lon: 121.4998 },
  { name: '上海迪士尼', city: '上海', lat: 31.1440, lon: 121.6570 },
  { name: '西湖', city: '杭州', lat: 30.2431, lon: 120.1500 },
  { name: '灵隐寺', city: '杭州', lat: 30.2407, lon: 120.1020 },
  { name: '千岛湖', city: '杭州', lat: 29.6000, lon: 119.0400 },
  { name: '乌镇', city: '嘉兴', lat: 30.7450, lon: 120.4870 },
  { name: '拙政园', city: '苏州', lat: 31.3242, lon: 120.6295 },
  { name: '周庄', city: '苏州', lat: 31.1140, lon: 120.8500 },
  { name: '夫子庙', city: '南京', lat: 32.0206, lon: 118.7880 },
  { name: '中山陵', city: '南京', lat: 32.0600, lon: 118.8500 },
  { name: '鼋头渚', city: '无锡', lat: 31.5210, lon: 120.2240 },
  { name: '普陀山', city: '舟山', lat: 30.0100, lon: 122.3900 },
  { name: '雁荡山', city: '温州', lat: 28.4000, lon: 121.0500 },
  { name: '鼓浪屿', city: '厦门', lat: 24.4470, lon: 118.0670 },
  { name: '武夷山', city: '南平', lat: 27.7500, lon: 117.6800 },
  { name: '开元寺', city: '泉州', lat: 24.9130, lon: 118.5850 },
  { name: '滕王阁', city: '南昌', lat: 28.6820, lon: 115.8800 },
  { name: '庐山', city: '九江', lat: 29.5500, lon: 115.9800 },
  { name: '三清山', city: '上饶', lat: 28.9000, lon: 118.0600 },
  { name: '婺源', city: '上饶', lat: 29.2480, lon: 117.8610 },
  { name: '泰山', city: '泰安', lat: 36.2550, lon: 117.1000 },
  { name: '曲阜三孔', city: '济宁', lat: 35.5900, lon: 116.9900 },
  { name: '崂山', city: '青岛', lat: 36.1600, lon: 120.6300 },
  { name: '栈桥', city: '青岛', lat: 36.0610, lon: 120.3200 },
  { name: '八大关', city: '青岛', lat: 36.0530, lon: 120.3500 },
  { name: '蓬莱阁', city: '烟台', lat: 37.8300, lon: 120.7600 },
  { name: '云台山', city: '焦作', lat: 35.4200, lon: 113.3800 },
  { name: '龙门石窟', city: '洛阳', lat: 34.5550, lon: 112.4700 },
  { name: '少林寺', city: '郑州', lat: 34.5070, lon: 112.9350 },
  { name: '清明上河园', city: '开封', lat: 34.8000, lon: 114.3100 },
  { name: '黄鹤楼', city: '武汉', lat: 30.5440, lon: 114.2990 },
  { name: '三峡大坝', city: '宜昌', lat: 30.8230, lon: 111.0030 },
  { name: '橘子洲', city: '长沙', lat: 28.1900, lon: 112.9600 },
  { name: '岳麓山', city: '长沙', lat: 28.1800, lon: 112.9300 },
  { name: '张家界国家森林公园', city: '张家界', lat: 29.3150, lon: 110.4340 },
  { name: '天门山', city: '张家界', lat: 29.0500, lon: 110.4750 },
  { name: '漓江', city: '桂林', lat: 25.2700, lon: 110.2900 },
  { name: '阳朔西街', city: '桂林', lat: 24.7780, lon: 110.4960 },
  { name: '涠洲岛', city: '北海', lat: 21.0400, lon: 109.1200 },
  { name: '天涯海角', city: '三亚', lat: 18.3000, lon: 109.3300 },
  { name: '亚龙湾', city: '三亚', lat: 18.2300, lon: 109.6300 },
  { name: '蜈支洲岛', city: '三亚', lat: 18.3100, lon: 109.7600 },
  { name: '宽窄巷子', city: '成都', lat: 30.6630, lon: 104.0550 },
  { name: '锦里', city: '成都', lat: 30.6420, lon: 104.0430 },
  { name: '大熊猫基地', city: '成都', lat: 30.7350, lon: 104.1450 },
  { name: '都江堰', city: '成都', lat: 31.0000, lon: 103.6000 },
  { name: '青城山', city: '成都', lat: 30.9000, lon: 103.5700 },
  { name: '九寨沟', city: '阿坝', lat: 33.2600, lon: 103.9180 },
  { name: '四姑娘山', city: '阿坝', lat: 31.1000, lon: 102.9000 },
  { name: '峨眉山', city: '乐山', lat: 29.5440, lon: 103.3340 },
  { name: '乐山大佛', city: '乐山', lat: 29.5470, lon: 103.7700 },
  { name: '稻城亚丁', city: '甘孜', lat: 28.4500, lon: 100.3300 },
  { name: '泸沽湖', city: '丽江', lat: 27.7000, lon: 100.7800 },
  { name: '玉龙雪山', city: '丽江', lat: 27.1000, lon: 100.1750 },
  { name: '丽江古城', city: '丽江', lat: 26.8720, lon: 100.2340 },
  { name: '洱海', city: '大理', lat: 25.9000, lon: 100.1900 },
  { name: '布达拉宫', city: '拉萨', lat: 29.6558, lon: 91.1175 },
  { name: '大昭寺', city: '拉萨', lat: 29.6530, lon: 91.1320 },
  { name: '青海湖', city: '海北', lat: 36.9000, lon: 100.2000 },
  { name: '茶卡盐湖', city: '海西', lat: 36.7000, lon: 99.0800 },
  { name: '莫高窟', city: '敦煌', lat: 40.0350, lon: 94.8090 },
  { name: '鸣沙山月牙泉', city: '敦煌', lat: 40.0900, lon: 94.6800 },
  { name: '喀纳斯', city: '阿勒泰', lat: 48.7000, lon: 87.0000 },
  { name: '火焰山', city: '吐鲁番', lat: 42.9500, lon: 89.5300 },
  { name: '长白山', city: '延边', lat: 42.0000, lon: 128.0600 },
  { name: '哈尔滨冰雪大世界', city: '哈尔滨', lat: 45.7800, lon: 126.5700 },
  { name: '中央大街', city: '哈尔滨', lat: 45.7710, lon: 126.6170 },
  { name: '亚布力', city: '哈尔滨', lat: 44.7000, lon: 128.6000 },
  { name: '沈阳故宫', city: '沈阳', lat: 41.7960, lon: 123.4550 },
  { name: '星海广场', city: '大连', lat: 38.8800, lon: 121.5900 },
  { name: '平遥古城', city: '晋中', lat: 37.2010, lon: 112.1740 },
  { name: '云冈石窟', city: '大同', lat: 40.1100, lon: 113.1200 },
  { name: '五台山', city: '忻州', lat: 39.0000, lon: 113.5900 },
  { name: '华山', city: '渭南', lat: 34.4800, lon: 110.0800 },
  { name: '兵马俑', city: '西安', lat: 34.3841, lon: 109.2785 },
  { name: '大雁塔', city: '西安', lat: 34.2186, lon: 108.9642 },
  { name: '大唐不夜城', city: '西安', lat: 34.2200, lon: 108.9600 },
  { name: '广州塔', city: '广州', lat: 23.1060, lon: 113.3240 },
  { name: '长隆', city: '广州', lat: 23.0000, lon: 113.3300 },
  { name: '世界之窗', city: '深圳', lat: 22.5360, lon: 113.9740 },
  { name: '开平碉楼', city: '江门', lat: 22.3700, lon: 112.5700 },
  { name: '丹霞山', city: '韶关', lat: 25.0300, lon: 113.7400 },
  { name: '香港迪士尼', city: '香港', lat: 22.3130, lon: 114.0410 },
  { name: '维多利亚港', city: '香港', lat: 22.2930, lon: 114.1690 },
  { name: '大三巴', city: '澳门', lat: 22.1970, lon: 113.5410 },
  { name: '日月潭', city: '南投', lat: 23.8500, lon: 120.9200 },
  { name: '阿里山', city: '嘉义', lat: 23.5100, lon: 120.8000 },
  { name: '垦丁', city: '屏东', lat: 21.9500, lon: 120.7700 }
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
    lat < -90 || lat > 90 || lon < -180 || lon > 180) {
    return null;
  }
  return { lat, lon };
}

function parseDate(dateStr: string): DateParts | null {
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

/**
 * 地点标签（按 place 坐标字符串计算）：25km 内景点优先，否则 150km 内最近城市。
 * 命中返回「城市·景点」或「城市」；坐标无效或都未命中返回空串。
 * 供「主题·城市/景点」依据与首页「地点」维度分组名共用（单一真源）。
 */
export function placeLabelOf(place: string): string {
  const point: Coordinates | null = parseCoordinates(place);
  if (point === null) {
    return '';
  }
  let poiName: string = '';
  let poiCity: string = '';
  let poiDistance: number = POI_MATCH_RADIUS_KM;
  for (const poi of POIS) {
    const distance: number = distanceKm(point, { lat: poi.lat, lon: poi.lon });
    if (distance <= poiDistance) {
      poiDistance = distance;
      poiName = poi.name;
      poiCity = poi.city;
    }
  }
  if (poiName !== '') {
    return poiCity + '·' + poiName;
  }
  let cityName: string = '';
  let cityDistance: number = CITY_MATCH_RADIUS_KM;
  for (const city of CITIES) {
    const distance: number = distanceKm(point, { lat: city.lat, lon: city.lon });
    if (distance <= cityDistance) {
      cityDistance = distance;
      cityName = city.name;
    }
  }
  return cityName;
}

function cityLabelOf(photo: TravelPhoto): string {
  return placeLabelOf(photo.place);
}

function resolveCityBasis(photos: TravelPhoto[]): Map<string, string[]> {
  const labels: Map<string, string[]> = new Map<string, string[]>();
  for (const photo of photos) {
    const label: string = cityLabelOf(photo);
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

function tripLabelText(start: DateParts, end: DateParts, city: string): string {
  const startText: string = start.year.toString().padStart(4, '0') + '-' +
    start.month.toString().padStart(2, '0') + '-' + start.day.toString().padStart(2, '0');
  const endText: string = end.year.toString().padStart(4, '0') + '-' +
    end.month.toString().padStart(2, '0') + '-' + end.day.toString().padStart(2, '0');
  const range: string = startText === endText ? startText : startText + ' ~ ' + endText;
  return city === '' ? range : range + ' · ' + city;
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
      const city: string = dominantCity(items, start, last);
      const label: string = tripLabelText(items[start].date, items[last].date, city);
      for (let itemIndex: number = start; itemIndex <= last; itemIndex++) {
        labels.set(items[itemIndex].photo.id, [label]);
      }
      start = index;
    }
  }
  return labels;
}

const THEME_BASES: ThemeBasis[] = [
  { id: THEME_BASIS_TRIP, resolveAll: (photos: TravelPhoto[]): Map<string, string[]> => resolveTripBasis(photos) },
  { id: THEME_BASIS_CITY, resolveAll: (photos: TravelPhoto[]): Map<string, string[]> => resolveCityBasis(photos) },
  {
    id: THEME_BASIS_HOLIDAY,
    resolveAll: (photos: TravelPhoto[]): Map<string, string[]> => resolveHolidayBasis(photos)
  }
];

function compareLabels(left: string, right: string): number {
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
 * showBasisHeader 标记该依据下的第一组，供 UI 渲染依据分区标题。
 */
export function resolveThemeGroups(photos: TravelPhoto[]): PhotoGroup[] {
  const groups: PhotoGroup[] = [];
  for (const basis of THEME_BASES) {
    const labelsByPhoto: Map<string, string[]> = basis.resolveAll(photos);
    const photosByLabel: Map<string, TravelPhoto[]> = new Map<string, TravelPhoto[]>();
    for (const photo of photos) {
      const labels: string[] = labelsByPhoto.get(photo.id) ?? [];
      if (labels.length === 0) {
        addPhoto(photosByLabel, UNGROUPED_LABEL, photo);
      } else {
        for (const label of labels) {
          addPhoto(photosByLabel, label, photo);
        }
      }
    }
    const groupNames: string[] = Array.from(photosByLabel.keys());
    groupNames.sort(compareLabels);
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
