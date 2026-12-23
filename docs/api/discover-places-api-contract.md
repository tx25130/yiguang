# 发现页接口契约（自拟稿 v5：百度地图 Place API + 真实定位）

> 状态：**基于现有项目模型与用户已确认的数据来源方向自拟，待联调验证**。本文档不是外部方提供的真实接口说明；供应商、真实地址、鉴权与错误码仍需确认后落代码。未确认前不得写死到代码或宣称已联调。
>
> 最后核对：2026-12-21（v5 + Task 8：用户确认第三方供应商为**百度地图开放平台**，客户端直连其 Place API 2.0 与逆地理编码 `reverse_geocoding/v3`，服务端 AK 存本地 `local.properties` → 构建前用 `scripts/gen-discover-config.sh` 生成 rawfile 配置；Task 7 已实现远程加载/定位/排序/回退，Task 8 已实现未配置 `BAIDU_CITY` 时按定位逆地理编码自动取城市）

## 0. 已确认方向（2026-12-21 用户确认）

| 项 | 结论 |
|---|---|
| 数据来源 | **百度地图开放平台 Place API 2.0（地点检索）**，客户端直连；服务端 AK 存项目根 `local.properties`（`BAIDU_AK`，已加入 `.gitignore`） |
| 「附近」 | **真实定位坐标**：客户端获取当前经纬度后传给接口，按附近查询 |
| 「本城市热门」 | 按**综合推荐**返回（排序/聚合规则由第三方接口返回顺序或客户端适配层定义，客户端按返回顺序展示，不自算热度） |
| 图片 | **第三方 CDN** 允许，`imageUrl` 为 HTTPS 地址 |
| 网络权限 | 允许新增 `ohos.permission.INTERNET` |
| 接入架构 | **不建自有后端适配层**；客户端直接请求百度接口。`DiscoverApi` 适配层把百度响应映射到本契约统一 DTO；使用百度 Place API 2.0（圆形区域检索 / 行政区域检索） |

已确认（2026-12-21 更新）：**放弃自有后端适配层**，客户端直连**百度地图 Place API 2.0**；服务端 AK 已存入本地 `local.properties` 的 `BAIDU_AK`（`.gitignore` 已忽略 `local.properties`）；坐标由客户端完成 WGS-84 → BD-09 转换；附近用圆形区域检索，本城热门用行政区域检索后按客户端综合规则排序；用户确认接受客户端直连服务端 AK 的暴露风险。

仍待确认：定位权限项（`LOCATION`/`APPROXIMATELY_LOCATION`）与定位拒绝降级、本城热门的综合推荐具体排序规则、百度 type/tag → 项目 `category` 映射表、分页参数（`page_num`/`page_size`）、远程图片处理、文案格式化、未知 category 回退、缓存。

## 1. 范围与约定

- 用途：为发现页两栏「附近 / 本城市热门」提供推荐地点列表（客户端适配层统一契约，内部直连第三方接口）。
- 客户端：HarmonyOS Stage 应用 `entry`（ArkTS/ArkUI，API 26.0.0）。
- 协议：HTTPS，JSON，UTF-8。
- 版本：客户端适配层统一契约路径前缀 `/v1`（实际第三方路径由 `DiscoverApi` 映射）。
- Base URL：`https://discover.example.com`（**正式地址待确认**；仅占位示例，实现对第三方接口的适配层；具体供应商确定后替换为真实域名/路径，代码中不写死）。
- 数据提供方：**百度地图开放平台 Place API 2.0**（客户端直连；**已放弃自有后端适配层**）。
  - **已确认架构（v5）**：客户端 `DiscoverApi` 适配层负责百度接口的请求构造（坐标转换 WGS-84→BD-09、参数拼装、AK 注入）、响应映射（`status/results` → 统一 DTO、字段提取、类别映射）与错误码映射。不建自有后端；服务端 AK 从本地配置读取（不硬编码），用户已接受客户端直连 AK 的风险。
  - 供应商解耦由客户端适配层承担：更换供应商时改 `DiscoverApi` 与配置，`DiscoverPage`/DTO 契约尽量保持不变。
  - 百度接口的限流与配额直接由客户端触发；需做客户端节流/退避，避免耗尽配额。
- 鉴权：百度 Place API 2.0 使用查询参数 `ak`（服务端 AK）；AK 存放在项目根 `local.properties` 的 `BAIDU_AK`，运行时注入；客户端不得在日志中输出 Key。
- 权限：
  - `ohos.permission.INTERNET`（已确认允许新增；接入时加入 `module.json5`）。
  - 定位权限：`ohos.permission.LOCATION` / `ohos.permission.APPROXIMATELY_LOCATION`（**待确认是否两者都要**）；获取当前经纬度前需用户授权，拒绝后需降级（**待确认**：显示空态/提示，或回退本地示例数据）。
