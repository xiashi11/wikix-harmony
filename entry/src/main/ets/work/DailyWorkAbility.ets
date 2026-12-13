import { WorkSchedulerExtensionAbility, workScheduler } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

/**
 * 每日提醒的延迟任务实现：提醒代理在部分设备/模拟器上不可用（1700002）时，
 * 改由 WorkScheduler 每天拉起一次，自己发一条本地通知。
 */
export default class DailyWorkAbility extends WorkSchedulerExtensionAbility {
  onWorkStart(work: workScheduler.WorkInfo): void {
    hilog.info(0x0101, 'WpReminder', 'work start %{public}d', work.workId);
    this.notifyToday();
  }

  onWorkStop(work: workScheduler.WorkInfo): void {
    hilog.info(0x0101, 'WpReminder', 'work stop %{public}d', work.workId);
  }

  private async notifyToday(): Promise<void> {
    try {
      const request: notificationManager.NotificationRequest = {
        id: 4321,
        content: {
          notificationContentType: notificationManager.ContentType.NOTIFICATION_CONTENT_BASIC_TEXT,
          normal: {
            title: '今天的维基百科',
            text: '历史上的今天、每日图片与每日精选已更新，打开看看。'
          }
        }
      };
      await notificationManager.publish(request);
      hilog.info(0x0101, 'WpReminder', 'notification published');
    } catch (err) {
      hilog.warn(0x0101, 'WpReminder', 'notification failed %{public}s', JSON.stringify(err));
    }
  }
}
