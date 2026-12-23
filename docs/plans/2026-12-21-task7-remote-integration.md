# Task 7：远程数据接入（配置注入 + 定位 + 页面远程加载 + 本城热门排序 + 回退）

> 隶属 `docs/plans/2026-12-21-discover-network-data-plan.md` 阶段 3。
> 前置：Task 4（HttpClient）、Task 5（DiscoverApi/DiscoverDto/CoordinateTransform）、Task 6（View 模型方案 B）均已完成并审核通过。
> 状态：**用户已确认按 §2 推荐项执行（2026-12-21“按推荐”+“下一步”），交 opencode 执行**。本任务新增定位权限与真实网络调用。

## 1. 目标

把发现页从「只用本地回退数据」切到「默认走百度 Place API 2.0（配置可用时），失败按已确认策略回退本地」，并接真实定位、本城热门综合排序。

## 2. 已确认决策（2026-12-21 用户“按推荐”）

1. **AK 注入方式（确认 A）**：`scripts/gen-discover-config.sh` 读取项目根 `local.properties` 的 `BAIDU_AK`（必填）和可选 `BAIDU_CITY`，生成 `entry/src/main/resources/rawfile/discover_config.json`（`{"ak":"...","city":"..."}`），并加入 `.gitignore`。脚本不打印任何 Key。未运行脚本/无配置时远程不发请求、走本地回退。
   - 说明：rawfile 会随 HAP 打包，AK 可被提取；这是客户端直连第三方方案的既定风险。
2. **权限（已确认新增）**：`module.json5` 新增：
   - `ohos.permission.INTERNET`（已确认允许）；
   - `ohos.permission.APPROXIMATELY_LOCATION` 与 `ohos.permission.LOCATION`（附近需要真实经纬度）；新增 string 资源 `reason_location` 写权限用途（文案需确认）。
   - 不改 `MEDIA_LOCATION`。
3. **定位被拒绝/失败/关闭定位开关时的降级（确认）**：
   - 首屏：「附近」远程调用失败（含定位失败）→ 回退本地数据；
   - 刷新：保留旧列表 + Toast `discover_refresh_failed`（现有语义）；
   - 权限申请时机：进入发现页首次需要附近数据时申请一次，拒绝后不再反复弹窗（本任务内用内存标记即可；跨会话不持久化）。
4. **本城热门城市来源（确认）**：`local.properties` 的 `BAIDU_CITY`（如「北京」）→ rawfile 配置；为空时 `city_hot` 远程调用抛错 → 首屏回退本地、刷新失败提示。本任务不引入反地理编码。
5. **本城热门排序规则（确认）**：第三方需要 `detail_info.overall_rating`（评分）参与排序 → `DiscoverDto` 增加 `rating?: number`、`DiscoverApi` 解析该字段（字符串转数字，非数字忽略）；排序：`rating` 降序（缺省排后）→ `distanceMeters` 升序（缺省排后）→ `id` 升序；排序后按序写入 `hotRank = 1..N`。
6. **远程分页（确认）**：`page = revision + 1`、`pageSize = 6`；翻到末尾空结果即展示现有空态（与本地轮换不同，不再循环）。
7. **附近半径/关键字（确认）**：沿用 Task 5 固定值 `radius=5000`、`query=景点`（本任务不改）。

## 3. 新增/修改文件

**新增：**
- `scripts/gen-discover-config.sh`（生成 rawfile 配置；幂等；缺 `BAIDU_AK` 时提示并退出非 0；不打印 Key）
- `entry/src/main/ets/common/DiscoverConfig.ets`
  - `interface DiscoverRemoteConfig { ak: string; city?: string }`
  - `loadDiscoverConfig(context: common.Context): Promise<DiscoverRemoteConfig | null>`（读 rawfile `discover_config.json`；缺失/空/解析失败 → null；不打印 AK）
  - `parseDiscoverConfig(text: string): DiscoverRemoteConfig | null`（纯函数，便于单测）
- `entry/src/main/ets/common/DiscoverLocation.ets`
  - `requestLocationPermissions(context: common.Context): Promise<boolean>`（`abilityAccessCtrl.createAtManager().requestPermissionsFromUser(context, ['ohos.permission.APPROXIMATELY_LOCATION', 'ohos.permission.LOCATION'])`；近似权限被授予即可用）
  - `getNearbyCoordinates(context): Promise<GeoPoint | null>`：`geoLocationManager.isLocationEnabled()` 检查 → `getCurrentLocation`（`SingleLocationRequest`，`PRIORITY_ACCURACY`，超时 5000ms）→ `wgs84ToBd09` 转换；任何失败返回 null。
- `entry/src/main/ets/common/DiscoverSort.ets`
  - `sortCityHot(items: DiscoverPlaceDto[]): DiscoverPlaceDto[]`（按 §2.5 规则返回新数组并赋 `hotRank`；纯函数）
- 测试：`DiscoverConfig.test.ets`（parse 纯函数）、`DiscoverSort.test.ets`（排序规则）、`DiscoverRepositoryView.test.ets`（View loader 回退/失败语义，或并入现有测试文件）