- 定位：客户端上传当前经纬度用于「附近」，并在未配置 `BAIDU_CITY` 时用于逆地理编码自动取「本城市热门」城市；不要求账号。

## 2. 端点

### 2.1 获取发现页栏目推荐

```http
GET /v1/discover/places
```

**Query 参数：**

| 参数 | 类型 | 必填 | 说明 | 示例 |
|---|---|---|---|---|
| `column` | string | 是 | 栏目：`nearby`（附近）或 `city_hot`（本城市热门） | `nearby` |
| `latitude` | number | 条件必填 | 当前纬度（WGS-84；若第三方要求 GCJ-02，由客户端适配层转换）；`column=nearby` 时必填 | `39.9042` |
| `longitude` | number | 条件必填 | 当前经度；`column=nearby` 时必填 | `116.4074` |
| `cityCode` | string | 否 | 城市编码（如行政区码），用于「本城市热门」；缺省由客户端适配层按坐标反查/第三方按坐标定位城市（**待确认**） | `110000` |
| `page` | integer | 否 | 批次/页码，从 `1` 开始，默认 `1` | `1` |
| `pageSize` | integer | 否 | 每批条数，默认 `6`，最大 `20` | `6` |

说明（v4：本端口为客户端适配层对外的统一契约，内部映射到具体第三方接口）：
- 「附近」：客户端把定位得到的经纬度传给适配层/第三方接口；对方按距离/综合推荐返回，并按距离升序（综合权重见待确认）。
- 「本城市热门」：第三方接口按**综合推荐**返回（或客户端适配层对第三方结果做轻量映射/排序），客户端不展示第三方原始热度；规则需在实现前确认。`latitude`/`longitude`、`cityCode` 是否传给该栏由第三方接口决定。
- 刷新=客户端将 `page` 递增后重新请求；第三方对超出末尾的 `page` 可能返回空列表或报错，需按确认规则处理（见 §4）。
- 客户端不做本地轮换排序。
- 坐标系：客户端定位输出需确认（HarmonyOS 定位通常为 WGS-84）；第三方地图（如高德/腾讯）多用 GCJ-02，需在**客户端适配层**转换（**待确认**）。

**请求示例（附近）：**

```http
GET /v1/discover/places?column=nearby&latitude=39.9042&longitude=116.4074&page=1&pageSize=6
Accept: application/json
```

**请求示例（本城市热门）：**

```http
GET /v1/discover/places?column=city_hot&cityCode=110000&page=1&pageSize=6
Accept: application/json
```

**成功响应（适配层统一后的响应；具体第三方响应由客户端适配层映射）：`200 OK`，`Content-Type: application/json`**

```json
{
  "code": 0,
  "message": "ok",
  "data": {
    "column": "nearby",
    "page": 1,
    "pageSize": 6,
    "total": 20,
    "hasMore": true,
    "items": [
      {
        "id": "poi_123456",
        "name": "河岸公园",
        "summary": "沿河步道适合散步，傍晚可以看日落。",
        "category": "park",
        "distanceMeters": 500,
        "hotRank": null,
        "imageUrl": "https://cdn.example.com/discover/riverside.jpg"
      }
    ]
  }
}
```

**字段说明：**

| 字段 | 类型 | 必填 | 说明 |
|---|---|---|---|
| `code` | integer | 是 | 业务码，`0` 表示成功；非 `0` 视为业务失败（错误码见 §3） |
| `message` | string | 是 | 可读状态信息；客户端不直接展示给用户，用于日志 |
| `data` | object | 是 | 成功时的数据体 |
| `data.column` | string | 是 | 回显栏目：`nearby` / `city_hot` |
| `data.page` | integer | 是 | 当前页 |
| `data.pageSize` | integer | 是 | 每页条数 |
| `data.total` | integer | 是 | 总条数（仅信息用途） |
| `data.hasMore` | boolean | 是 | 是否还有下一批 |
| `data.items` | array | 是 | 推荐列表，可为空数组 |
| `items[].id` | string | 是 | 稳定唯一标识（如第三方 POI id 加来源前缀），客户端用于选中态保持与列表 key |
| `items[].name` | string | 是 | 名称，展示文本 |
| `items[].summary` | string | 否 | 摘要/简介，展示文本（客户端两行截断）；第三方无简介时可由适配层留空 |
| `items[].category` | string | 是 | 类别：`park` / `museum` / `landmark` / `scenic` / `food`，或客户端适配层映射后的值；未知值由适配层归入兜底（**待确认**） |
| `items[].distanceMeters` | integer | 否 | 距离（米），仅附近栏使用；由第三方接口按传入坐标计算（适配层透传/换算）；`null`/缺省时客户端不显示距离文案 |
| `items[].hotRank` | integer | 否 | 综合推荐排名（1 起），仅热门栏使用；`null`/缺省时不显示热度文案 |
| `items[].imageUrl` | string | 否 | 第三方 CDN 图片 URL（HTTPS）；缺省或加载失败时客户端显示占位图 |

