/**
 * 信纸模板定义（沉浸信纸单一样式；模板只在写信浮层底部工具条内选择）。
 * 历史遗留的 saveSelectedPaper/loadSelectedPaper（selectedPaper 持久化）无调用方，已移除。
 */
export interface TimePaperTemplate {
  id: string;
  name: Resource;
  opening: Resource;
  image: Resource;
  days: number;
}

export function getAllPaperTemplates(): TimePaperTemplate[] {
  return [
    { id: 'default', name: $r('app.string.time_default'), opening: $r('app.string.time_open_default'),
      image: $r('app.media.paper_default'), days: 1 },
    { id: 'blank', name: $r('app.string.time_blank'), opening: $r('app.string.time_open_blank'),
      image: $r('app.media.paper_blank'), days: 7 },
    { id: 'ruled', name: $r('app.string.time_ruled'), opening: $r('app.string.time_open_ruled'),
      image: $r('app.media.paper_ruled'), days: 0 },
    { id: 'grid', name: $r('app.string.time_grid'), opening: $r('app.string.time_open_grid'),
      image: $r('app.media.paper_grid'), days: 100 },
    { id: 'vintage', name: $r('app.string.time_vintage'), opening: $r('app.string.time_open_vintage'),
      image: $r('app.media.paper_vintage'), days: 180 },
    { id: 'minimal', name: $r('app.string.time_minimal'), opening: $r('app.string.time_open_minimal'),
      image: $r('app.media.paper_minimal'), days: 365 },
    { id: 'trail', name: $r('app.string.time_trail'), opening: $r('app.string.time_open_trail'),
      image: $r('app.media.paper_trail'), days: 14 },
    { id: 'snow', name: $r('app.string.time_snow'), opening: $r('app.string.time_open_snow'),
      image: $r('app.media.paper_snow'), days: 90 },
  ];
}
