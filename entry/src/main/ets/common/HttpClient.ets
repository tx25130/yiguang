import { http } from '@kit.NetworkKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'HttpClient';
const DEFAULT_TIMEOUT_MS: number = 10000;
const HTTP_ERROR_CODE_BASE: number = 2300000;
const HTTP_ERROR_CODE_LIMIT: number = 2301000;
const CODE_TIMEOUT: number = 2300028;
const CODE_UNSUPPORTED_PROTOCOL: number = 2300001;
const CODE_INVALID_URL: number = 2300003;

export interface HttpRequestConfig {
  /** 'GET' | 'POST' 等，默认 'GET' */
  method?: string;
  headers?: Record<string, string>;
  /** 可选 JSON 字符串或表单串 */
  body?: string;
  /** 毫秒，默认 10000 */
  connectTimeout?: number;
  /** 毫秒，默认 10000 */
  readTimeout?: number;
}

export type HttpErrorKind = 'timeout' | 'network' | 'http_status' | 'parse' | 'invalid_url' | 'unknown';

export interface HttpErrorOptions {
  statusCode?: number;
  message?: string;
}

/** 错误 message 只包含固定的通用描述或状态码，不拼接 URL、Header、Key 等请求细节。 */
export class HttpError extends Error {
  kind: HttpErrorKind;
  statusCode?: number;

  constructor(kind: HttpErrorKind, options?: HttpErrorOptions) {
    super(options?.message !== undefined ? options.message : defaultErrorMessage(kind, options?.statusCode));
    this.name = 'HttpError';
    this.kind = kind;
    this.statusCode = options?.statusCode;
  }
}

export interface HttpJsonResponse {
  /** HTTP 响应码 */
  statusCode: number;
  /** 解析后的 JSON（对象/数组） */
  json: Object | null;
}

function defaultErrorMessage(kind: HttpErrorKind, statusCode?: number): string {
  switch (kind) {
    case 'timeout':
      return 'Request timed out';
    case 'network':
      return 'Network request failed';
    case 'http_status':
      return statusCode !== undefined ? 'HTTP status ' + statusCode.toString() : 'HTTP status error';
    case 'parse':
      return 'Failed to parse JSON response';
    case 'invalid_url':
      return 'Invalid URL';
    default:
      return 'Unknown request error';
  }
}

/** 仅校验协议前缀（http:// 或 https://），不做域名白名单。 */
export function isValidHttpUrl(url: string): boolean {
  if (typeof url !== 'string') {
    return false;
  }
  const lower: string = url.toLowerCase();
  return lower.startsWith('http://') || lower.startsWith('https://');
}

/** 将网络错误码映射为错误分类：超时/非法 URL/其它 2300xxx 网络类/未知。 */
export function classifyNetworkError(code: number): HttpErrorKind {
  if (!Number.isFinite(code)) {
    return 'unknown';
  }
  if (code === CODE_TIMEOUT) {
    return 'timeout';
  }
  if (code === CODE_UNSUPPORTED_PROTOCOL || code === CODE_INVALID_URL) {
    return 'invalid_url';
  }
  if (code >= HTTP_ERROR_CODE_BASE && code < HTTP_ERROR_CODE_LIMIT) {
    return 'network';
  }
  return 'unknown';
}

/**
 * 解析 JSON 响应文本为对象或数组。
 * 非字符串、空串/空白、非法 JSON、以及结果为 null/数字/字符串/布尔等非对象数组时返回 null。
 */
export function parseJsonResponse(result: string | Object | ArrayBuffer): Object | null {
  if (typeof result !== 'string') {
    return null;
  }
  const text: string = result.trim();
  if (text === '') {
    return null;
  }
  try {
    const parsed: Object | null = JSON.parse(text) as Object | null;
    if (parsed === null || typeof parsed !== 'object') {
      return null;
    }
    return parsed;
  } catch {
    return null;
  }
}

