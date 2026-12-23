# Task 6：独立 View 模型（方案 B）细化方案，待用户审核后交 opencode 执行

> 隶属 `docs/plans/2026-12-21-discover-network-data-plan.md` 阶段 3。
> 前置：Task 4（HttpClient）、Task 5（DiscoverApi/DiscoverDto/CoordinateTransform）已完成。
> 用户已选 **方案 B：独立 View 模型**。
> **本任务不接真实网络请求、不改 `module.json5` 权限、不改 `DiscoverPlaces.ets` 本地数据/模型与资源、不改 `DiscoverApi`/`DiscoverDto`/`HttpClient`。** 不读取本地 AK。

## 1. 目标

引入页面唯一的展示模型 `DiscoverPlaceView`，把本地回退数据（`DiscoverPlace`，字段为 `Resource`）和远程 DTO（`DiscoverPlaceDto`，字段为字符串）统一转换到 View；`DiscoverPage` 只消费 View，不再直接依赖 `Resource` 型 `DiscoverPlace` 的展示字段，为 Task 7 远程仓库接入铺路。

## 2. 新增/修改文件

**新增：**
- `entry/src/main/ets/common/DiscoverView.ets`
  - `export class DiscoverPlaceView`
  - `export function viewFromLocal(local: DiscoverPlace, context: common.UIAbilityContext): DiscoverPlaceView`（或传 `ResourceManager`；见 §3）
  - `export function viewFromDto(dto: DiscoverPlaceDto, hotRank?: number): DiscoverPlaceView`（无 context 依赖，直接映射字符串/数字）
  - `export function resolveDistanceText(distanceMeters?: number, hotRank?: number): string`（纯函数，数字→展示文案；见 §3）
- `entry/src/ohosTest/ets/test/DiscoverView.test.ets`（纯函数测试，注册 `List.test.ets`）

**修改：**
- `entry/src/main/ets/pages/DiscoverPage.ets`
  - `DiscoverPlace` 导入改为 `DiscoverPlaceView` + `viewFromLocal`（`discoverCategoryName` 仍用于类别中文名，可保留；`discoverCategoryIcon` 由 View 的 `icon` 提供）。
  - `columnPlaces: DiscoverPlaceView[][]`、`selectedPlaces: (DiscoverPlaceView | undefined)[]`、`detailPlace: DiscoverPlaceView | undefined`；`applyColumnResult`/`selectPlace`/`openDetail` 等签名随之改；页面字段读取改用 View 字段（`place.imageUrl`/`place.name`/`place.summary`/`place.distanceText`/`place.icon`）。
  - 本地回退：仓库仍返回 `DiscoverPlace[]` 时，页面/仓库在用前经 `viewFromLocal` 转换（转换放哪层见 §4 待确认——本方案默认放页面加载函数内，仓库类型暂不改，减少本任务范围；Task 7 再把仓库切 View）。
  - 视图字段 `Text(place.name)` 等：View 的 `name/summary/distanceText` 均为 `string`；`image` 为 `ResourceStr | undefined`（本地 `Resource` 或远程 `string`），页面 `Image(place.image)` 兼容；无图走现有占位；`icon: Resource`。
- `entry/src/ohosTest/ets/test/DiscoverRepository.test.ets`：仅当 `DiscoverRepository` 签名变化时同步；**本方案仓库签名不改**，故不改该测试（除编译需要）。
- `entry/src/ohosTest/ets/test/List.test.ets`：注册 `DiscoverViewTest`。

**不改：** `DiscoverPlaces.ets`、`DiscoverRepository.ets`、`DiscoverDto.ets`、`DiscoverApi.ets`、`HttpClient.ets`、`CoordinateTransform.ets`、`module.json5`、`oh-package.json5`、`strings.json`、`DiscoverApi.test.ets`。

## 3. View 模型与转换（按此实现）

