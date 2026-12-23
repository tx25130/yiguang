import { uiMaterial } from '@kit.ArkUI';
import { DEFAULT_STYLE, immersiveStyleFromKey } from '../common/BottomBarMaterial';

const TITLE_INSET: number = 16;

/**
 * 原生玻璃胶囊（参考 PuraPily 思路重写，不摘抄其代码）：
 * 原生沉浸材质必须放在 Navigation 的 title 作用域内才渲染；
 * 不支持原生材质时回退为背景模糊。
 */
@Component
export struct GlassCapsule {
  @Prop capsuleWidth: number = 88;
  @Prop capsuleHeight: number = 36;
  @BuilderParam content: () => void;
  @StorageLink('immersiveStyle') styleKey: string = DEFAULT_STYLE;

  private nativeSupported(): boolean {
    try {
      return uiMaterial.isImmersiveMaterialSupported();
    } catch (err) {
      return false;
    }
  }

  private capsuleMaterial(): uiMaterial.Material {
    return new uiMaterial.ImmersiveMaterial({
      style: immersiveStyleFromKey(this.styleKey),
      materialColor: Color.Transparent,
      colorInvert: true,
      applyShadow: false,
      interactive: true,
      lightEffect: { color: Color.White }
    });
  }

  @Builder
  materialTitle() {
    Stack({ alignContent: Alignment.TopStart }) {
      Button({ type: ButtonType.Normal, stateEffect: true }) {
        this.content()
      }
      .width(this.capsuleWidth)
      .height(this.capsuleHeight)
      .padding(0)
      .backgroundColor(Color.Transparent)
      .borderRadius(this.capsuleHeight / 2)
      .position({ x: TITLE_INSET, y: TITLE_INSET })
      .systemMaterial(this.capsuleMaterial())
    }
    .width(this.capsuleWidth + TITLE_INSET * 2)
    .height(this.capsuleHeight + TITLE_INSET * 2)
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      if (this.nativeSupported()) {
        Navigation() {
          Column().height(0)
        }
        .width(this.capsuleWidth + TITLE_INSET * 2)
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
        .width(this.capsuleWidth)
        .height(this.capsuleHeight)
        .borderRadius(this.capsuleHeight / 2)
        .backgroundBlurStyle(BlurStyle.COMPONENT_THIN)
      }
    }
    .width(this.capsuleWidth)
    .height(this.capsuleHeight)
    .clip(false)
  }
}
