import { audio } from '@kit.AudioKit';
import { abilityAccessCtrl, common, Permissions } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import speechRecognizer from '@hms.ai.speechRecognizer';
import { hilog } from '@kit.PerformanceAnalysisKit';

const WP_VOICE_TAG: string = 'WpVoice';
const WP_VOICE_SESSION: string = 'wikix_voice';
const WP_MIC_PERM: Permissions = 'ohos.permission.MICROPHONE';

/**
 * 语音搜索：系统 CoreSpeechKit 离线识别 + AudioCapturer 麦克风采集。
 * 不自己做 VAD，直接把 PCM 流喂给识别引擎；说完点停止即 finish。
 */
export class WpVoice {
  private static engine: speechRecognizer.SpeechRecognitionEngine | null = null;
  private static capturer: audio.AudioCapturer | null = null;
  private static recording: boolean = false;
  private static text: string = '';
  private static textCb: ((text: string) => void) | null = null;
  private static errCb: ((msg: string) => void) | null = null;
  private static stateCb: ((on: boolean) => void) | null = null;

  static isRecording(): boolean {
    return WpVoice.recording;
  }

  static async start(ctx: common.UIAbilityContext, onText: (text: string) => void,
    onError: (msg: string) => void, onState: (on: boolean) => void): Promise<void> {
    WpVoice.textCb = onText;
    WpVoice.errCb = onError;
    WpVoice.stateCb = onState;

    const atManager: abilityAccessCtrl.AtManager = abilityAccessCtrl.createAtManager();
    try {
      const authResults: number[] =
        (await atManager.requestPermissionsFromUser(ctx, [WP_MIC_PERM])).authResults;
      if (authResults.length > 0 && authResults[0] !== 0) {
        onError('没有麦克风权限，语音搜索用不了');
        return;
      }
    } catch (err) {
      hilog.error(0x0101, WP_VOICE_TAG, 'request permission failed');
      onError('麦克风权限申请失败');
      return;
    }

    WpVoice.text = '';
    const params: speechRecognizer.CreateEngineParams = {
      language: 'zh-CN',
      online: 1,
      extraParams: { 'locate': 'CN', 'recognizerMode': 'short' }
    };
    try {
      WpVoice.engine = await speechRecognizer.createEngine(params);
    } catch (err) {
      hilog.error(0x0101, WP_VOICE_TAG, 'createEngine failed');
      WpVoice.dispose();
      onError('本机没有可用的语音识别引擎');
      return;
    }

    const listener: speechRecognizer.RecognitionListener = {
      onStart: (sessionId: string, eventMessage: string) => {
        hilog.info(0x0101, WP_VOICE_TAG, 'onStart');
      },
      onEvent: (sessionId: string, eventCode: number, eventMessage: string) => {
      },
      onResult: (sessionId: string, result: speechRecognizer.SpeechRecognitionResult) => {
        if (result.result.length > 0) {
          WpVoice.text = result.result;
        }
      },
      onComplete: (sessionId: string, eventMessage: string) => {
        WpVoice.wrapUp();
      },
      onError: (sessionId: string, errorCode: number, errorMessage: string) => {
        hilog.error(0x0101, WP_VOICE_TAG, 'onError ' + errorCode.toString());
        WpVoice.recording = false;
        WpVoice.releaseCapturer();
        if (WpVoice.errCb !== null) {
          WpVoice.errCb('语音识别失败（' + errorCode.toString() + '）');
        }
        if (WpVoice.stateCb !== null) {
          WpVoice.stateCb(false);
        }
      }
    };
    WpVoice.engine.setListener(listener);

    const audioInfo: speechRecognizer.AudioInfo = {
      audioType: 'pcm',
      sampleRate: 16000,
      soundChannel: 1,
      sampleBit: 16,
      extraParams: { 'online': 1 }
    };
    WpVoice.engine.startListening({ sessionId: WP_VOICE_SESSION, audioInfo: audioInfo, extraParams: { 'online': 1 } });

    const capturerOptions: audio.AudioCapturerOptions = {
      streamInfo: {
        samplingRate: audio.AudioSamplingRate.SAMPLE_RATE_16000,
        channels: audio.AudioChannel.CHANNEL_1,
        sampleFormat: audio.AudioSampleFormat.SAMPLE_FORMAT_S16LE,
        encodingType: audio.AudioEncodingType.ENCODING_TYPE_RAW
      },
      capturerInfo: {
        source: audio.SourceType.SOURCE_TYPE_MIC,
        capturerFlags: 0
      }
    };
    try {
      WpVoice.capturer = await audio.createAudioCapturer(capturerOptions);
      WpVoice.capturer.on('readData', (buffer: ArrayBuffer) => {
        if (!WpVoice.recording || WpVoice.engine === null) {
          return;
        }
        try {
          WpVoice.engine.writeAudio(WP_VOICE_SESSION, new Uint8Array(buffer));
        } catch (err) {
          const e: BusinessError = err as BusinessError;
          hilog.error(0x0101, WP_VOICE_TAG, 'writeAudio ' + e.code.toString());
        }
      });
      await WpVoice.capturer.start();
    } catch (err) {
      hilog.error(0x0101, WP_VOICE_TAG, 'capturer failed');
      WpVoice.dispose();
      onError('麦克风打不开');
      return;
    }

    WpVoice.recording = true;
    onState(true);
  }

  /** 用户点停止：先停采集再通知引擎收尾，结果在 onComplete 里回吐 */
  static stop(): void {
    if (!WpVoice.recording) {
      return;
    }
    WpVoice.recording = false;
    WpVoice.releaseCapturer();
    if (WpVoice.engine !== null) {
      try {
        WpVoice.engine.finish(WP_VOICE_SESSION);
      } catch (err) {
        hilog.error(0x0101, WP_VOICE_TAG, 'finish failed');
        WpVoice.wrapUp();
      }
    } else {
      WpVoice.wrapUp();
    }
  }

  private static wrapUp(): void {
    WpVoice.recording = false;
    WpVoice.releaseCapturer();
    const text: string = WpVoice.text;
    WpVoice.dispose();
    if (WpVoice.stateCb !== null) {
      WpVoice.stateCb(false);
    }
    if (text.length > 0) {
      if (WpVoice.textCb !== null) {
        WpVoice.textCb(text);
      }
    } else if (WpVoice.errCb !== null) {
      WpVoice.errCb('没听清，再说一次');
    }
  }

  private static releaseCapturer(): void {
    if (WpVoice.capturer === null) {
      return;
    }
    const c: audio.AudioCapturer = WpVoice.capturer;
    WpVoice.capturer = null;
    c.stop().then(() => {
      c.release().catch((err: BusinessError) => {
        hilog.error(0x0101, WP_VOICE_TAG, 'release capturer failed');
      });
    }).catch((err: BusinessError) => {
      hilog.error(0x0101, WP_VOICE_TAG, 'stop capturer failed');
    });
  }

  private static dispose(): void {
    if (WpVoice.engine !== null) {
      const e: speechRecognizer.SpeechRecognitionEngine = WpVoice.engine;
      WpVoice.engine = null;
      try {
        e.shutdown();
      } catch (err) {
        hilog.error(0x0101, WP_VOICE_TAG, 'shutdown failed');
      }
    }
  }
}