```ts
import { common } from '@kit.AbilityKit';
import { DiscoverCategory, DiscoverPlace, discoverCategoryIcon } from './DiscoverPlaces';
import { DiscoverPlaceDto } from './DiscoverDto';

export class DiscoverPlaceView {
  readonly id: string;
  readonly name: string;
  readonly summary: string;
  readonly category: DiscoverCategory;
  readonly icon: Resource;
  readonly distanceText: string;
  readonly image?: ResourceStr;
  readonly distanceMeters?: number;
  readonly hotRank?: number;
  constructor(...) { ... }
}

/** 本地 DiscoverPlace（Resource 字段）→ View：用 context.resourceManager.getStringSync(res.id) 取文案。 */
export function viewFromLocal(local: DiscoverPlace, context: common.UIAbilityContext): DiscoverPlaceView;

/** 远程 DTO → View：字符串直接使用；imageUrl 作为 image；hotRank 可选。 */
export function viewFromDto(dto: DiscoverPlaceDto, hotRank?: number): DiscoverPlaceView;

/** 距离/热度文案（纯函数）：distanceMeters→「距你约 500 米 / 1 公里 / 1.5 公里」；hotRank→「城市热度第 N 位」。 */
export function formatDistanceText(distanceMeters?: number): string;
export function formatHotRankText(hotRank?: number): string;
```

说明：
- 本地 `name/summary/distance` 为 `Resource`，需 `context.resourceManager.getStringSync($r(...).id)` 或直接传 `Resource`；**建议 View 的 `name/summary/distanceText` 采用 `ResourceStr`**（`Resource | string`）以保留本地带参资源（如 `discover_hot_rank` 含 `%d`）的显示能力，避免只能同步取纯字符串导致 `%d` 无法展开；但需统一页面 `Text()` 可接受；`ResourceStr` 在 ArkTS 中可用。**这是本方案需你确认的点**（见 §5）。
  - 若统一为 `string`：`viewFromLocal` 用 `getStringSync(res.id, ...args)`；`discover_hot_rank` 需传参。
  - 若用 `ResourceStr`：`viewFromDto` 的字符串与 `viewFromLocal` 的 `Resource` 都保留，页面 `Text(place.name)` 兼容；但“纯字符串展示”目标弱化。
- 默认建议：**View 展示字段用 `string`**，`viewFromLocal` 用 `context.resourceManager.getStringSync(res.id, ...)` 转文案（`discover_distance_*` 不带参，`discover_hot_rank` 带 `%d` 需传 `hotRank`）；`image` 用 `ResourceStr | undefined`。请确认。
- `viewFromDto` 的 `distanceText` 由 `formatDistanceText(dto.distanceMeters)` 生成；`hotRank` 文案由 `formatHotRankText(hotRank)`；`summary` = `dto.summary ?? ''`；`icon` = `discoverCategoryIcon(dto.category)`；`image` = `dto.imageUrl`。
- `formatDistanceText`：按现有资源语义（500/600/800m、1/1.5/2/3/4/5/6km 以「距你约 X 米/公里」显示）；**是否沿用 `discover_distance_*` 资源或新增通用格式化函数**：本方案用**纯函数拼接**（不新增资源键）：「距你约 500 米」「距你约 1 公里」「距你约 1.5 公里」；≥1000 米按公里 1 位小数（去尾 .0）；<1000 米按米整数。**如你要求与现有资源完全一致，需确认**。
- `viewFromLocal` 的 `distanceText`：本地 `distance` 已是 `Resource`（内置特定文案），用 `getStringSync` 取文案即可；`hotRank` 不需要（本地已带）。
- 空列表：View 数组为空，页面保留现有空态 `emptyPlaceholder`。

## 4. 页面改造点（明确范围）

