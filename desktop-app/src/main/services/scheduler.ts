import { WindowsDriver } from '../drivers/windows';
import { ScheduledPowerState } from '../types/protocol';

export class PowerSchedulerService {
  private driver: WindowsDriver;
  private isActive: boolean = false;
  private mode: string = '';
  private durationSeconds: number = 0;
  private remainingSeconds: number = 0;
  private targetTime: number = 0;
  private ticker: NodeJS.Timeout | null = null;

  constructor(driver: WindowsDriver) {
    this.driver = driver;
  }

  public schedulePower(mode: string, durationSeconds: number): ScheduledPowerState {
    this.cancelScheduledPower();

    this.isActive = true;
    this.mode = mode;
    this.durationSeconds = durationSeconds;
    this.remainingSeconds = durationSeconds;
    this.targetTime = Math.floor(Date.now() / 1000) + durationSeconds;

    console.log(`[PowerScheduler] Scheduled '${mode}' in ${durationSeconds}s.`);

    this.ticker = setInterval(() => {
      this.remainingSeconds--;
      if (this.remainingSeconds <= 0) {
        this.executePowerAction();
      }
    }, 1000);

    return this.getScheduledState();
  }

  public cancelScheduledPower(): void {
    if (this.ticker) {
      clearInterval(this.ticker);
      this.ticker = null;
    }
    this.isActive = false;
    this.mode = '';
    this.durationSeconds = 0;
    this.remainingSeconds = 0;
    this.targetTime = 0;
    console.log('[PowerScheduler] Scheduled timer cancelled.');
  }

  public getScheduledState(): ScheduledPowerState {
    return {
      is_active: this.isActive,
      mode: this.mode,
      remaining_seconds: this.remainingSeconds,
      total_seconds: this.durationSeconds,
      target_time: this.targetTime,
    };
  }

  private executePowerAction(): void {
    this.cancelScheduledPower();
    console.log(`[PowerScheduler] Executing scheduled power action: ${this.mode}`);

    switch (this.mode) {
      case 'lock':
        this.driver.lockWorkStation();
        break;
      case 'sleep':
        this.driver.sleep();
        break;
      case 'shutdown':
        this.driver.shutdown(0, true);
        break;
      default:
        this.driver.lockWorkStation();
    }
  }
}
