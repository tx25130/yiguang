# Task 8：本城热门自动获取城市（定位 → 百度逆地理编码）

> 隶属 `docs/plans/2026-12-21-discover-network-data-plan.md` 阶段 3。
> 用户需求（2026-12-21）：“做成自动，通过定位获取本城市”。
> 现有 Task 7：`local.properties` 的 `BAIDU_CITY` 为可选配置，为空时本城热门回退本地。本任务改为：未配置 `BAIDU_CITY` 时，用定位坐标调百度逆地理编码取城市，再请求 `region=城市` 的本城热门；仍允许 `BAIDU_CITY` 覆盖。
> **用户已确认按 §2 推荐项执行（2026-12-21“按推荐”）；交 opencode 执行。**

## 1. 目标

本城热门在未配置城市时自动按当前定位获得城市名：
- 复用 `DiscoverLocation.getNearbyCoordinates`（已含权限申请/定位开关/BD-09 转换）。
- 新增百度逆地理编码请求（`https://api.map.baidu.com/reverse_geocoding/v3/`，参数 `location=lat,lng`（BD-09）、`coordtype=bd09ll`、`output=json`、`ak`）。
- 取 `result.addressComponent.city`（直辖市等特殊情况：`city` 可能为空，需回退 `province` 或 `district`——按百度返回规则处理）。
- 成功后 `sortCityHot` + `viewFromDto` 展示；失败则维持现有回退（首屏本地、刷新旧列表+Toast）。
- 城市名在会话内缓存（避免每次刷新都逆地理编码）；定位坐标也可缓存一段时间。

## 2. 已确认（2026-12-21 按推荐）

1. **逆地理编码接口（确认）**：百度 `reverse_geocoding/v3`。需在百度控制台确认 AK 已勾选“逆地理编码”服务（否则返回 240 权限错误）；若未开通，实机测试会失败并回退本地，如实记录阻塞。
2. **城市字段（确认）**：`result.addressComponent.city`；为空（省辖县/直辖市等）回退 `province`；均空则失败回退本地（推荐）。
3. **优先级（确认）**：`local.properties` 的 `BAIDU_CITY` 配置优先；未配置才自动定位取城市（推荐，保留手动覆盖）。
4. **缓存策略（确认）**：会话内存缓存城市名与最近定位坐标（不持久化，第一版不做持久化缓存）；失败不缓存（下次可重试）（推荐）。
5. **权限（确认）**：复用现有 `APPROXIMATELY_LOCATION`/`LOCATION` 权限与 `getNearbyCoordinates`，不新增权限（推荐）。
6. **坐标（确认）**：逆地理编码用已转换的 BD-09 坐标 + `coordtype=bd09ll`（推荐）。

## 3. 新增/修改文件

**新增：**
- `entry/src/main/ets/common/DiscoverGeocode.ets`
  - `buildReverseGeocodeUrl(point: GeoPoint, ak: string): string`（`reverse_geocoding/v3`，`location=lat,lng`、`coordtype=bd09ll`、`output=json`、`ak`；编码；不打印 AK/URL）
  - `parseReverseGeocodeCity(json: Object): string | undefined`（纯函数：`status===0` 且 `result.addressComponent.city` 非空；否则 `province`；都空返回 undefined）
  - `fetchCityByLocation(point: GeoPoint, ak: string): Promise<string | undefined>`（`HttpClient.requestJson` → parse）
  - 会话内存缓存：`getOrFetchCurrentCity(context, config): Promise<string | undefined>`（`BAIDU_CITY` 优先；否则缓存城市 → 无则 `getNearbyCoordinates` + `fetchCityByLocation`）
- 测试：`DiscoverGeocode.test.ets`（URL 构造、parse 正常/空 city 回退 province/status 非0、不泄露 AK）。

**修改：**
- `entry/src/main/ets/common/DiscoverRemote.ets`：`createRemoteDiscoverLoader` 的 `city_hot` 分支改为 `getOrFetchCurrentCity(context, config)`（不再只读 `config.city`，为空抛错前先尝试定位取城市）；失败仍抛错触发回退。nearby 分支不变。
- `entry/src/main/ets/pages/DiscoverPage.ets`：不改（仍按 loader 失败回退/刷新失败 Toast）。
- 文档：`docs/api/discover-places-api-contract.md` 增补逆地理编码；`docs/ai/` 同步（如事实变化）。

**不改：** `DiscoverPlaces` 本地数据、`module.json5` 权限（复用现有）、`DiscoverApi` 的 `place/v2/search`、其他页面。

## 4. 验证

- RUNBOOK §1/§3 构建主 HAP 与 ohosTest HAP（exit=0）；运行 `DiscoverGeocodeTest`（及回归相关套件）。
- 实机：有 AK 且控制台已开通“逆地理编码”服务时，清空/不配 `BAIDU_CITY`：允许定位后本城热门应显示百度返回的真实城市热门；拒绝定位或逆地理编码失败：本城热门回退本地；刷新失败 Toast 保留旧列表；日志不含 AK/URL。
- 若 AK 未开通逆地理编码（返回 240），如实记录阻塞，需用户到控制台为 AK 勾选“逆地理编码”服务后再测。

## 5. 风险

- **AK 服务权限**：现有 AK 可能未勾选“逆地理编码”；未勾选会失败（错误码 240/权限错误）→ 本城热门回退本地。需在百度控制台“应用设置”中为该 AK 勾选逆地理编码服务。
- 逆地理编码会额外消耗配额（城市名缓存可显著减少调用）。
- 直辖市/省辖县 `city` 可能为空 → 需 province 回退（已写入 parse 规则）。
- 定位权限仅内存标记；拒绝后本任务失败回退本地。
- 不在日志输出 AK/完整 URL/坐标。
