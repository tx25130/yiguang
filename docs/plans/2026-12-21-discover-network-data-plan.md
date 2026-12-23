# 发现页网络数据接入执行方案（分阶段审核 + opencode CLI 执行）

> **给执行者（opencode CLI）的说明：** 本方案按任务分阶段。**同一时间只执行“当前待审核”任务，完成后立即停止并回报**；未获得用户审核通过前，不得执行下一任务。每个任务结束后报告：改动文件、验证命令与原始结果、未验证项、风险。不要修改任务范围以外的代码、依赖、SDK/modelVersion、签名配置；不要臆造接口字段。
>
> **状态：** 阶段 3 全部任务已完成并审核通过：Task 4–8（HttpClient、DiscoverApi/DTO/坐标转换、独立 View 模型、远程接入+定位+排序+回退、本城热门按定位逆地理编码自动取城市）。Task 9 经评估已由现有 `.alt()`+无图占位与已完成测试覆盖，无新增代码需求。**阶段 4 整体回归已完成（2026-12-21）**：主 HAP/ohosTest HAP 构建 exit=0；11 个测试套件共 64 用例全部通过；check-isolation PASS；AK 泄露扫描 clean；Pura X View 安装启动 FOREGROUND。契约 v5：客户端直连百度 Place API 2.0 + 逆地理编码，AK 经 `scripts/gen-discover-config.sh` 从 `local.properties` 生成 rawfile 配置（已 gitignore），权限 `INTERNET`/`APPROXIMATELY_LOCATION`/`LOCATION`。

**Goal：** 在不破坏现有发现页体验、且不依赖未确定接口契约的前提下，为发现页建立“可替换的数据仓库 + 本地回退”骨架，并把页面改为异步刷新/状态流转；真实 HTTP 接入留作接口契约确认后的独立阶段。

**Architecture：** 保留 `common/DiscoverPlaces.ets` 本地模拟池作为回退数据源；新增 `common/DiscoverRepository.ets` 作为唯一数据出口（先返回本地数据，预留远程 provider 接口）；`DiscoverPage` 只通过仓库异步取数，复用 `RefreshableList.onRefreshAsync`、每栏独立加载/空/错误状态与请求序号防回写。真实网络层（`@kit.NetworkKit`、`INTERNET` 权限）仅在阶段 3 且用户审阅接口契约后引入。

**Tech Stack：** HarmonyOS Stage、ArkTS/ArkUI、API 26.0.0、`@ohos/hypium`（ohosTest）、Hvigor 26.0.0。不引入第三方依赖。

---

## 预检事实（已只读核对）

- 入口链：`EntryAbility -> pages/Index -> DiscoverPage`（`entry/src/main/ets/pages/Index.ets:238-244` 挂载 `DiscoverPage`，传 `bottomInset`、`scrollTopRequest`、`refreshRequest`）。
- 发现页现状：`entry/src/main/ets/pages/DiscoverPage.ets`
  - 两栏 `currentColumnIndex`（0 附近 / 1 本城市热门）、`columnRevisions: number[]`、`columnPlaces: DiscoverPlace[][]`、`selectedPlaces: (DiscoverPlace|undefined)[]`。
  - `aboutToAppear` 同步调用 `reloadColumn(0/1)`；刷新走 `RefreshableList.onRefresh`（同步），`onRefreshAsync` **未传**。
  - 刷新时 `columnRevisions[index]++` 触发 `ForEach` 重建并 `reloadColumn`；选中项按 `id` 保留，否则回退第一项。
  - `columnPlaces[index]` 为空时显示 `emptyPlaceholder()`（`discover_no_places`）；失败 Toast 仅经 `showRefreshFailed()` 显示 `discover_refresh_failed`。
  - `columnItems` 用 `ForEach([this.columnRevisions[index]], ...)` 包裹两段 ListItem（上部 hero、下部 Grid）。
- 数据现状：`entry/src/main/ets/common/DiscoverPlaces.ets`
  - `DiscoverPlace` 字段：`id: string`、`name: Resource`、`summary: Resource`、`category: DiscoverCategory`（`park|museum|landmark|scenic|food`）、`icon: Resource`、`distance: Resource`、`image?: Resource`、`distanceMeters?: number`、`hotRank?: number`。
  - `nearbyPlaces()` / `cityHotPlaces()` 返回按距离/热度升序的有序数组；`discoverPlacesForBatch(columnIndex, revision)` 每批 6 条、轮换步长 4。
  - 数据 100% 本地，`Resource` 直接绑定 `app.string.*` / `app.media.*` / `sys.symbol.*`。
