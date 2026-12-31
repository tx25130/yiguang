/** 识别系统节假日日历（如“常用节假日”）：桌面卡片与应用内日历统一不展示其日程。 */
export function isHolidayCalendar(name: string, type: string, displayName: string = ''): boolean {
  if (type.trim().toLowerCase() === 'holiday') {
    return true;
  }
  return name === 'CN' && displayName === '常用节假日';
}
