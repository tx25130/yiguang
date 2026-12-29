import { common } from '@kit.AbilityKit';
import { systemShare } from '@kit.ShareKit';
import { uniformTypeDescriptor } from '@kit.ArkData';

/** 通过系统分享面板分享应用介绍与下载链接；首页与时光页未选内容时共用同一份内容。 */
export async function shareAppIntro(ctx: common.UIAbilityContext): Promise<void> {
  const record: systemShare.SharedRecord = {
    utd: uniformTypeDescriptor.UniformDataType.PLAIN_TEXT,
    content: ctx.resourceManager.getStringSync($r('app.string.home_share_text').id),
    title: ctx.resourceManager.getStringSync($r('app.string.EntryAbility_label').id)
  };
  const shareData: systemShare.SharedData = new systemShare.SharedData(record);
  const controller: systemShare.ShareController = new systemShare.ShareController(shareData);
  await controller.show(ctx, {
    selectionMode: systemShare.SelectionMode.SINGLE,
    previewMode: systemShare.SharePreviewMode.DEFAULT
  });
}