- 项目无任何网络封装：`entry/src/main` 无 `@kit.NetworkKit`/`http` import；`entry/src/main/module.json5` 仅声明 `ohos.permission.MEDIA_LOCATION`，**无 `ohos.permission.INTERNET`**；`entry/oh-package.json5` 无依赖。
- 缓存现状：发现页无持久化缓存，仅组件 `@State` 内存数据。项目已有 `preferences('my_app_settings')` 模式（见 `TravelLibrary.ets:80-104`）。
- 测试现状：`entry/src/ohosTest/ets/test/` 有 `Ability.test.ets`、`ThemeRules.test.ets`、`TravelLibrary.test.ets`，均在 `List.test.ets` 注册；无本地 `entry/src/test`。
- 构建/测试命令见 `docs/ai/RUNBOOK.md` §1、§3；模型版本 `modelVersion=26.0.0`（根 `oh-package.json5`、`hvigor/hvigor-config.json5` 一致）。
- **项目不是 Git 仓库**（工作区根目录无 `.git`），本方案的任务“提交”步骤以**生成改动前快照/人工记录**替代，不执行 `git commit`。若用户后续初始化 Git，再恢复提交步骤。

**接口契约（自拟稿 v5，2026-12-21 确认百度供应商）：** 已更新 `docs/api/discover-places-api-contract.md`（AI 自拟，**待联调验证**）。已确认：**放弃自有后端、客户端直连百度地图 Place API 2.0**；服务端 AK 存本地 `local.properties` 的 `BAIDU_AK`（本地文件已加入 `.gitignore`，不写进仓库/日志）；用户接受客户端直连 AK 风险；「附近」=**客户端真实定位经纬度**（WGS-84→BD-09）+ 圆形区域检索；「本城市热门」=行政区域检索后**客户端综合排序**；允许新增 `ohos.permission.INTERNET`。契约 endpoints 仍为 `GET /v1/discover/places?column=nearby|city_hot&page=1&pageSize=6`，新增条件参数 `latitude`/`longitude`（nearby 必填）与可选 `cityCode`；响应字段同 v1（`id/name/summary/category/distanceMeters?/hotRank?/imageUrl?`），新增错误码 `42901`（第三方配额/限流）。仍待确认：第三方供应商与接口/Key、正式域名与鉴权签名方式、定位权限（`LOCATION`/`APPROXIMATELY_LOCATION`）与坐标系、定位拒绝降级、城市判定与综合推荐规则、CDN 白名单、文案格式化、未知 category 回退、page 越界、缓存等（第三方供应商暂不锁定），详见契约 §6/§7。**注意：直连第三方后 API Key 会进入客户端，需安全评审确认供应商是否允许。以下阶段 3 前置条件需用户确认上述契约与待确认项后方可细化 Task 4–9。**

---

## 阶段划分与审核门禁

| 阶段 | 内容 | 是否依赖接口契约 | 审核门禁 |
|---|---|---|---|
| 阶段 0 | 用户决策确认（回退策略、错误文案/UI 方式、是否先做异步骨架） | 否 | **用户审核通过后进入阶段 1** |
| 阶段 1 | 数据仓库层 + 模型兼容层（本地数据，纯函数可测） | 否 | 任务 1 完成 → 停下审核 |
| 阶段 2 | DiscoverPage 异步加载/刷新/状态流转/选中项保持（仍用本地回退数据） | 否 | 任务 2、3 完成 → 停下审核 |
| 阶段 3 | 真实 HTTP 接入（NetworkKit、INTERNET 权限、第三方适配、定位、DTO 映射、接口调用） | **是**（需先确认供应商与契约） | Task 4 可先行（HTTP 封装）；Task 5 起需供应商/Key；完成 → 停下审核 |
| 阶段 4 | 文档同步与整体回归 | 否 | 完成后审核 |

**阶段 0 决策记录（2026-12-21 用户确认，已生效）：**

1. 同意“阶段 1–2 先做异步骨架 + 本地回退，不引入真实网络权限/依赖”。
2. 刷新失败：**沿用现状**——保留当前列表并 Toast `discover_refresh_failed`。
3. 本地回退数据作为**默认展示（fallback）**：网络失败/不可用时回退本地数据。
4. 失败/加载文案**沿用现有资源**（`discover_refresh_failed`、`discover_no_places`），不新增资源键。
5. **`loadColumn` 失败时抛错**，由 `RefreshableList.onRefreshFailure` 统一 Toast；首屏失败回退本地数据。


---

## 文件结构（阶段 1–2 范围）

