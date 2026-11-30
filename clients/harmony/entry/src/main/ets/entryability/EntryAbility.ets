import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { window } from '@kit.ArkUI';
import { AuthStore } from '../core/AuthStore';
import { PlayerManager } from '../core/PlayerManager';

export default class EntryAbility extends UIAbility {
  onCreate(_want: Want, _launchParam: AbilityConstant.LaunchParam): void {
    this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_DARK);
    AuthStore.getInstance().init(this.context);
    PlayerManager.getInstance().init(this.context);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        return;
      }
      windowStage.getMainWindow().then((win: window.Window) => {
        win.setWindowLayoutFullScreen(true).catch(() => {});
        win.setWindowSystemBarProperties({
          statusBarColor: '#00000000',
          statusBarContentColor: '#F7F8FA',
          navigationBarColor: '#0D0E12',
          navigationBarContentColor: '#F7F8FA'
        }).catch(() => {});
      }).catch(() => {});
    });
  }

  onDestroy(): void {
    PlayerManager.getInstance().release();
  }
}
