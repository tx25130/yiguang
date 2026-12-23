# Task 5：DiscoverApi 百度适配层 + DTO 映射（细化方案，待用户审核后交 opencode 执行）

> 隶属主方案 `docs/plans/2026-12-21-discover-network-data-plan.md` 阶段 3。
> 前置：Task 4（HttpClient）已完成；百度 Place API 2.0 AK 已存项目根 `local.properties` 的 `BAIDU_AK`（`.gitignore` 已忽略 `local.properties`）。
> **本任务不接页面、不改 DiscoverRepository/DiscoverPage、不改 module.json5 权限、不写死 AK。**

## 1. 范围

- 新增 `common/DiscoverApi.ets`：百度 Place API 2.0 适配层（请求构造 + 响应映射到统一 DTO）。
- 新增 DTO 模型（放 DiscoverApi.ets 或单独 `DiscoverDto.ets`，建议单独文件）。
- 新增 `common/CoordinateTransform.ets`：WGS-84 → BD-09 纯函数（客户端坐标转换）。
- 新增测试：`DiscoverApi.test.ets`、`CoordinateTransform.test.ets`，注册 `List.test.ets`。
- 不新增页面/依赖/资源键；不改 `DiscoverPlaces.ets` 的 `Resource` 展示模型（那是 Task 6）；不接 `DiscoverRepository`。

## 2. 百度 Place API 2.0 关键事实（实现依据）

- 附近：**圆形区域检索**
  `GET https://api.map.baidu.com/place/v2/search?query={q}&location={lat,lng}&radius={r}&output=json&ak={AK}&page_size={n}&page_num={p}`
  - `location` 格式 `lat,lng`（纬度在前）、BD-09 坐标；`query` 必填（分类或关键字，支持 `a$b` 多关键字）；`radius`（米，常见上限 50000，按文档）。
  - 需 `scope=2` 才返回 `detail_info` 扩展信息（如 `distance`、`type`、`tag`、`overall_rating`）；按文档确认。
- 本城热门：**行政区域检索**（`region=城市名`，或用 `location`+`radius` 的大范围检索）后客户端按综合规则排序；接口无“热门”字段。
  - 待实现确认：本城的“城市名”如何取得（客户端在未接入定位前可先用配置/默认城市；Task 8 接定位后再由定位/反地理编码得到城市）。
- 统一响应 `status`（`0` 成功）、`message`、`total`、`results[]`；与我们的统一契约 `{code,message,data:{...}}` 结构不同，需映射。

## 3. 接口设计（按此实现）

### 3.1 `DiscoverDto.ets`

```ts
export interface DiscoverPlaceDto {
  id: string;             // 百度 uid
  name: string;
  summary?: string;       // 无简介时缺省
  category: DiscoverCategory; // 映射后的五类；未知归 food/兜底
  distanceMeters?: number;
  hotRank?: number;       // 本城热门排序后生成
  imageUrl?: string;      // 百度接口通常不返回图片；缺省
}
```

（`DiscoverCategory` 复用 `DiscoverPlaces.ets` 的 `'park'|'museum'|'landmark'|'scenic'|'food'`。）

### 3.2 `CoordinateTransform.ets`

```ts
export interface GeoPoint { latitude: number; longitude: number; }
/** WGS-84 → BD-09（先 GCJ-02 再 BD-09，纯函数，可单测）。 */
export function wgs84ToBd09(lat: number, lng: number): GeoPoint;
```
- 固定公式实现；输入非法（NaN/超范围）按调用方处理或抛错（实现前定：返回原值并标记无效，避免崩溃）。
- 单测：已知参考点比对（如北京天安门 WGS-84→GCJ-02→BD-09 的预期值，用公开换算结果断言；允许 ±0.0001 误差）。

### 3.3 `DiscoverApi.ets`

```ts
export type DiscoverApiColumn = 'nearby' | 'city_hot';
export interface DiscoverApiRequest {
  column: DiscoverApiColumn;
  latitude?: number;      // nearby 必填
  longitude?: number;      // nearby 必填
  region?: string;        // city_hot 城市名（待确认来源）
  page?: number;          // 对应百度 page_num，默认 1
  pageSize?: number;      // 对应百度 page_size，默认 6
}
export interface DiscoverApiResult {
  items: DiscoverPlaceDto[];
  hasMore: boolean;
  total: number;
}
/** 构造百度请求 URL（不发起网络）。readAk 返回本地 AK。 */
export function buildBaiduPlaceUrl(request: DiscoverApiRequest, ak: string): string;
/** 解析百度响应 JSON 为统一结果；非法/status!=0 抛错（HttpError 或 DiscoverApiError）。 */
export function parseBaiduPlaceResponse(json: Object): DiscoverApiResult;
/** 网络请求：构造 URL → HttpClient.requestJson → 解析。 */
export async function fetchDiscoverPlaces(request: DiscoverApiRequest, ak: string): Promise<DiscoverApiResult>;
```