| 文件 | 动作 | 职责 |
|---|---|---|
| `entry/src/main/ets/common/DiscoverRepository.ets` | 新增 | 发现页唯一数据出口：按栏加载、聚合两栏数据源、结果类型、回退切换；不 import 页面。 |
| `entry/src/main/ets/common/DiscoverPlaces.ets` | 修改（小） | 补导出 `DISCOVER_COLUMN_NEARBY`/`DISCOVER_COLUMN_CITY_HOT` 等常量（或由 Repository 定义）；不改现有本地数据和函数行为。 |
| `entry/src/main/ets/pages/DiscoverPage.ets` | 修改 | 改为异步取数（`onRefreshAsync`）、每栏状态（加载/错误/空）、请求序号防回写；布局/交互保持不变。 |
| `entry/src/main/resources/base/element/string.json` | 修改（按阶段 0 确认） | 仅在需要新增文案时增加资源键。 |
| `entry/src/ohosTest/ets/test/DiscoverRepository.test.ets` | 新增 | 覆盖仓库：按栏取数、无效栏、回退结果、选中项 id 保留逻辑（纯函数部分）。 |
| `entry/src/ohosTest/ets/test/List.test.ets` | 修改 | 注册新测试套件。 |
| `docs/ai/PROJECT_MAP.md` 等 | 阶段 4 修改 | 仅在事实变化时更新条目与“最后核对”。 |

**阶段 3 预期新增（待契约确认后细化，不提前创建）：**
- `entry/src/main/ets/common/DiscoverApi.ets`（接口路径、参数拼装、错误码映射）
- `entry/src/main/ets/common/HttpClient.ets`（或命名经审核的公共 HTTP 封装：超时、destroy、JSON 解析、错误分类）
- `entry/src/main/ets/common/DiscoverDto.ets`（接口 DTO 与展示模型映射；字段来自确认后的契约）
- `entry/src/main/module.json5`（增加 `ohos.permission.INTERNET`，**需用户明确确认**）
- `entry/src/ohosTest/ets/test/DiscoverApi.test.ets`（DTO 映射/错误分类纯函数测试）

---

## 阶段 1：数据仓库层（本地回退 + 可替换接口）

**目标：** 建立发现页唯一数据出口；页面之外的调用方可通过同一函数拿到“每栏数据”；为后续接入远程数据保留返回结构与失败语义。**本阶段不改页面，不改网络权限。**

### Task 1：新增发现页数据仓库

**Files:**
- Create: `entry/src/main/ets/common/DiscoverRepository.ets`
- Modify: `entry/src/main/ets/common/DiscoverPlaces.ets`（仅导出已有常量/函数，如需要）
- Test: `entry/src/ohosTest/ets/test/DiscoverRepository.test.ets`
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`

**Step 1：写测试（先失败）**

在 `entry/src/ohosTest/ets/test/DiscoverRepository.test.ets` 新增 `DiscoverRepositoryTest`：

```ts
import { describe, it, expect } from '@ohos/hypium';
import {
  DISCOVER_COLUMN_NEARBY,
  DISCOVER_COLUMN_CITY_HOT,
  loadDiscoverColumn,
  resolveSelectedPlaceId
} from '../../../main/ets/common/DiscoverRepository';

export default function discoverRepositoryTest() {
  describe('DiscoverRepositoryTest', () => {
    it('loadsNearbyColumn', 0, async () => {
      const places = await loadDiscoverColumn(DISCOVER_COLUMN_NEARBY, 0);
      expect(places.length === 6).assertTrue();
    })

    it('loadsCityHotColumn', 0, async () => {
      const places = await loadDiscoverColumn(DISCOVER_COLUMN_CITY_HOT, 0);
      expect(places.length === 6).assertTrue();
    })

    it('fallsBackForUnknownColumn', 0, async () => {
      const places = await loadDiscoverColumn(99, 0);
      expect(places.length === 0).assertTrue();
    })

    it('keepsPreviousSelectionWhenPresent', 0, () => {
      const next = resolveSelectedPlaceId('id_b', ['id_a', 'id_b']);
      expect(next === 'id_b').assertTrue();
    })

    it('fallsBackToFirstWhenSelectionMissing', 0, () => {
      const next = resolveSelectedPlaceId('id_x', ['id_a', 'id_b']);
      expect(next === 'id_a').assertTrue();
    })

    it('returnsUndefinedForEmptyList', 0, () => {
      const next = resolveSelectedPlaceId('id_a', []);
      expect(next === undefined).assertTrue();
    })
  })
}
```

**Step 2：运行测试确认失败**

按 `docs/ai/RUNBOOK.md` §3（环境变量见 §0）：
```bash
export NODE_HOME=/storage/Users/currentUser/usr/local/node/24.19.0/bin
export DEVECO_SDK_HOME=/storage/Users/currentUser/usr/local/commandline-tools/26.0.0.201/sdk
export HVIGORW=/storage/Users/currentUser/usr/local/commandline-tools/26.0.0.201/hvigor/bin/hvigorw
$HVIGORW --mode module -p product=default -p module=entry@ohosTest -p buildMode=debug assembleHap
```
预期：**测试编译失败**（`DiscoverRepository` 及导出不存在）。记录原始报错。

**Step 3：最小实现**

`entry/src/main/ets/common/DiscoverRepository.ets`：

```ts
import { DiscoverPlace, discoverPlacesForBatch } from './DiscoverPlaces';

