/**
 * 双击快捷操作的派发总线。
 *
 * 为什么不用 AppStorage：双击页签时改全局状态会让整棵树重绘，Tabs 会把当前页签弹回第 0 个
 * （实测日志：fire 之后 30ms 就出现 Tabs onChange index=0）。这里的总线是普通对象，
 * 页面只把自己的回调登记进来，主页面直接点对点调用，不产生任何状态变更。
 *
 * 约定：
 *   - 双击底栏页签 → fireTab(tab)：回到顶部 + 该页签的附加动作（探索刷新、搜索聚焦）
 *   - 双击页面标题栏 → fireBar(tab)：只回到顶部
 *   - 切页完成 → fireLate(tab)：需要在页面真正可见之后再做的事（例如要输入框焦点）
 */
export class WpTopBus {
  private tabHandlers: Record<string, () => void> = {};
  private barHandlers: Record<string, () => void> = {};
  private lateHandlers: Record<string, () => void> = {};

  /** 登记「双击页签」的响应 */
  onTab(tab: number, handler: () => void): void {
    this.tabHandlers[tab.toString()] = handler;
  }

  /** 登记「切页完成」的响应（此时该页已可见，适合要焦点） */
  onLate(tab: number, handler: () => void): void {
    this.lateHandlers[tab.toString()] = handler;
  }

  fireLate(tab: number): void {
    const handler: (() => void) | undefined = this.lateHandlers[tab.toString()];
    if (handler !== undefined) {
      handler();
    }
  }

  /** 登记「双击标题栏」的响应 */
  onBar(tab: number, handler: () => void): void {
    this.barHandlers[tab.toString()] = handler;
  }

  fireTab(tab: number): void {
    const handler: (() => void) | undefined = this.tabHandlers[tab.toString()];
    if (handler !== undefined) {
      handler();
    }
  }

  fireBar(tab: number): void {
    const handler: (() => void) | undefined = this.barHandlers[tab.toString()];
    if (handler !== undefined) {
      handler();
    }
  }
}