- AK **不硬编码**：`buildBaiduPlaceUrl` 由调用方传入 `ak`；`fetchDiscoverPlaces` 同样传入。Task 5 不读取 `local.properties`（读文件/构建注入在后续任务）。
- URL 构造需对 `query`/`region`/`ak` 做 encodeURIComponent；`location` 为 `${lat},${lng}`（BD-09，调用方先转换）。
- `parseBaiduPlaceResponse`：
  - `status !== 0` → 抛 `DiscoverApiError`（code/message；映射到统一错误：配额/限流归 42901 一类，待确认）。
  - `results` 为空数组 → `{items:[], hasMore:false, total:0}`。
  - 每条 `uid→id`、`name→name`、`detail_info.tag/type→category`（映射表见下）、`detail_info.distance→distanceMeters`；`summary` 可由 `address` 或 `detail_info.tag` 组合（待确认，先留缺省）。
  - `hasMore` 依据 `total > (page-1)*pageSize + results.length` 或响应字段（百度以 `total` 计算，需实现前确认）。
- **本城热门排序**：`parseBaiduPlaceResponse` 只做映射，不做排序；排序在 Task 7 仓库层/调用方按确认规则（如评分/距离/人工）做，并生成 `hotRank`。Task 5 只保证 DTO 可排序。
- 类别映射表（初稿，待你审核）：
  - 含“公园/广场/绿地/景区/风景/景点/旅游”→ `scenic` 或 `park`（按具体词再定）
  - 含“博物馆/展览/科技馆/图书馆/文化”→ `museum`
  - 含“美食/餐饮/餐厅/小吃/饭店/咖啡”→ `food`
  - 含“地标/大厦/广场/建筑/遗址”→ `landmark`
  - 其它 → `park`（兜底，或新增 `other`；当前五类固定，**需你确认未知回退哪个**）
  - 该表初稿需你确认，确定后写死在适配层常量。

### 3.4 错误映射

- `HttpError.kind==='timeout'/'network'` → 网络类失败。
- `http_status`（百度 HTTP 非 2xx）→ 失败。
- 百度 `status` 非 0（如配额/权限/参数）→ `DiscoverApiError`，`code` 保留百度原始值，message 不拼 AK。
- 所有错误不把 `ak`/完整 URL 放进 message 或日志。

## 4. 测试（纯逻辑，不发真实网络请求；不得在仓库写入真实 AK）

- `buildBaiduPlaceUrl`：附近/热门参数正确、经纬度 `lat,lng`、query/region/ak 编码、`ak` 必填校验（空 AK 抛错或调用方处理）、不打印 AK。
- `parseBaiduPlaceResponse`：正常映射 uid/name/distance/category、空 results、status 非 0 抛错、缺字段容错、未知 category 回退。
- `CoordinateTransform`：已知点转换误差、非法输入。
- `DiscoverApi` 不发起网络（`fetchDiscoverPlaces` 用 mock/注入或只测 build+parse）；真实联调放 Task 8/后续。
- 注册到 `List.test.ets`。

## 5. 验证

1. 按 RUNBOOK §3 构建 ohosTest HAP（exit=0），安装运行 `DiscoverApiTest`、`CoordinateTransformTest`（预期全部通过；设备不可用则记录未验证）。
2. 按 RUNBOOK §1 构建主 HAP（BUILD SUCCESSFUL、exit=0、signed HAP 时间戳更新）。
3. 停止并汇报。

## 7. 用户确认（2026-12-21，按建议执行）

1. 接口版本：使用 **`place/v2/search`**（Place API 2.0）。
2. **加 `scope=2`**（拿 `detail_info.distance/type/tag/overall_rating`）。
3. 类别映射（按建议）：`park/scenic` 相关词 → `park`（公园/景区/风景/景点 合并到 `park` 兜底，具体按关键词：公园/绿地/广场→park；景区/风景/景点/旅游→scenic）；`museum`：博物馆/展览/科技馆/图书馆/文化；`food`：美食/餐饮/餐厅/小吃/饭店/咖啡；`landmark`：地标/大厦/建筑/遗址；**未知类别回退 `park`**（五项固定，兜底 park）。
4. 本城热门排序规则：**Task 5 只做映射与 DTO，不做排序**；排序在 Task 7 仓库层实现（综合规则：优先 `detail_info.overall_rating` 降序，其次 `distanceMeters` 升序，再按 id 稳定），Task 7 前用户可再调整。
5. `summary`：**优先 `detail_info.tag`，缺省用 `address`，都没有则留空**（不新增资源）。
6. 分页：`page_num` 对应 `page`、`page_size` 对应 `pageSize`（默认 1/6）；`hasMore = total > (page-1)*pageSize + results.length`（按百度 `total` 计算）。
7. 坐标转换目标：**BD-09**（`wgs84ToBd09` 纯函数，先 GCJ-02 再 BD-09）。

以上已确认，交 opencode 执行 Task 5；本任务仍不接页面/仓库、不改权限/展示模型、不读取本地 AK。