/** 发现页栏目索引：0=附近，1=本城市热门。 */
export const DISCOVER_COLUMN_NEARBY: number = 0;
export const DISCOVER_COLUMN_CITY_HOT: number = 1;

/**
 * 加载某一栏的发现数据。
 * 当前返回本地回退数据；接入远程数据时在此切换来源，页面无需感知。
 * 未知栏目返回空数组。
 */
export async function loadDiscoverColumn(columnIndex: number, revision: number): Promise<DiscoverPlace[]> {
  if (columnIndex !== DISCOVER_COLUMN_NEARBY && columnIndex !== DISCOVER_COLUMN_CITY_HOT) {
    return [];
  }
  return discoverPlacesForBatch(columnIndex, revision);
}

/**
 * 根据上一选中 id 和下一批列表解析新的选中 id：
 * 仍存在则保留，否则回退首个；空列表返回 undefined。
 */
export function resolveSelectedPlaceId(previousId: string | undefined, nextIds: string[]): string | undefined {
  if (nextIds.length === 0) {
    return undefined;
  }
  if (previousId !== undefined && nextIds.indexOf(previousId) >= 0) {
    return previousId;
  }
  return nextIds[0];
}
```

**Step 4：注册测试并运行**

- 在 `entry/src/ohosTest/ets/test/List.test.ets` 增加 `import discoverRepositoryTest from './DiscoverRepository.test'` 并调用 `discoverRepositoryTest()`。
- 构建测试 HAP（`exit=0`），并按 RUNBOOK §3 安装、运行：
```bash
hdc -t <SERIAL> install -r entry/build/default/outputs/ohosTest/entry-ohosTest-signed.hap
hdc -t <SERIAL> shell aa test -b com.example.myapplication20261215 -m entry_test \
  -s unittest OpenHarmonyTestRunner -s class DiscoverRepositoryTest -w 60