**修改：**
- `.gitignore`：加 `entry/src/main/resources/rawfile/discover_config.json`
- `entry/src/main/module.json5`：加 §2.2 权限（INTERNET 无 reason；定位两项带 reason + usedScene）
- `entry/src/main/resources/base/element/string.json`：加 `reason_location`（文案确认后写）
- `entry/src/main/ets/common/DiscoverDto.ets`：加 `rating?: number`
- `entry/src/main/ets/common/DiscoverApi.ets`：解析 `detail_info.overall_rating` → `rating`（仅数字/数字字符串且有限时赋值）；不改现有测试预期
- `entry/src/main/ets/common/DiscoverRepository.ets`：新增（不改现有本地函数与测试）：
  - `export type DiscoverViewLoader = (columnIndex: number, revision: number) => Promise<DiscoverPlaceView[]>`
  - `loadLocalDiscoverColumnView(columnIndex, revision, context): Promise<DiscoverPlaceView[]>`（本地→View）
  - `loadDiscoverColumnView(columnIndex, revision, context, loader?): Promise<DiscoverPlaceView[]>`（有 loader 用 loader，否则本地 View）
  - `loadDiscoverColumnViewWithFallback(columnIndex, revision, context, loader?): Promise<{ places: DiscoverPlaceView[]; usedFallback: boolean }>`（loader reject → 本地 View）
  - `createRemoteDiscoverLoader(context, config): DiscoverViewLoader`：nearby 需定位坐标（失败抛错）、city_hot 需 city（为空抛错）；调用 `fetchDiscoverPlaces`；city_hot 结果经 `sortCityHot`；DTO → View 用 `viewFromDto`；`page = revision + 1`、`pageSize = 6`
  - 注意避免循环依赖：`DiscoverRepository` 引用 `DiscoverView`（DiscoverView 已 import `resolveSelectedPlaceId` from DiscoverRepository，会产生循环 import）。**实现时把 `resolveSelectedPlaceId` 留原处，或把 View loader 放新文件 `DiscoverRemote.ts`**（建议后者：`common/DiscoverRemote.ts` 承载 View loader 与 remote loader，依赖 DiscoverApi/DiscoverView/DiscoverRepository/DiscoverLocation/DiscoverConfig），`DiscoverRepository` 不改。
- `entry/src/main/ets/pages/DiscoverPage.ets`：
  - `aboutToAppear`：`loadConfigAndStart()`（config → 构建 remote loader；无 config → 本地），再 `loadInitialColumn(0/1)`
  - `loadColumn` / `loadInitialColumn` 改走 View loader 路径（有 remote loader 用 remote，否则本地 View）
  - 保留：`onRefreshAsync`（失败走 `onRefreshFailure` Toast、保留旧列表）、请求序号、选中项保持、空态、详情浮层、`getStringSync` 的 View 逻辑
  - 不新增页面、不改布局样式

**不改：** `DiscoverPlaces.ets` 数据/资源、`HttpClient.ets`、`CoordinateTransform.ets`、`DiscoverView.ets`（除必要的导出复用）、`oh-package.json5`、SDK/modelVersion/签名。

## 4. 验证

1. RUNBOOK §1 构建主 HAP（`exit=0`、signed HAP 时间戳更新）；§3 构建 ohosTest HAP（`exit=0`）。
2. 实机（Pura X View）：
   - 运行 `bash scripts/gen-discover-config.sh`（读取 `local.properties`）→ 构建安装 → 首次进入发现页出现定位权限弹窗；允许后附近显示百度返回的真实地点；切换本城市热门（需 `BAIDU_CITY`）显示排序结果；
   - 拒绝定位 / 关闭定位开关：附近首屏回退本地数据；刷新保留旧列表并 Toast；
   - 远程失败（可临时改 AK 为错误值或断网）：首屏回退本地、刷新保留旧列表 + Toast；
   - 检查日志不含 AK/完整 URL。
   - 若无法操作定位权限/断网场景，如实记录未验证。
3. `bash scripts/check-isolation.sh` PASS。
4. 停止并汇报：改动文件、命令与原始结果、未验证项、风险。

## 5. 风险（实现时注意）

- **循环 import**：`DiscoverView.ets` 已 import `DiscoverRepository` 的 `resolveSelectedPlaceId`；remote loader 放新文件 `DiscoverRemote.ts`，避免 `DiscoverRepository ↔ DiscoverView` 互相 import。
- `getCurrentLocation` 权限：需要 `APPROXIMATELY_LOCATION`（精确权限依赖它）；`LOCATION` 未授予时可用模糊位置（精度 ~5km），文档说明精确位置需要两者。
- 权限被拒后不要循环弹窗；本任务只用内存标记。
- 百度配额（个人约 200/天）→ 刷新会消耗配额；本任务不做节流/缓存（已确认第一版不做持久化缓存）。
- rawfile 配置含 AK，必须 gitignore；脚本与日志不得输出 AK。
- `overall_rating` 在百度响应中是字符串（如 `"4.5"`），解析需容错。
- 本任务把发现页默认切到远程（有配置时）；这是行为变化，需用户确认。
