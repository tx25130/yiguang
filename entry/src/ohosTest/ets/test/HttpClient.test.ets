import { describe, it, expect } from '@ohos/hypium';
import {
  HttpError,
  classifyNetworkError,
  isValidHttpUrl,
  parseJsonResponse,
  requestJson
} from '../../../main/ets/common/HttpClient';

export default function httpClientTest() {
  describe('HttpClientTest', () => {
    it('invalidUrlRejected', 0, async () => {
      let kind: string = '';
      try {
        await requestJson('ftp://x');
      } catch (err) {
        kind = (err as HttpError).kind;
      }
      expect(kind === 'invalid_url').assertTrue();
      expect(!isValidHttpUrl('')).assertTrue();
      expect(!isValidHttpUrl('ftp://x')).assertTrue();
      expect(!isValidHttpUrl('example.test')).assertTrue();
      expect(isValidHttpUrl('http://example.test')).assertTrue();
      expect(isValidHttpUrl('https://example.test/path?q=1')).assertTrue();
    })

    it('httpErrorExposesKind', 0, () => {
      const err: HttpError = new HttpError('http_status', { statusCode: 500 });
      expect(err.kind === 'http_status').assertTrue();
      expect(err.statusCode === 500).assertTrue();
      expect(typeof err.message === 'string' && err.message.length > 0).assertTrue();
      const timeoutErr: HttpError = new HttpError('timeout');
      expect(timeoutErr.kind === 'timeout').assertTrue();
      expect(timeoutErr.statusCode === undefined).assertTrue();
      expect(timeoutErr.message.toLowerCase().indexOf('timed out') >= 0).assertTrue();
    })

    it('timeoutCodeMapping', 0, () => {
      expect(classifyNetworkError(2300028) === 'timeout').assertTrue();
      expect(classifyNetworkError(2300001) === 'invalid_url').assertTrue();
      expect(classifyNetworkError(2300003) === 'invalid_url').assertTrue();
      expect(classifyNetworkError(2300007) === 'network').assertTrue();
      expect(classifyNetworkError(2300999) === 'network').assertTrue();
      expect(classifyNetworkError(201) === 'unknown').assertTrue();
      expect(classifyNetworkError(0) === 'unknown').assertTrue();
      expect(classifyNetworkError(Number.NaN) === 'unknown').assertTrue();
    })

    it('parsesJsonString', 0, () => {
      const parsedObject: Object | null = parseJsonResponse('{"a":1}');
      expect(parsedObject !== null).assertTrue();
      const record: Record<string, number> = parsedObject as Record<string, number>;
      expect(record['a'] === 1).assertTrue();
      const parsedArray: Object | null = parseJsonResponse('[1,2,3]');
      expect(parsedArray !== null).assertTrue();
      expect(Array.isArray(parsedArray)).assertTrue();
      expect(parseJsonResponse('not json') === null).assertTrue();
      expect(parseJsonResponse('') === null).assertTrue();
      expect(parseJsonResponse('   ') === null).assertTrue();
      expect(parseJsonResponse('null') === null).assertTrue();
      expect(parseJsonResponse('123') === null).assertTrue();
      expect(parseJsonResponse('"text"') === null).assertTrue();
      expect(parseJsonResponse('true') === null).assertTrue();
      expect(parseJsonResponse(new ArrayBuffer(4)) === null).assertTrue();
    })

    it('errorMessageDoesNotContainUrlOrHeaders', 0, async () => {
      const fakeUrl: string = 'ftp://example.test/path?key=SECRET_TOKEN';
      const secretHeaderValue: string = 'SECRET_HEADER_VALUE';
      let caught: HttpError | null = null;
      try {
        await requestJson(fakeUrl, {
          method: 'POST',
          headers: { 'X-Api-Key': secretHeaderValue },
          body: '{"secret":"SECRET_BODY"}'
        });
      } catch (err) {
        caught = err as HttpError;
      }
      expect(caught !== null).assertTrue();
      const message: string = caught !== null ? (caught as HttpError).message : '';
      expect(message.length > 0).assertTrue();
      expect(message.indexOf('example.test') < 0).assertTrue();
      expect(message.indexOf('SECRET_TOKEN') < 0).assertTrue();
      expect(message.indexOf('SECRET_HEADER_VALUE') < 0).assertTrue();
      expect(message.indexOf('SECRET_BODY') < 0).assertTrue();
      expect(message.indexOf('X-Api-Key') < 0).assertTrue();
      const statusErr: HttpError = new HttpError('http_status', { statusCode: 503 });
      expect(statusErr.message.indexOf('503') >= 0).assertTrue();
      expect(statusErr.message.indexOf('SECRET') < 0).assertTrue();
    })
  })
}
