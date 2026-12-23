# Task 4：HTTP 封装（细化步骤，待用户审核后交 opencode 执行）

> 隶属 `docs/plans/2026-12-21-discover-network-data-plan.md` 阶段 3。**本任务不依赖第三方供应商、不写任何真实第三方域名/Key/字段；不接任何页面；不改 module.json5。**

**Goal：** 新增可单测、与第三方供应商无关的 HTTP 请求封装：系统 `@kit.NetworkKit` 的 `http.createHttp()`；超时、`destroy()`、JSON 解析、错误分类（网络/HTTP 状态/解析）、日志脱敏；页面与仓库暂不调用。

**Files：**
- Create: `entry/src/main/ets/common/HttpClient.ets`
- Create: `entry/src/ohosTest/ets/test/HttpClient.test.ets`（纯逻辑：错误分类/状态码/URL 校验/JSON 解析；不发起真实网络请求）
- Modify: `entry/src/ohosTest/ets/test/List.test.ets`（注册新套件）

**约束：**
- 不新增第三方依赖；不改 `DiscoverPage.ets`、`DiscoverRepository.ets`、`module.json5`、资源键；不 `git commit`。
- 不写真实 URL、Key、Token；`HttpClient` 不直接拼第三方地址，只接收调用方传入的 url 与 options。
- 不在日志中打印 `url` 查询串/Header/响应体/Key/坐标明文（`hilog` 仅记录错误分类与状态码等）。
- 不把 Key 硬编码；接口保留可选 `headers`，由调用方传入（Task 5 再接 Key）。

**API 设计（按此实现，类型需通过 ArkTS 编译）：**

```ts
export interface HttpRequestConfig {
  method?: string;            // 'GET' | 'POST' 等，默认 'GET'
  headers?: Record<string, string>;
  body?: string;              // 可选 JSON 字符串或表单串
  connectTimeout?: number;    // 毫秒，默认 10000
  readTimeout?: number;       // 毫秒，默认 10000
}

export type HttpErrorKind = 'timeout' | 'network' | 'http_status' | 'parse' | 'invalid_url' | 'unknown';

export class HttpError extends Error {
  kind: HttpErrorKind;
  statusCode?: number;
  // 不包含敏感请求信息
}

export interface HttpJsonResponse {
  statusCode: number;         // HTTP 响应码
  json: Object | null;        // 解析后的 JSON（对象/数组）；解析失败为 null 且抛 parse 错误
}

export async function requestJson(url: string, config?: HttpRequestConfig): Promise<HttpJsonResponse>;
```

**行为：**
- `url` 必须以 `http://` 或 `https://` 开头，否则抛 `HttpError('invalid_url')`；不在本任务做域名白名单。
- 创建 `http.createHttp()`，在 `finally` 中 `destroy()`；使用 `expectDataType: http.HttpDataType.STRING`，`method` 映射 `http.RequestMethod`；`connectTimeout`/`readTimeout` 传给 options。
- `method==='GET'` 时不传 body；非 GET 且提供 body 时传 `extraData`（避免 SDK 对 GET 带空 body 的警告）。
- 响应 `responseCode` 非 2xx（<200 或 >=300）→ 抛 `HttpError('http_status')`（带 `statusCode`）。
- `result` 为字符串 → `JSON.parse`；解析失败或结果非对象/数组 → 抛 `HttpError('parse')`。空字符串/空体 → 抛 `parse`。
- 捕获异常：若 `err` 为 `BusinessError` 且 `code === 2300028` → `timeout`；`2300001`/`2300003` → `invalid_url`；其它 `2300xxx` 网络类或普通异常 → `network`/`unknown`（按可判断的分类，无法判断归 `unknown`）。不得吞掉异常：`requestJson` reject。
- 所有错误只在调用方处理，`HttpClient` 内不 Toast、不记录敏感信息。

**测试（`HttpClient.test.ets`，纯逻辑，不发起网络）：**
- `invalidUrlRejected`：`requestJson('ftp://x')` reject 且 kind 为 `invalid_url`。
- `httpErrorExposesKind`：构造 `HttpError('http_status', { statusCode: 500 })`，校验 `kind==='http_status'`、`statusCode===500`。
- `timeoutCodeMapping`：导出纯函数（如 `classifyNetworkError(code: number)`）或可直接断言 `2300028 → 'timeout'`、`2300003 → 'invalid_url'`、其它 → `'unknown'`/`'network'`（按实现）。
- `parsesJsonString`：导出纯函数 `parseJsonResponse(result: string | Object | ArrayBuffer): Object | null`（或等价），断言对象字符串能解析、非法 JSON/空串返回 null 或抛 `parse`（按实现统一）。
- `errorMessageDoesNotContainUrlOrHeaders`：构造 `HttpError` 后 `message` 不包含 URL/Header/Key（可用固定字符串校验，确保不把请求细节拼进 message）。

**Verification（RUNBOOK 绝对路径命令）：**
1. 构建 ohosTest HAP：`$HVIGORW --mode module -p product=default -p module=entry@ohosTest -p buildMode=debug assembleHap` → `exit=0`。
2. 构建主 HAP：`$HVIGORW --mode module -p product=default -p module=entry@default -p buildMode=debug assembleHap --no-daemon` → `BUILD SUCCESSFUL`、`exit=0`、signed HAP 时间戳更新。
3. 设备可用则安装测试 HAP，`aa test -s class HttpClientTest`；预期全部通过；不可用则如实记录未验证，不声称通过。
4. 停止并汇报：改动文件、命令与原始结果、未验证项、风险。

**不做：** 不接 `DiscoverRepository`/`DiscoverPage`；不改 `module.json5` 权限；不写真实 URL/Key/第三方字段；不加缓存/重试（后续任务按契约确认后再定）；不新增资源。
