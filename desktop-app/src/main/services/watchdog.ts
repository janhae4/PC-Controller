import { WindowsDriver } from '../drivers/windows';
import { SessionService } from './session';

export class WatchdogService {
  private driver: WindowsDriver;
  private session: SessionService;
  private timer: NodeJS.Timeout | null = null;
  private intervalMs: number;

  constructor(driver: WindowsDriver, session: SessionService, intervalMs: number = 1000) {
    this.driver = driver;
    this.session = session;
    this.intervalMs = intervalMs;
  }

  public start(): void {
    if (this.timer) return;

    this.timer = setInterval(() => {
      this.check();
    }, this.intervalMs);

    console.log('[WatchdogService] Started Dead Man Switch loop.');
  }

  public stop(): void {
    if (this.timer) {
      clearInterval(this.timer);
      this.timer = null;
    }
  }

  public check(): void {
    if (!this.session.getIsArmed()) return;

    const timeoutSec = this.session.getArmTimeoutSec();
    const lastHeartbeat = this.session.getLastHeartbeat();
    const elapsedSec = (Date.now() - lastHeartbeat) / 1000;

    if (elapsedSec > timeoutSec) {
      console.warn(`[Watchdog ALERT] No heartbeat for ${elapsedSec.toFixed(1)}s (timeout: ${timeoutSec}s). Auto-locking workstation now!`);

      this.driver.lockWorkStation();
      this.session.resetArmed();
    }
  }
}