**类别与图标映射（客户端固定映射，不由接口返回图标）：**

| category | 中文名 | 图标（系统符号，现有实现） |
|---|---|---|
| `park` | 公园 | `sys.symbol.leaf_fill` |
| `museum` | 博物馆 | `sys.symbol.building_fill` |
| `landmark` | 地标 | `sys.symbol.flag_fill` |
| `scenic` | 景区 | `sys.symbol.mountain_2_fill` |
| `food` | 美食 | `sys.symbol.fork_knife_fill` |

### 2.2 空结果

当某栏目暂无数据（如第三方无结果），或 `page` 超出范围：返回 `200`、`code=0`，`items: []`、`total=0`、`hasMore=false`。客户端显示现有空态（`discover_no_places`）。

### 2.3 定位不可用/被拒绝

- 客户端未授权定位或定位失败时：**不请求** `nearby` 的远程接口（或按确认后的降级策略请求），按阶段 0 确认的失败策略处理（首屏回退本地数据 / 刷新保留旧数据并提示）。具体降级与提示文案**待确认**，且不新增资源键除非确认。

### 2.4 本城热门自动取城市（百度逆地理编码，Task 8 实现）

`city_hot` 的 `region` 城市名来源优先级：`config.city`（`local.properties` 的 `BAIDU_CITY`，配置优先）→ 会话内存缓存城市 → 无缓存时 `getNearbyCoordinates`（已有权限申请/定位开关检查，结果已转 BD-09）→ 以下逆地理编码请求：

```http
GET https://api.map.baidu.com/reverse_geocoding/v3/?location=<lat>,<lng>&coordtype=bd09ll&output=json&ak=<encodeURIComponent(ak)>
```

- 解析规则（纯函数 `parseReverseGeocodeCity`）：仅 `status === 0` 且 `result.addressComponent` 为对象时取值；`city` 非空取 `city`，否则回退 `province`（直辖市/省辖县等 `city` 为空场景）；均空或响应非法返回 `undefined`。
- 失败处理：空 AK、坐标非法、定位拒绝/关闭/超时、网络异常、HTTP 非 2xx、非 0 `status`（如 AK 未开通逆地理编码返回 `240`）、解析失败均捕获返回 `undefined`（不抛给调用方）；`city_hot` loader 因无城市抛错 `Missing city`，触发既有首屏本地回退 / 刷新保留旧列表并 Toast `discover_refresh_failed`。
- 缓存：会话内存缓存城市名（按配置 AK 隔离，多页面共享；不持久化），失败不缓存以便下次重试。
- 安全：日志、错误信息不输出 AK、完整 URL、坐标；AK 只经 URL 参数编码传递。

## 3. 错误响应

HTTP 非 `200` 或业务 `code!=0` 均视为失败。客户端按统一失败处理：刷新失败保留旧列表并 Toast `discover_refresh_failed`；首屏失败回退本地数据。

**HTTP 非 200 示例（`500`）：**

```json
{
  "code": 50001,
  "message": "internal error",
  "data": null
}
```

**业务错误码（自拟约定，待第三方错误码由客户端适配层映射确认）：**

| code | HTTP | 含义 | 客户端行为 |
|---|---|---|---|
| `0` | 200 | 成功 | 使用 `data` |
| `40001` | 400 | 参数错误（column/page/pageSize/坐标非法） | 失败：保留旧数据；首屏回退本地 |
| `40401` | 404 | 接口不存在 | 同上 |
| `50001` | 500 | 第三方接口内部错误 | 同上 |
| `42901` | 429 | 第三方配额/限流 | 同上；后续需确认是否加退避重试 |
| `20001` | 200 | 暂无数据（也可直接用空数组） | 可选；客户端按空数组处理 |

- 客户端不依赖 `message` 展示；日志可记录 `code`/HTTP 状态（不记录敏感信息/Key/坐标明文）。
- 超时/断网/解析失败/定位失败统一归为失败。第三方错误码由客户端适配层映射到上表。

## 4. 一致性与并发约定

- 客户端每栏维护请求序号（`columnRequests`），过期响应不覆盖新数据；此由客户端实现，不要求第三方支持取消。
- 同一栏同一 `page` 可重复请求；第三方返回稳定结果即可（内容允许随时间更新，但 `id` 应稳定）。
- 客户端选中项按 `id` 保持，若新批次不含原 `id` 则回退首个；因此 `items[].id` 必须稳定且唯一。
- 客户端刷新时 `page` 递增，不做本地轮换；若第三方 `hasMore=false` 且需要循环，可约定 `page` 超出后回到 `1`（**待确认**，第一版按适配层统一为空数组则展示空态）。

