import { common, ConfigurationConstant } from '@kit.AbilityKit';
import { ColorMetrics, uiAppearance, window } from '@kit.ArkUI';
import { preferences } from '@kit.ArkData';

/**
 * 主题模式：system / light / dark 三态。
 * 参考第三方工程 PuraPily 的 ReferenceAppearance（仅思路，代码重写，未摘抄）。
 * 状态存 AppStorage：themeMode（真值三态）、isDarkMode（当前实际是否深色）。
 * 持久化：preferences('my_app_settings') 的 themeMode 键。
 */
const PREF_NAME: string = 'my_app_settings';
const THEME_KEY: string = 'themeMode';
const START_WINDOW_OVERRIDE_KEY: string = 'startWindowColorOverridden';
const VALID_MODES: string[] = ['system', 'light', 'dark'];
let startWindowColorUpdate: Promise<void> = Promise.resolve();

export function isDarkModeActive(): boolean {
  return AppStorage.get<boolean>('isDarkMode') ?? false;
}

/** 设备真实深色模式（不受 App setColorMode 覆盖影响）。 */
function systemDarkMode(context: common.UIAbilityContext): boolean {
  try {
    return uiAppearance.getDarkMode() === uiAppearance.DarkMode.ALWAYS_DARK;
  } catch (err) {
    console.info(`[ThemeMode] 读取系统深色模式失败: ${JSON.stringify(err)}`);
  }
  return AppStorage.get<boolean>('isDarkMode') ?? false;
}

/**
 * 应用主题并返回实际生效的深色状态。
 * system 只取消 App 级覆盖，配色仍取浅/深两套之一，不产生第三套外观。
 */
export function applyThemeMode(context: common.UIAbilityContext, mode: string): boolean {
  AppStorage.setOrCreate('themeMode', mode);
  const app = context.getApplicationContext();
  if (mode !== 'system') {
    const forcedDark = mode === 'dark';
    app.setColorMode(forcedDark ? ConfigurationConstant.ColorMode.COLOR_MODE_DARK
      : ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT);
    AppStorage.setOrCreate('isDarkMode', forcedDark);
    return forcedDark;
  }
  app.setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
  const dark = systemDarkMode(context);
  AppStorage.setOrCreate('isDarkMode', dark);
  return dark;
}

/** 在创建首页前恢复上次使用的主题。 */
export function initTheme(context: common.UIAbilityContext): void {
  let stored: preferences.ValueType = 'system';
  try {
    const pref = preferences.getPreferencesSync(context, { name: PREF_NAME });
    stored = pref.getSync(THEME_KEY, 'system');
  } catch (err) {
    console.info(`[ThemeMode] 读取主题偏好失败: ${JSON.stringify(err)}`);
  }
  const mode: string = typeof stored === 'string' && VALID_MODES.includes(stored) ? stored : 'system';
  applyThemeMode(context, mode);
  syncStartWindowColor(context);
}

/** 保存并应用主题。 */
export async function saveThemeMode(context: common.UIAbilityContext, mode: string): Promise<boolean> {
  if (!VALID_MODES.includes(mode)) {
    return isDarkModeActive();
  }
  try {
    const pref = await preferences.getPreferences(context, PREF_NAME);
    await pref.put(THEME_KEY, mode);
    await pref.flush();
  } catch (err) {
    console.info(`[ThemeMode] 保存主题偏好失败: ${JSON.stringify(err)}`);
  }
  const dark = applyThemeMode(context, mode);
  await Promise.all([updateStatusBarColor(context, dark), syncStartWindowColor(context)]);
  return dark;
}

/** 跟随系统：系统配色变化时，仅当 themeMode==='system' 才更新实际深浅。 */
export function syncThemeConfiguration(context: common.UIAbilityContext, colorMode: number | undefined): void {
  if (AppStorage.get<string>('themeMode') !== 'system') {
    return;
  }
  if (colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_DARK &&
    colorMode !== ConfigurationConstant.ColorMode.COLOR_MODE_LIGHT) {
    return;
  }
  const dark = colorMode === ConfigurationConstant.ColorMode.COLOR_MODE_DARK;
  AppStorage.setOrCreate('isDarkMode', dark);
  syncStartWindowColor(context);
}

function syncStartWindowColor(context: common.UIAbilityContext): Promise<void> {
  startWindowColorUpdate = startWindowColorUpdate.then(async () => {
    try {
      const pref = await preferences.getPreferences(context, PREF_NAME);
      const hasOverride = await pref.get(START_WINDOW_OVERRIDE_KEY, false) === true;
      // 首次使用跟随系统时由资源限定词选色。写入过系统覆盖后，切回系统主题也需要同步颜色。
      if (AppStorage.get<string>('themeMode') === 'system' && !hasOverride) {
        return;
      }
      const background = isDarkModeActive() ? $r('app.color.page_surface_dark') : $r('app.color.page_surface_light');
      const color = context.resourceManager.getColorSync(background.id);
      await window.setStartWindowBackgroundColor(context.abilityInfo.moduleName, context.abilityInfo.name,
        ColorMetrics.numeric(color));
      if (!hasOverride) {
        await pref.put(START_WINDOW_OVERRIDE_KEY, true);
        await pref.flush();
      }
    } catch (err) {
      console.info(`[ThemeMode] 同步启动窗底色失败: ${JSON.stringify(err)}`);
    }
  });
  return startWindowColorUpdate;
}

/** 状态栏透明 + 内容色随深浅切换。 */
export async function updateStatusBarColor(context: common.UIAbilityContext, isDark: boolean): Promise<void> {
  try {
    const win: window.Window = context.windowStage.getMainWindowSync();
    await win.setWindowSystemBarProperties({
      statusBarColor: '#00000000',
      statusBarContentColor: isDark ? '#FFFFFFFF' : '#FF000000',
      navigationBarColor: '#00000000'
    });
  } catch (err) {
    console.info(`[ThemeMode] 更新状态栏失败: ${JSON.stringify(err)}`);
  }
}