function resolveRequestMethod(method?: string): http.RequestMethod {
  if (method === undefined) {
    return http.RequestMethod.GET;
  }
  switch (method.toUpperCase()) {
    case 'OPTIONS':
      return http.RequestMethod.OPTIONS;
    case 'GET':
      return http.RequestMethod.GET;
    case 'HEAD':
      return http.RequestMethod.HEAD;
    case 'POST':
      return http.RequestMethod.POST;
    case 'PUT':
      return http.RequestMethod.PUT;
    case 'DELETE':
      return http.RequestMethod.DELETE;
    case 'TRACE':
      return http.RequestMethod.TRACE;
    case 'CONNECT':
      return http.RequestMethod.CONNECT;
    case 'PATCH':
      return http.RequestMethod.PATCH;
    default:
      return http.RequestMethod.GET;
  }
}

function buildOptions(config?: HttpRequestConfig): http.HttpRequestOptions {
  const method: http.RequestMethod = resolveRequestMethod(config?.method);
  const connectTimeout: number = config?.connectTimeout !== undefined ? config.connectTimeout : DEFAULT_TIMEOUT_MS;
  const readTimeout: number = config?.readTimeout !== undefined ? config.readTimeout : DEFAULT_TIMEOUT_MS;
  const options: http.HttpRequestOptions = {
    method: method,
    expectDataType: http.HttpDataType.STRING,
    connectTimeout: connectTimeout,
    readTimeout: readTimeout
  };
  if (config !== undefined && config.headers !== undefined) {
    options.header = config.headers;
  }
  if (method !== http.RequestMethod.GET && config !== undefined && config.body !== undefined) {
    options.extraData = config.body;
  }
  return options;
}

function classifyThrown(err: Object): HttpErrorKind {
  const businessErr: BusinessError = err as BusinessError;
  if (typeof businessErr.code === 'number') {
    return classifyNetworkError(businessErr.code);
  }
  return 'unknown';
}

/** 仅记录错误分类与状态码，不记录 URL、Header、响应体或任何 Key。 */
function logFailure(kind: HttpErrorKind, statusCode?: number): void {
  hilog.error(LOG_DOMAIN, LOG_TAG, 'request failed kind=%{public}s status=%{public}d',
    kind, statusCode !== undefined ? statusCode : 0);
}

/**
 * 发起 HTTP 请求并解析 JSON 响应。
 * 非 2xx 抛 http_status；解析失败抛 parse；URL 非 http(s) 抛 invalid_url；
 * 其它异常按错误码分类为 timeout/network/invalid_url/unknown。
 */
export async function requestJson(url: string, config?: HttpRequestConfig): Promise<HttpJsonResponse> {
  if (!isValidHttpUrl(url)) {
    const invalidErr: HttpError = new HttpError('invalid_url');
    logFailure('invalid_url');
    throw invalidErr;
  }
  const request: http.HttpRequest = http.createHttp();
  let response: http.HttpResponse | null = null;
  try {
    const options: http.HttpRequestOptions = buildOptions(config);
    response = await request.request(url, options);
  } catch (err) {
    const kind: HttpErrorKind = classifyThrown(err as Object);
    logFailure(kind);
    const requestErr: HttpError = new HttpError(kind);
    throw requestErr;
  } finally {
    request.destroy();
  }
  if (response === null) {
    logFailure('unknown');
    const emptyErr: HttpError = new HttpError('unknown');
    throw emptyErr;
  }
  const statusCode: number = response.responseCode as number;
  if (statusCode < 200 || statusCode >= 300) {
    logFailure('http_status', statusCode);
    const statusErr: HttpError = new HttpError('http_status', { statusCode: statusCode });
    throw statusErr;
  }
  const json: Object | null = parseJsonResponse(response.result);
  if (json === null) {
    logFailure('parse', statusCode);
    const parseErr: HttpError = new HttpError('parse');
    throw parseErr;
  }
  return { statusCode: statusCode, json: json };
}
