import { uiMaterial } from '@kit.ArkUI';
import { DEFAULT_STYLE, immersiveStyleFromKey } from '../common/BottomBarMaterial';

const TITLE_INSET: number = 16;

/**
 * 沉浸材质单一真源：供 GlassCapsule、写信页胶囊行与半模态面板共用。
 * 省略 style 时跟随「沉浸样式」5 档设置；显式传入时固定档位（如半模态面板用 THICK 档）。
 * interactive 控制交互形变 + 光感反馈：按需点击的小胶囊保持 true；整块半模态大面板必须传 false，
 * 否则点选面板内容时整块面板会跟着形变/流光，看起来像抖动。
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

/**
 * 原生玻璃胶囊（参考 PuraPily 思路重写，不摘抄其代码）：
 * 原生沉浸材质必须放在 Navigation 的 title 作用域内才渲染；
 * 不支持原生材质时回退为背景模糊。
 */
@Component
export struct GlassCapsule {
  @Prop capsuleWidth: number = 88;
  @Prop capsuleHeight: number = 36;
  /** 置 true 时宽度由调用方按内容估算（autoCapsuleWidth），忽略 capsuleWidth。 */
  @Prop autoWidth: boolean = false;
  /** autoWidth 模式的显式胶囊宽度（调用方按文字长度估算后传入）。 */
  @Prop autoCapsuleWidth: number = 0;
  /** 自适应模式的水平内边距（默认 PAGE_SIDE_PADDING=20，与全页留白统一）。 */
  @Prop autoPadding: number = 20;
  /** 多按钮并排使用时子按钮需自收点击，置 true 让外层材质 Button 不拦截子级手势。 */
  @Prop hitTestTransparent: boolean = false;
  /** 可选固定材质档（如半模态面板同源 THICK）；缺省跟随「沉浸样式」5 档设置。 */
  @Prop fixedStyle: uiMaterial.ImmersiveStyle = uiMaterial.ImmersiveStyle.REGULAR;
  @Prop useFixedStyle: boolean = false;
  @BuilderParam content: () => void;
  @StorageLink('immersiveStyle') styleKey: string = DEFAULT_STYLE;

  // 材质对象只建一次：若每次 build 都 new ImmersiveMaterial，父组件任意状态刷新都会重新下发材质，
  // 材质层会重算一次（实机表现为轻微抖动）。档位变化时按 key 失效重建。
  private materialCache: uiMaterial.Material | undefined = undefined;
  private materialCacheKey: string = '';



  private nativeSupported(): boolean {
    return immersiveMaterialSupported();
  }

  /**
   * 胶囊宽度：固定模式用 capsuleWidth；autoWidth 用调用方估算的 autoCapsuleWidth。
   * 踩坑（2026-12-20 实机）：不设宽度让 Navigation title 栈内容撑开，在横滚 Row 里
   * 容器与 title 栈都被压成 0 宽（胶囊只剩一个/不可见），必须显式给宽。
   */
  private capsuleWidthValue(): number {
    return this.autoWidth ? this.autoCapsuleWidth : this.capsuleWidth;
  }

  private capsuleMaterial(): uiMaterial.Material {
    const key: string = this.useFixedStyle ? `fixed-${this.fixedStyle}` : `style-${this.styleKey}`;
    if (this.materialCache === undefined || this.materialCacheKey !== key) {
      this.materialCache = this.useFixedStyle
        ? immersiveCapsuleMaterial(undefined, this.fixedStyle)
        : immersiveCapsuleMaterial(this.styleKey);
      this.materialCacheKey = key;
    }
    return this.materialCache;
  }

  @Builder
  materialTitle() {
    Stack({ alignContent: Alignment.TopStart }) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        this.content()
      }
      .width(this.capsuleWidthValue())
      .height(this.capsuleHeight)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(this.capsuleHeight / 2)
      .position({ x: TITLE_INSET, y: TITLE_INSET })
      .systemMaterial(this.capsuleMaterial())
      // 多按钮胶囊里子按钮需自收点击：外层材质 Button 默认会拦截子级手势。
      .hitTestBehavior(this.hitTestTransparent ? HitTestMode.Transparent : HitTestMode.Default)
    }
    .width(this.capsuleWidthValue() + TITLE_INSET * 2)
    .height(this.capsuleHeight + TITLE_INSET * 2)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.nativeSupported()) {
        Navigation() {
          Column().height(0)
        }
        .width(this.capsuleWidthValue() + TITLE_INSET * 2)
        .height(this.capsuleHeight + TITLE_INSET * 2)
        .position({ x: -TITLE_INSET, y: -TITLE_INSET })
        .mode(NavigationMode.Stack)
        .title({ builder: this.materialTitle, height: this.capsuleHeight + TITLE_INSET * 2 }, {
          barStyle: BarStyle.STACK,
          backgroundColor: Color.Transparent,
          backgroundBlurStyle: BlurStyle.NONE
        })
        .hideBackButton(true)
        .hideToolBar(true)
        .backgroundColor(Color.Transparent)
        .clip(false)
      } else {
        Row() {
          this.content()
        }
        .width(this.capsuleWidthValue())
        .height(this.capsuleHeight)
        .borderRadius(this.capsuleHeight / 2)
        .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
      }
    }
    .width(this.capsuleWidthValue())
    .height(this.capsuleHeight)
    .clip(false)
  }
}