- 类型替换：`columnPlaces`、`selectedPlaces`、`detailPlace`、`applyColumnResult`、`selectedPlaceOf`、`selectPlace`、`openDetail`、`placeItem` 的 `place` 参数、`heroCard`/`detailPage` 的循环变量 → `DiscoverPlaceView`。
- `loadColumn`：`const localPlaces = await loadDiscoverColumn(index, revision)` → `const places = localPlaces.map(p => viewFromLocal(p, context))`；context 取 `this.getUIContext().getHostContext()`（需判空；若取不到 context，本地数据如何降级**待确认**：保留原 `DiscoverPlace` 直接展示会类型不兼容；可退回空列表）。
- `loadInitialColumn`：同理。
- `applyDiscoverColumnLoad` 目前签名用 `DiscoverPlace[]`；**本任务不改仓库签名**，页面可对本地 `DiscoverPlace[]` 先转换为 View 后再应用选中逻辑，或在页面新建 View 版 apply（不改仓库）。**方案默认：页面把仓库返回的本地数组映射为 View 后再调用现有 `applyDiscoverColumnLoad` 的 View 版（在 `DiscoverView.ets` 新增 `applyDiscoverViewLoad`，签名为 View 数组，逻辑复用 `resolveSelectedPlaceId`）**；不改 `DiscoverRepository`。
  - 需在 `DiscoverView.ets` 增加 `applyDiscoverViewLoad(current: DiscoverPlaceView[], currentSelectedId: string|undefined, next: DiscoverPlaceView[], requestId, latestRequestId): DiscoverViewApplyResult`（与仓库同名逻辑，避免跨层改签名；也可直接复用 `applyDiscoverColumnLoad` 泛型不可用，故新增）。
- 页面中的 `discoverCategoryName(place.category)` 保留（`DiscoverPage` 仍用）。
- 保留所有布局/样式/交互（hero、网格、详情、空态、刷新、选中）；不改卡片结构、不新增文案资源。
- `Image(place.image)` 现在 `place.image` 为 `ResourceStr | undefined`；`.alt($r('app.media.discover_riverside'))` 保留。
- `ForEach` key 用 `place.id` 不变。

## 5. 用户确认（2026-12-21，按推荐执行）

1. View 展示字段统一用 **`string`**；`viewFromLocal` 用 `context.resourceManager.getStringSync(res)` 转文案；`image` 为 `ResourceStr | undefined`；`icon` 为 `Resource`（`discoverCategoryIcon(category)`）。
2. 距离/热度文案用**纯函数拼接**：`formatDistanceText`（<1000m → 「距你约 N 米」；≥1000m → 「距你约 X 公里」，最多 1 位小数、去掉 `.0`；缺省/非法 → ''）；`formatHotRankText`（「城市热度第 N 位」；缺省/非法 → ''）。不新增资源键。
3. 本地→View 转换放**页面**（不改 `DiscoverRepository` 签名）；`DiscoverView.ets` 另提供 View 版 `applyDiscoverViewLoad`（复用 `resolveSelectedPlaceId` 的逻辑），页面用它应用结果；仓库返回的本地 `DiscoverPlace[]` 先在页面映射成 View。
4. 取不到 `context` 时降级为**空列表**（保留现有空态占位）。
5. `summary` 缺失时 View 中为 `''`（页面仍渲染该行）。

## 6. 待你确认

（无；以上 5 项已按推荐确认。）

## 6. 测试

- `DiscoverView.test.ets`（纯逻辑，不发网络、不依赖 UI context 的部分）：
  - `formatDistanceText`：500→「距你约 500 米」、1000→「距你约 1 公里」、1500→「距你约 1.5 公里」、0/未定义→''（按实现）；
  - `formatHotRankText`：1→「城市热度第 1 位」、未定义→''；
  - `viewFromDto`：字符串映射、summary 缺省 ''、category 图标映射、distanceText/hotRank、imageUrl 映射；
  - `applyDiscoverViewLoad`：过期不覆盖、最新应用并按 id 保留/回退首项、空列表清选中（与仓库测试逻辑一致）。
  - `viewFromLocal` 需要 `Resource`/context（若用 `getStringSync`），可在单测中跳过或用 mock 说明；若不可测，至少由页面实机验证。
- 注册 `List.test.ets`。
- 构建 ohosTest HAP 与主 HAP（RUNBOOK 绝对路径命令）→ `exit=0`；设备可用则安装运行 `DiscoverViewTest` 并汇报；不可用记未验证。
- 主 App 实机验证（设备可用）：发现页两栏加载/切换/选中/下拉与底栏双击刷新/详情浮层/空态正常；本地回退数据仍显示原中文文案。
- **不改**其它页面/组件。

## 7. 验证后

停止并汇报：改动文件、命令与原始结果、未验证项、风险。下一步 Task 7（仓库切远程 + 本城热门排序）待审核后再做。
