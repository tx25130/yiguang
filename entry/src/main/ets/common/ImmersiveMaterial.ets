import { uiMaterial } from '@kit.ArkUI';
import { DEFAULT_STYLE, immersiveStyleFromKey } from './BottomBarMaterial';

/**
 * 沉浸材质共享工厂：供 GlassCapsule、半模态面板与系统弹窗统一创建 ImmersiveMaterial。
 * interactive 控制交互形变 + 光感反馈：按需点击的小胶囊保持 true；整块半模态/弹窗必须传 false，
 * 否则点选内容时整块面板会跟着形变/流光，看起来像抖动。
 */
export function immersiveCapsuleMaterial(styleKey?: string, style?: uiMaterial.ImmersiveStyle,
  interactive: boolean = true): uiMaterial.Material {
  const options: uiMaterial.ImmersiveOptions = {
    style: style ?? immersiveStyleFromKey(styleKey ?? DEFAULT_STYLE),
    materialColor: Color.Transparent,
    colorInvert: true,
    applyShadow: false,
    interactive: interactive
  };
  if (interactive) {
    // 沉浸材质进光高光固定为白色（材质 API 需 Color，不走主题色资源；属设计固定值例外）。
    options.lightEffect = { color: Color.White };
  }
  return new uiMaterial.ImmersiveMaterial(options);
}

/** 原生沉浸材质是否受支持（不支持时各处回退背景模糊）。 */
export function immersiveMaterialSupported(): boolean {
  try {
    return uiMaterial.isImmersiveMaterialSupported();
  } catch (err) {
    return false;
  }
}