```
预期：`Tests run: 6, Failure: 0, Error: 0, Pass: 6`、`TestFinished-ResultCode: 0`。若设备锁屏报 `10106102`，记录阻塞并等待用户解锁，不猜密码、不声称通过。

**Step 5：记录改动（无 git）**
- 列出新增/修改文件及关键行；保存测试构建与执行输出到可复核日志路径。
- **停止并向用户汇报，等待审核。**

**本任务不做：** 不接网络、不改 `DiscoverPage`、不加权限、不改现有本地数据内容与排序。

---

## 阶段 2：DiscoverPage 异步加载/刷新与状态流转（仍用本地回退数据）

**目标：** 页面改用 `onRefreshAsync`，引入每栏加载中/错误状态与请求序号防回写；刷新失败保留旧数据并 Toast；首屏不清空已有数据；选中项按 id 保持（复用 `resolveSelectedPlaceId`）。

### Task 2：页面接入异步仓库加载

**阶段 0 决策（已确认，本任务必须遵守）：**
- 首屏加载失败：**回退本地数据**（本地回退数据作为默认 fallback）。
- 刷新失败：**沿用现状**——保留当前列表，Toast `discover_refresh_failed`。
- 文案：**沿用现有资源**，不新增 `string.json` 资源键。
- `loadColumn` 失败时**抛错**，由 `RefreshableList.onRefreshFailure` 统一 Toast。
- 选中项仍按 `id` 保留，不存在回退首个。

**Files:**
- Modify: `entry/src/main/ets/pages/DiscoverPage.ets`（重点：`aboutToAppear`、`reloadColumn`、`refreshableColumn`、状态字段）
- Modify: `entry/src/main/ets/common/DiscoverRepository.ets`（仅新增本地回退入口，便于页面首屏失败回退，不改 `loadDiscoverColumn` 失败抛错语义）
- 不改：`DiscoverPlaces.ets` 数据与 `RefreshableList.ets`（`onRefreshAsync` 已实现，无需改）、不新增资源键

**现状锚点（执行前复核）：**
- `DiscoverPage.ets:20-27` 为状态字段；`:38-42` `aboutToAppear`；`:80-91` `reloadColumn`；`:282-298` `refreshableColumn`。
- `RefreshableList` 已有 `onRefreshAsync` 与 `onRefreshFailure`（`entry/src/main/ets/components/RefreshableList.ets:42-46`、`:79-94`）。

**Step 1：改状态与首屏加载**

- 保留 `columnPlaces`、`selectedPlaces`、`columnRevisions`（`columnRevisions` 仍用于网格 key 重建与刷新批次，保留）。
- 新增每栏请求序号（防旧响应回写）：
```ts
private columnRequests: number[] = [0, 0]; // 每栏请求序号（防旧响应回写）
```
- `loadColumn` 失败抛错；`aboutToAppear` 改为异步触发首屏加载（`this.loadColumn(0); this.loadColumn(1);`，不阻塞 UI）。
- 首屏失败：在 `aboutToAppear` 的首屏调用处捕获异常，**回退本地数据**（调用仓库新增的 `loadLocalDiscoverColumn(index, revision)`；本地回退失败/无数据则保持空态占位）。刷新失败不走此回退（按 Step 3 抛错交 `onRefreshFailure`）。

**Step 1b：仓库新增本地回退入口**

`entry/src/main/ets/common/DiscoverRepository.ets` 新增导出（不改 `loadDiscoverColumn` 失败语义）：
```ts
/** 加载本地回退数据（仅本地池，不发起远程请求）。用于首屏失败回退。 */
export async function loadLocalDiscoverColumn(columnIndex: number, revision: number): Promise<DiscoverPlace[]> {
  if (columnIndex !== DISCOVER_COLUMN_NEARBY && columnIndex !== DISCOVER_COLUMN_CITY_HOT) {
    return [];
  }
  return discoverPlacesForBatch(columnIndex, revision);
}
```
`loadDiscoverColumn` 保持现状（当前即本地数据）；阶段 3 接入远程后其失败会抛错，由页面按上述策略处理。

**Step 2：改加载函数**

- 新增加载函数（建议名 `loadColumn(index, revision)`，`async`）：
  - `const requestId = ++this.columnRequests[index];`
  - 调用 `loadDiscoverColumn(index, revision)`（阶段 1 仓库）；**失败直接抛错**。
  - 若 `requestId !== this.columnRequests[index]` 则丢弃（旧响应防回写）。
  - 成功后：`this.columnPlaces[index] = places;`；用 `resolveSelectedPlaceId(previous?.id, places.map(p => p.id))` 的结果在 `places` 中找到新选中项（保持“按 id 保留否则首项”行为）。
  - 失败（抛错前）不覆盖已有 `columnPlaces`（保留旧数据）；由调用方处理（首屏回退本地 / 刷新交 `onRefreshFailure`）。
  - 需用 `try/catch` 或 `finally` 确保请求序号与状态逻辑正确，但**失败要重新抛出**（刷新路径需要 reject）。

**Step 3：改刷新回调**

- `refreshableColumn` 的 `onRefreshAsync` 改为：
```ts
onRefreshAsync: async (): Promise<void> => {
  this.columnRevisions[index]++;
  await this.loadColumn(index, this.columnRevisions[index]);
}
```
- 现有 `onRefreshFailure` 保持 `showRefreshFailed()`（Toast `discover_refresh_failed`）。
- 删除/停用旧同步 `onRefresh` 逻辑，避免双重触发。
- `loadColumn` 失败时**抛错**（阶段 0 已确认），由 `RefreshableList` 走 `onRefreshFailure` 统一 Toast 并收起刷新头；已有列表保留不被覆盖。

**Step 4：构建验证**

```bash
$HVIGORW --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon
```
预期：`BUILD SUCCESSFUL`、`exit=0`，`entry/build/default/outputs/default/entry-default-signed.hap` 时间戳更新。记录原始输出；失败则修到通过或记录阻塞。

**Step 5：实机验证（如设备可用）**

- 安装启动主 HAP（`devecocli run --skip-build ...` 或 RUNBOOK §2）；核对发现页两栏数据正常、切换两栏正常、hero 与网格一致。
- 实机验证失败需要设备连接/解锁；若不可用，记录“未验证”，不声称通过。
- 验证项：首次进入有加载过程不闪空；下拉刷新与底栏双击刷新正常；刷新后选中项保持；内容区双击仍不刷新；详情浮层仍可打开/关闭。

**Step 6：停止并汇报，等待审核。**

**本任务不做：** 不引入网络权限/依赖；不改布局与卡片样式；不改 `RefreshableList` 组件。

### Task 3：失败路径与空态的可验证化（阶段 0 已确认策略，按此实现）

**注入形态（用户已确认，2026-12-21）：** 在仓库层增加**可选** `loader` 参数（类型 `DiscoverColumnLoader`），默认仍用当前本地实现；不改变生产默认行为，不新增 UI、不新增资源键、不硬编码假 URL、不接真实网络。页面首屏改用仓库的回退入口，并发过期判断抽成可单测的纯函数。

**Files：**
- Modify: `entry/src/main/ets/common/DiscoverRepository.ets`
- Modify: `entry/src/main/ets/pages/DiscoverPage.ets`（仅复用仓库新导出，不改布局/交互）
- Modify: `entry/src/ohosTest/ets/test/DiscoverRepository.test.ets`（补充失败/回退/过期/选中用例）
- 不改：`DiscoverPlaces.ets`、`RefreshableList.ets`、`module.json5`、`oh-package.json5`、`string.json`

**仓库新增导出（按此实现）：**
```ts
export type DiscoverColumnLoader = (columnIndex: number, revision: number) => Promise<DiscoverPlace[]>;

