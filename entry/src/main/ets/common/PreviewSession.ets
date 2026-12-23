/**
 * 图片预览会话标记的 AppStorage 键（跨页面/组件共享常量，避免 components 反向依赖 pages）。
 * PhotoPreview 打开时递增会话号，关闭时复位 0；Index 监听后在会话结束后延迟重读导航指示区高度。
 */
export const KEY_PREVIEW_SESSION: string = 'previewSession';
export const PREVIEW_SESSION_RESTORE_DELAY_MS: number = 400;