## 4A. 客户端直连第三方时的安全与配置（v4 新增）

- **API Key/凭证**：第三方若要求 Key，Key 将存在于客户端。需确认供应商条款是否允许客户端直连；实现时 Key 不得硬编码进源码/仓库（从构建配置注入或加密存储），日志不得打印；发布前安全评审。
- **请求地址**：供应商、路径、参数名、响应字段由客户端适配层（`DiscoverApi`）集中映射；实际供应商确定后替换，不改 `DiscoverPage`。
- **限流/配额**：客户端直接消耗第三方配额；需确认限额并实现客户端节流/错误提示，避免短时间大量刷新。
- **定位坐标隐私**：仅用于附近查询；不得上报与查询无关的设备信息。

## 5. 图片资源约定

- `imageUrl` 为第三方 CDN 的 HTTPS 绝对 URL（已确认允许 CDN，域名待确认）；缺省时显示本地占位。
- CDN 域名与白名单（如 `network_config`）**待确认**；当前项目未配置网络白名单。
- 图片加载失败用现有 `.alt()`/占位兜底。
- 本地模拟素材（`discover_*.jpg/png`）仅作为回退数据源的图片，不要求第三方托管。

## 6. 客户端映射与实现约定（供阶段 3 实现参考）

1. 接口 DTO → 展示模型：当前 `DiscoverPlace` 的 `name`/`summary`/`distance` 是 `Resource`，需改造为可承载接口字符串（方案见阶段 3 任务；审核后实施）。第三方原始响应由 `DiscoverApi` 映射到本契约 DTO，`DiscoverRepository`/页面不直接依赖第三方字段。
2. `distanceMeters` → 展示文案：按现有资源格式「距你约 500 米 / 1 公里 / 1.5 公里」或统一规则格式化（**实现前确认**）；可能需新增格式化函数而非固定资源。
3. `hotRank` → 「城市热度第 N 位」（现有 `discover_hot_rank` 资源）或改为综合推荐文案（**实现前确认**）。
4. `category` → 中文名 + 图标，未知类别回退（**待确认**）。
5. 定位获取：需新增定位能力调用与权限申请（`LOCATION`/`APPROXIMATELY_LOCATION` 具体项待确认）；获取失败处理见 §2.3。
6. 失败回退：首屏失败回退本地数据；刷新失败保留旧列表 + Toast；本地回退数据保留 `DiscoverPlaces.ets` 既有内容。
7. 权限：`ohos.permission.INTERNET` 已允许；定位权限需在 `module.json5` 声明并写 `reason`/`usedScene`（**待确认文案资源**）。
8. 缓存：第一版不做持久化缓存（**待确认**）；如有需要后续再加。
9. API Key / 鉴权：**已确认放弃自有后端，客户端直连第三方**；第三方 API Key/签名需放进客户端，须确认供应商条款是否允许，并采用安全存储（如加密存储/不进仓库），安全评审通过后再上线。

## 7. 待确认项（联调前必须解决）

1. **第三方供应商**：**已确认百度地图开放平台 Place API 2.0**（客户端直连，服务端 AK 存本地 `local.properties` 的 `BAIDU_AK`）；配额以百度控制台实际为准。
2. ~~客户端直连还是自有后端适配层~~：**已确认放弃自有后端，客户端直连第三方**（第三节）；用户已接受客户端 AK 暴露风险。
3. 百度接口正式 Base URL：`https://api.map.baidu.com`（文档地址）；确认是否使用 `place/v2/search`（建议）而非 v3。
4. 百度接口鉴权：查询参数 `ak`；无需签名（如控制台开启“校验方式”需另配，待确认）。
5. 第三方错误码与限流（配额）如何映射到 §3；是否需客户端重试/退避。
6. **定位**：`LOCATION` 与 `APPROXIMATELY_LOCATION` 是否都要；定位权限 `reason` 文案；坐标系（WGS-84 → GCJ-02 是否由适配层转换）。
7. 定位拒绝/失败时的降级策略与提示文案（是否回退本地数据）。
8. 「本城市热门」的城市判定（`cityCode` 传参还是按坐标反查城市）与**综合推荐**的具体排序规则。（Task 8 已定：`BAIDU_CITY` 配置优先，未配置时按定位调百度逆地理编码取 `city`/`province`，见 §2.4；排序沿用 Task 7 的 `sortCityHot`。）
9. CDN 域名与网络白名单要求；图片是否需要尺寸/格式约定。
10. `distanceMeters` / `hotRank` / 综合推荐文案的格式化规则（现有资源还是新函数/新资源）。
11. 未知 `category` 的回退规则。
12. `page` 超出末尾返回空数组还是循环回第一页。
13. 是否需要持久化缓存/离线可看。
