import { reminderAgentManager } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpStore } from '../model/WpStore';
import { WpRecList } from '../model/WpRecList';

const REC_NOTIFICATION_ID: number = 4322;

/**
 * Discover 更新提醒：使用系统提醒代理按频率重复（每天 / 每周一 / 每月 1 日 09:00）。
 * 与每日探索提醒使用独立的 reminderId / notificationId，互不取消。
 */
export class WpRecNotify {
  static async enable(freq: string): Promise<boolean> {
    await WpRecNotify.disable();
    const now: Date = new Date();
    const req: reminderAgentManager.ReminderRequestCalendar = {
      reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
      dateTime: {
        year: now.getFullYear(),
        month: now.getMonth() + 1,
        day: now.getDate(),
        hour: 9,
        minute: 0,
        second: 0
      },
      title: '发现已更新',
      content: '你的' + WpRecList.frequencyLabel(freq) + '发现阅读列表已准备好，打开看看新推荐的条目。',
      notificationId: REC_NOTIFICATION_ID,
      slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
      ringDuration: 0
    };
    if (freq === 'daily') {
      req.daysOfWeek = [1, 2, 3, 4, 5, 6, 7];
    } else if (freq === 'monthly') {
      req.dateTime.day = 1;
      req.repeatMonths = [1, 2, 3, 4, 5, 6, 7, 8, 9, 10, 11, 12];
      req.repeatDays = [1];
    } else {
      req.daysOfWeek = [1];
    }
    try {
      const id: number = await reminderAgentManager.publishReminder(req);
      await WpStore.setRecNotifyId(id);
      return true;
    } catch (err) {
      hilog.warn(0x0101, 'WpRecNotify', 'publish failed %{public}s', JSON.stringify(err));
      return false;
    }
  }

  static async disable(): Promise<void> {
    const id: number = WpStore.recNotifyId();
    if (id < 0) {
      return;
    }
    try {
      await reminderAgentManager.cancelReminder(id);
    } catch (err) {
      hilog.warn(0x0101, 'WpRecNotify', 'cancel failed %{public}s', JSON.stringify(err));
    }
    await WpStore.setRecNotifyId(-1);
  }
}