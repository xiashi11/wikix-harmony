import { reminderAgentManager, workScheduler } from '@kit.BackgroundTasksKit';
import { notificationManager } from '@kit.NotificationKit';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { WpStore } from '../model/WpStore';

const REMINDER_ID: number = 4321;
const WORK_ID: number = 4321;

interface WpReminderItem {
  reminderId?: number;
}

/** 只取消每日探索提醒自己的 reminder，不动 Discover 的更新提醒 */
async function cancelOwnReminder(): Promise<void> {
  try {
    const list: reminderAgentManager.ReminderRequest[] = await reminderAgentManager.getValidReminders();
    const keepId: number = WpStore.recNotifyId();
    const items: WpReminderItem[] = list as WpReminderItem[];
    for (let i = 0; i < items.length; i++) {
      const id: number | undefined = items[i].reminderId;
      if (id !== undefined && id !== keepId) {
        const req: reminderAgentManager.ReminderRequest = list[i];
        if (req.notificationId === REMINDER_ID) {
          await reminderAgentManager.cancelReminder(id);
        }
      }
    }
  } catch (err) {
    hilog.warn(0x0101, 'WpReminder', 'cancel own failed %{public}s', JSON.stringify(err));
  }
}

/**
 * 每日探索提醒：每天 09:00 提醒一次。
 * 首选系统提醒代理（能直接按日历重复）；提醒代理不可用（如模拟器返回 1700002）时，
 * 自动退化为 WorkScheduler 每日延迟任务 + 自建本地通知，保证开关真实生效。
 */
export class WpReminder {
  /** 开启每日提醒；返回 true 表示已交给系统（提醒代理或延迟任务） */
  static async enable(ctx: common.UIAbilityContext): Promise<boolean> {
    if (await WpReminder.tryAgent()) {
      return true;
    }
    return await WpReminder.startWork(ctx);
  }

  private static async tryAgent(): Promise<boolean> {
    try {
      await cancelOwnReminder();
      const now: Date = new Date();
      const request: reminderAgentManager.ReminderRequestCalendar = {
        reminderType: reminderAgentManager.ReminderType.REMINDER_TYPE_CALENDAR,
        dateTime: {
          year: now.getFullYear(),
          month: now.getMonth() + 1,
          day: now.getDate(),
          hour: 9,
          minute: 0,
          second: 0
        },
        daysOfWeek: [1, 2, 3, 4, 5, 6, 7],
        title: '今天的维基百科',
        content: '历史上的今天、每日图片与每日精选已更新，打开看看。',
        notificationId: REMINDER_ID,
        slotType: notificationManager.SlotType.SOCIAL_COMMUNICATION,
        ringDuration: 0
      };
      await reminderAgentManager.publishReminder(request);
      hilog.info(0x0101, 'WpReminder', 'agent reminder published');
      return true;
    } catch (err) {
      hilog.warn(0x0101, 'WpReminder', 'agent failed %{public}s', JSON.stringify(err));
      return false;
    }
  }

  private static async startWork(ctx: common.UIAbilityContext): Promise<boolean> {
    try {
      const info: workScheduler.WorkInfo = {
        workId: WORK_ID,
        bundleName: ctx.abilityInfo.bundleName,
        abilityName: 'DailyWorkAbility',
        isRepeat: true,
        repeatCycleTime: 24 * 60 * 60 * 1000,
        isPersisted: true,
        networkType: workScheduler.NetworkType.NETWORK_TYPE_ANY
      };
      await workScheduler.startWork(info);
      hilog.info(0x0101, 'WpReminder', 'work scheduled');
      return true;
    } catch (err) {
      hilog.warn(0x0101, 'WpReminder', 'work failed %{public}s', JSON.stringify(err));
      return false;
    }
  }

  static async disable(): Promise<void> {
    await cancelOwnReminder();
    try {
      await workScheduler.stopWork({
        workId: WORK_ID,
        bundleName: 'org.wikipedia.harmony',
        abilityName: 'DailyWorkAbility'
      }, true);
    } catch (err) {
      hilog.warn(0x0101, 'WpReminder', 'stop work failed %{public}s', JSON.stringify(err));
    }
  }
}