/** 可选 loader；未知栏目返回空数组；loader 失败原样抛错。 */
export async function loadDiscoverColumn(columnIndex: number, revision: number,
  loader?: DiscoverColumnLoader): Promise<DiscoverPlace[]>;

export interface DiscoverColumnLoadResult {
  places: DiscoverPlace[];
  usedFallback: boolean;
}

/** 首屏加载：loader 失败时回退本地数据并标记 usedFallback=true。 */
export async function loadDiscoverColumnWithFallback(columnIndex: number, revision: number,
  loader?: DiscoverColumnLoader): Promise<DiscoverColumnLoadResult>;

export interface DiscoverColumnApplyResult {
  places: DiscoverPlace[];
  selectedId: string | undefined;
}

/** 只有 requestId === latestRequestId 才应用新列表；过期结果原样保留旧数据。 */
export function applyDiscoverColumnLoad(currentPlaces: DiscoverPlace[],
  currentSelectedId: string | undefined, nextPlaces: DiscoverPlace[],
  requestId: number, latestRequestId: number): DiscoverColumnApplyResult;
```

**Step 1：写测试（先失败）**
在 `DiscoverRepository.test.ets` 增加：
- `failingLoaderRejects`：传入 rejected loader，`loadDiscoverColumn` 应 reject（不吞异常）。
- `fallbackUsesLocalDataOnLoaderFailure`：失败 loader 下 `loadDiscoverColumnWithFallback` 返回 6 条本地数据且 `usedFallback=true`。
- `defaultLoaderDoesNotMarkFallback`：不传 loader 返回 6 条且 `usedFallback=false`。
- `staleResponseDoesNotOverwrite`：`requestId=1, latest=2` 时 `applyDiscoverColumnLoad` 返回原 `places` 与原 `selectedId`。
- `latestResponseAppliesAndKeepsSelection`：新列表含旧选中 id 时保留；不存在时回退首个。
- `emptyListClearsSelection`：`applyDiscoverColumnLoad` 对空列表返回 `places=[]`、`selectedId=undefined`。

（保持已有 6 个用例；合计 12 个。）

**Step 2：运行测试构建确认失败**（新增导出不存在，编译失败；记录原始报错）。

**Step 3：实现**
- 仓库按上面接口实现：可选 `loader` 默认走 `discoverPlacesForBatch`；未知栏目仍返回空数组。
- `DiscoverPage.loadColumn` 成功后改用 `applyDiscoverColumnLoad(this.columnPlaces[index], this.selectedPlaces[index]?.id, places, requestId, this.columnRequests[index])`，把返回的 `places`/`selectedId` 写入 `columnPlaces`/`selectedPlaces`（`selectedId` 需在 places 中查找对象，找不到则 `undefined`；保持现有选中项行为）。
- `DiscoverPage.loadInitialColumn` 改用 `loadDiscoverColumnWithFallback`，沿用已捕获的 `requestId` 做过期丢弃；本地回退也失败时保留现有/空列表（捕获异常，不崩溃）。
- 刷新路径仍走 `loadColumn`（失败抛错 → `RefreshableList.onRefreshFailure` Toast `discover_refresh_failed`、保留旧列表）。
- 不改页面布局、文案、卡片样式。

**Step 4：验证**
- 按 RUNBOOK §3 构建 ohosTest HAP（`exit=0`）并安装运行 `DiscoverRepositoryTest`，预期 `Tests run: 12, Failure: 0, Error: 0, Pass: 12`、`TestFinished-ResultCode: 0`（设备不可用/锁屏则记录阻塞，不声称通过）。
- 按 RUNBOOK §1 构建主 HAP（`BUILD SUCCESSFUL`、`exit=0`、signed HAP 时间戳更新）。
- 设备可用时安装启动，回归发现页两栏/切换/刷新/选中保持/详情浮层；失败注入的自动验证以测试用例为准，不新增生产开关。

**Step 5：停止并汇报，等待审核。**

---

## 阶段 3：真实 HTTP 接入（v4：客户端直连第三方；契约已自拟 `docs/api/discover-places-api-contract.md`，待供应商与待确认项确定后启动；Task 4–9 未执行）

**前置条件（全部满足才可开始）：**
- 接口契约：v5 已确认**百度地图 Place API 2.0、客户端直连、真实定位、本城热门客户端综合排序、允许 INTERNET**；Task 4–6 已完成。Task 7 前需确认：AK 注入方式（推荐构建前脚本生成 rawfile 配置并 gitignore）、定位权限（推荐 `APPROXIMATELY_LOCATION`+`LOCATION`，新增 reason 字符串）、定位拒绝降级（推荐首屏回退本地数据、刷新保留旧列表并 Toast）、本城热门城市来源（推荐 `local.properties` 配置默认城市名，留空则本地回退）。
- `ohos.permission.INTERNET` 已获用户允许；定位权限（`LOCATION`/`APPROXIMATELY_LOCATION`）与降级策略仍需确认。
- **Task 4 可先行（不依赖第三方供应商）**：HTTP 封装、错误分类、超时、超时/配额退避骨架；Task 5 起的第三方字段映射与真实请求需先确定供应商/Key。
- 用户确认失败/空态 UI 与缓存策略（当前沿用：首屏失败回退本地、刷新失败保留旧列表并 Toast `discover_refresh_failed`、不新增资源键、第一版不做持久化缓存）。

**届时细化任务（v4 客户端直连；仅列骨架，不提前写死第三方字段）：**
- Task 4：新增 `HttpClient` 封装（系统 `@kit.NetworkKit` `http.createHttp()`；`connectTimeout`/`readTimeout`、`destroy()` 在 finally、HTTP 状态与业务错误码分类、JSON 解析失败处理、不得记录敏感信息/Key/坐标明文）。**不依赖具体供应商，可先做。已细化至 `docs/plans/2026-12-21-task4-http-client.md`（用户已确认可执行）；本任务只建封装 + 纯逻辑测试，不接页面/仓库、不改 module.json5、不写真实 URL/Key。**
- Task 5：新增 `DiscoverApi`（百度适配层）+ DTO 映射 + `CoordinateTransform`（WGS-84→BD-09）。**已细化至 `docs/plans/2026-12-21-task5-discover-api.md`；待用户确认接口版本/scope/类别映射/排序/分页等 7 项后交 opencode 执行。**
- Task 6：`Resource` vs string 展示模型改造——**用户已选方案 B：独立 View 模型**（详情见 `docs/plans/2026-12-21-task6-view-model.md`）。新增 `DiscoverPlaceView` 与本地/远程→View 的纯转换函数，`DiscoverPage` 只认 View；`DiscoverPlaces.ets` 本地模型/资源保持不动。
- Task 7：远程数据接入（配置+权限+定位+页面远程加载+本城热门排序+回退）；详见 `docs/plans/2026-12-21-task7-remote-integration.md`。
- Task 8（定位/权限已在 Task 7 实现）：本城热门自动取城市——`local.properties` 的 `BAIDU_CITY` 优先，未配置时用定位坐标调百度逆地理编码（`reverse_geocoding/v3`）取 `addressComponent.city`（空则 `province`），会话缓存；失败回退本地。详见 `docs/plans/2026-12-21-task8-reverse-geocode-city.md`。
- Task 9：远程图片在 `DiscoverPage` 的加载失败占位/alt 处理；测试（DTO 映射/错误分类/排序纯函数 + 手动失败场景）、文档同步（`PROJECT_MAP/SCOPE/RUNBOOK/COMPONENT_INDEX` 与最后核对日期）。

**注意：** 当前 `DiscoverPlace` 的 `name/summary/distance` 为 `Resource`，远程字符串无法直接赋值；阶段 3 的 Task 6 必须完成展示模型改造，且需审核采用哪种方案（联合类型 / 独立 View 模型 / 统一展示函数）。v4 直连第三方时，**API Key 管理与供应商条款合规**需在安全评审中确认（供应商是否允许客户端 Key、是否需签名）。

---

## 阶段 4：文档同步与回归

- 仅当行为事实变化时更新 `docs/ai/PROJECT_MAP.md`、`docs/ai/SCOPE.md`、`docs/ai/RUNBOOK.md`、`docs/ai/COMPONENT_INDEX.md` 对应条目与“最后核对”日期。
- 跑 `bash scripts/check-isolation.sh`；按 RUNBOOK §1 构建主 HAP；按 §3 三步跑相关 ohosTest；设备可用时安装启动核对。
- 汇报改动文件、验证命令与结果、未验证项。

---

## 风险与约束

1. **接口契约**：自拟稿 v4 `docs/api/discover-places-api-contract.md` 已确认**放弃自有后端、客户端直连第三方**及真实定位/综合推荐/第三方 CDN/允许 INTERNET；但第三方供应商与接口/Key、正式 Base URL、鉴权与签名方式、定位权限项与坐标系、定位拒绝降级、城市判定与综合推荐规则、CDN 白名单、文案格式化、未知 category 回退、page 越界、缓存等仍为**待确认**；未确认前不得接入或联调。**直连第三方时 API Key 进入客户端存在泄露风险，需供应商条款与安全评审确认。**
2. **权限红线**：当前无 `INTERNET`；`docs/ai/SCOPE.md` 明确“网络请求、权限申请”为默认不做，加权限必须经用户明确确认。不得复用 `MEDIA_LOCATION` 表示实时定位。
3. **不是 Git 仓库**：无法 `git commit`/回滚靠版本控制；每个任务前需保留改动前文件备份（例如复制到工作区外的临时目录，不得写入 `entry/build`），或由用户建立 Git 后再执行。
4. **模型不兼容**：`DiscoverPlace` 的 `Resource` 字段与接口字符串不兼容，阶段 3 前须完成展示模型方案审核。
5. **刷新体验**：刷新不得清空已有列表；异步返回需防旧响应覆盖新响应（请求序号）。
6. **图片**：远程图片走第三方 CDN，需加载失败占位、域名白名单（待确认）；当前仅本地 `app.media.*`。
7. **构建/测试环境**：需按 RUNBOOK §0 设置 `NODE_HOME`/`DEVECO_SDK_HOME`/`HVIGORW`，使用绝对路径 `$HVIGORW`；设备锁屏会致 `aa start`/`aa test` 报 `10106102`，不能声称通过。
8. **约束**：不新增第三方依赖、页面、权限（除经确认的 `INTERNET` 与经确认的定位权限）、不改 SDK/modelVersion/签名。

---

## 回退方案

- 阶段 1–2 仅新增 `DiscoverRepository` 并改 `DiscoverPage` 调用；回退时恢复 `DiscoverPage` 原同步 `reloadColumn`/`onRefresh`，删除 `DiscoverRepository.ets` 与测试文件，撤销 `List.test.ets` 注册即可（改动前先备份文件）。
- 阶段 3 回退：通过 `DiscoverRepository` 的开关/回退数据源切回本地数据；必要时移除 `DiscoverApi`/`HttpClient` 调用、`INTERNET`/定位权限，并撤回客户端内的第三方 Key。
- 每个阶段完成并审核通过后再进入下一阶段，避免一次性大改动难以回滚。

---

## 验收清单（按阶段；本次仅生成方案，未执行）

**阶段 1**
- [ ] `DiscoverRepository.ets` 新增，导出 `DISCOVER_COLUMN_NEARBY/CITY_HOT`、`loadDiscoverColumn`、`resolveSelectedPlaceId`。
- [ ] `DiscoverRepositoryTest` 已注册；按 RUNBOOK §3 三步实机通过（或记录阻塞，不得声称通过）。
- [ ] 构建测试 HAP `exit=0`。
- [ ] 未改页面/未加网络权限/未加依赖。

**阶段 2**
- [ ] `DiscoverPage` 首屏/刷新均走异步仓库；`onRefreshAsync` 已使用。
- [ ] 刷新失败保留旧数据、收起刷新头、Toast 失败提示；旧响应不覆盖新数据。
- [ ] 选中项按 id 保持，不存在回退首项；两栏数据/hero/网格/详情浮层/空态行为不回归。
- [ ] 主 HAP 构建 `BUILD SUCCESSFUL`、`exit=0`、signed HAP 时间戳更新。
- [ ] 设备可用时安装启动并核对；否则记录“未验证”。

**阶段 3（契约确认后）**
- [ ] 接口契约全文已确认并写入方案，无“未确定”字段。
- [ ] `INTERNET` 权限经用户确认；定位权限经确认并实现拒绝/失败降级。
- [ ] 第三方供应商条款允许客户端 Key/直连；Key 不硬编码进仓库且日志不输出。
- [ ] 超时/取消/`destroy()`/JSON 解析/HTTP 状态与业务错误码均有处理；不输出敏感信息。
- [ ] 远程字段映射、未知分类回退、远程图片失败占位；刷新失败按确认策略处理。
- [ ] 新增测试注册并运行；文档同步且“最后核对”日期更新；`check-isolation.sh` 通过。

**通用**
- [ ] 每任务完成后停下等待用户审核，未擅自执行下一任务。
- [ ] 改动文件、命令、结果、未验证项、风险均已回报。