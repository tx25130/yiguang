import { common } from '@kit.AbilityKit';
import { preferences } from '@kit.ArkData';
import { authentication } from '@kit.AccountKit';
import { util } from '@kit.ArkTS';
import { BusinessError } from '@kit.BasicServicesKit';

const PREF_NAME: string = 'my_app_settings';
const KEY_LOGGED_IN: string = 'userAccountLoggedIn';
const KEY_UNION_ID: string = 'userAccountUnionId';
const KEY_OPEN_ID: string = 'userAccountOpenId';
const KEY_NICK_NAME: string = 'userAccountNickName';
const KEY_AVATAR_URI: string = 'userAccountAvatarUri';

export const KEY_USER_ACCOUNT_LOGGED_IN: string = 'userAccountLoggedIn';
export const KEY_USER_ACCOUNT_NICK_NAME: string = 'userAccountNickName';
export const KEY_USER_ACCOUNT_AVATAR_URI: string = 'userAccountAvatarUri';

const HUAWEI_ID_CANCELLED: number = 1001502012;

export interface UserAccountInfo {
  loggedIn: boolean;
  unionID: string;
  openID: string;
  nickName: string;
  avatarUri: string;
}

export interface HuaweiLoginResult {
  ok: boolean;
  cancelled: boolean;
}

function emptyAccount(): UserAccountInfo {
  return {
    loggedIn: false,
    unionID: '',
    openID: '',
    nickName: '',
    avatarUri: ''
  };
}

function syncAppStorage(info: UserAccountInfo): void {
  AppStorage.setOrCreate(KEY_USER_ACCOUNT_LOGGED_IN, info.loggedIn);
  AppStorage.setOrCreate(KEY_USER_ACCOUNT_NICK_NAME, info.loggedIn ? info.nickName : '');
  AppStorage.setOrCreate(KEY_USER_ACCOUNT_AVATAR_URI, info.loggedIn ? info.avatarUri : '');
}

function readString(pref: preferences.Preferences, key: string): string {
  try {
    const value: preferences.ValueType = pref.getSync(key, '');
    return typeof value === 'string' ? value : '';
  } catch {
    return '';
  }
}

/** 启动/进入用户页时从 preferences 加载本机保存的华为账号登录态并同步 AppStorage。 */
export function loadUserAccount(context: common.UIAbilityContext): UserAccountInfo {
  let info: UserAccountInfo = emptyAccount();
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    const loggedIn: preferences.ValueType = pref.getSync(KEY_LOGGED_IN, false);
    const unionID: string = readString(pref, KEY_UNION_ID);
    if (loggedIn === true && unionID.length > 0) {
      info = {
        loggedIn: true,
        unionID: unionID,
        openID: readString(pref, KEY_OPEN_ID),
        nickName: readString(pref, KEY_NICK_NAME),
        avatarUri: readString(pref, KEY_AVATAR_URI)
      };
    }
  } catch {
    info = emptyAccount();
  }
  syncAppStorage(info);
  return info;
}

/** 保存登录态（只保存身份标识与昵称头像，不保存 authorizationCode / idToken）。 */
export function saveUserAccount(context: common.UIAbilityContext, info: UserAccountInfo): void {
  const stored: UserAccountInfo = info.loggedIn && info.unionID.length > 0 ? info : emptyAccount();
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.putSync(KEY_LOGGED_IN, stored.loggedIn);
    pref.putSync(KEY_UNION_ID, stored.unionID);
    pref.putSync(KEY_OPEN_ID, stored.openID);
    pref.putSync(KEY_NICK_NAME, stored.nickName);
    pref.putSync(KEY_AVATAR_URI, stored.avatarUri);
    pref.flush();
  } catch {
    // 持久化失败仍同步当前会话状态。
  }
  syncAppStorage(stored);
}

/** 退出登录：仅清理本机登录态，不改动信件、草稿与设置。 */
export function clearUserAccount(context: common.UIAbilityContext): void {
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    pref.deleteSync(KEY_LOGGED_IN);
    pref.deleteSync(KEY_UNION_ID);
    pref.deleteSync(KEY_OPEN_ID);
    pref.deleteSync(KEY_NICK_NAME);
    pref.deleteSync(KEY_AVATAR_URI);
    pref.flush();
  } catch {
    // 忽略清理失败，随后仍清空内存态。
  }
  syncAppStorage(emptyAccount());
}

/** 静默校验登录态：当前系统华为账号与保存的 UnionID 一致才保持登录；异常时保留本机状态。 */
export async function verifyHuaweiIdState(context: common.UIAbilityContext): Promise<boolean> {
  const info: UserAccountInfo = loadUserAccount(context);
  if (!info.loggedIn || info.unionID.length === 0) {
    return false;
  }
  try {
    const request: authentication.StateRequest = {
      idType: authentication.IdType.UNION_ID,
      idValue: info.unionID
    };
    const result: authentication.StateResult =
      await new authentication.HuaweiIDProvider().getHuaweiIDState(request);
    if (result.state === authentication.State.AUTHORIZED) {
      return true;
    }
    clearUserAccount(context);
    return false;
  } catch {
    return info.loggedIn;
  }
}

/** 拉起华为账号授权：一次授权同时获取 UnionID/OpenID 与 profile（昵称/头像），成功后落盘。 */
export async function loginWithHuaweiAccount(context: common.UIAbilityContext): Promise<HuaweiLoginResult> {
  const request: authentication.AuthorizationWithHuaweiIDRequest =
    new authentication.HuaweiIDProvider().createAuthorizationWithHuaweiIDRequest();
  request.scopes = ['profile'];
  request.permissions = ['serviceauthcode'];
  request.forceAuthorization = true;
  request.state = util.generateRandomUUID();
  request.idTokenSignAlgorithm = authentication.IdTokenSignAlgorithm.PS256;
  try {
    const controller: authentication.AuthenticationController = new authentication.AuthenticationController(context);
    const response = await controller.executeRequest(request) as authentication.AuthorizationWithHuaweiIDResponse;
    if (response.state !== undefined && response.state !== request.state) {
      return { ok: false, cancelled: false };
    }
    const credential: authentication.AuthorizationWithHuaweiIDCredential | undefined = response.data;
    if (!credential) {
      return { ok: false, cancelled: false };
    }
    const unionID: string = credential.unionID ?? '';
    if (unionID.length === 0) {
      return { ok: false, cancelled: false };
    }
    saveUserAccount(context, {
      loggedIn: true,
      unionID: unionID,
      openID: credential.openID ?? '',
      nickName: credential.nickName ?? '',
      avatarUri: credential.avatarUri ?? ''
    });
    return { ok: true, cancelled: false };
  } catch (err) {
    const error: BusinessError = err as BusinessError;
    return { ok: false, cancelled: error.code === HUAWEI_ID_CANCELLED };
  }
}
