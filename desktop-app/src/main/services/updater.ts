import { app, shell } from 'electron';
import https from 'node:https';
import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import os from 'node:os';
import { spawn } from 'node:child_process';

export interface UpdateInfo {
  hasUpdate: boolean;
  currentVersion: string;
  latestVersion: string;
  releaseNotes?: string;
  downloadUrl?: string;
  fileName?: string;
  publishedAt?: string;
}

export interface DownloadProgress {
  percent: number;
  transferredBytes: number;
  totalBytes: number;
}

export class UpdateService {
  private currentVersion: string;
  private githubRepo: string;
  private downloadedUpdatePath: string | null = null;
  private isChecking: boolean = false;
  private isDownloading: boolean = false;

  constructor(currentVersion: string = '1.0.0', githubRepo: string = 'janhae4/PC-Controller') {
    this.currentVersion = currentVersion;
    this.githubRepo = githubRepo;
  }

  public getCurrentVersion(): string {
    return this.currentVersion;
  }

  /**
   * Compare two semver strings (e.g. '1.0.1' > '1.0.0')
   */
  public isNewerVersion(remoteVersion: string, localVersion: string = this.currentVersion): boolean {
    const cleanRemote = remoteVersion.replace(/^v/, '').trim();
    const cleanLocal = localVersion.replace(/^v/, '').trim();

    const rParts = cleanRemote.split('.').map((p) => parseInt(p, 10) || 0);
    const lParts = cleanLocal.split('.').map((p) => parseInt(p, 10) || 0);

    for (let i = 0; i < Math.max(rParts.length, lParts.length); i++) {
      const r = rParts[i] || 0;
      const l = lParts[i] || 0;
      if (r > l) return true;
      if (r < l) return false;
    }
    return false;
  }

  /**
   * Check for updates via GitHub Releases API or custom update manifest
   */
  public async checkForUpdates(): Promise<UpdateInfo> {
    if (this.isChecking) {
      return {
        hasUpdate: false,
        currentVersion: this.currentVersion,
        latestVersion: this.currentVersion,
      };
    }

    this.isChecking = true;
    try {
      const release = await this.fetchLatestGitHubRelease();
      if (!release) {
        return {
          hasUpdate: false,
          currentVersion: this.currentVersion,
          latestVersion: this.currentVersion,
        };
      }

      const remoteTag = release.tag_name || release.name || '';
      const hasUpdate = this.isNewerVersion(remoteTag, this.currentVersion);

      // Find Windows setup/portable asset
      let downloadUrl = release.html_url;
      let fileName = 'PC Controller Setup.exe';

      if (Array.isArray(release.assets)) {
        const exeAsset = release.assets.find(
          (a: any) =>
            a.name && (a.name.endsWith('.exe') || a.name.endsWith('.msi') || a.name.endsWith('.zip'))
        );
        if (exeAsset && exeAsset.browser_download_url) {
          downloadUrl = exeAsset.browser_download_url;
          fileName = exeAsset.name;
        }
      }

      return {
        hasUpdate,
        currentVersion: this.currentVersion,
        latestVersion: remoteTag.replace(/^v/, ''),
        releaseNotes: (release.body as string).includes('Full Changelog') ? 'New improvements and bug fixes.' : release.body,
        downloadUrl,
        fileName,
        publishedAt: release.published_at,
      };
    } catch (err) {
      console.warn('[UpdateService] Update check encountered non-fatal error:', err);
      return {
        hasUpdate: false,
        currentVersion: this.currentVersion,
        latestVersion: this.currentVersion,
      };
    } finally {
      this.isChecking = false;
    }
  }

  /**
   * Download update binary with progress tracking
   */
  public async downloadUpdate(
    downloadUrl: string,
    onProgress?: (progress: DownloadProgress) => void
  ): Promise<string> {
    if (this.isDownloading) {
      throw new Error('Update is already downloading');
    }

    this.isDownloading = true;
    const tempDir = os.tmpdir();
    const destPath = path.join(tempDir, `pc-control-update-${Date.now()}.exe`);

    try {
      await this.downloadFile(downloadUrl, destPath, onProgress);
      this.downloadedUpdatePath = destPath;
      return destPath;
    } finally {
      this.isDownloading = false;
    }
  }

  /**
   * Launch installer and restart app
   */
  public installAndRestart(): void {
    if (!this.downloadedUpdatePath || !fs.existsSync(this.downloadedUpdatePath)) {
      throw new Error('No downloaded update ready to install.');
    }

    console.log(`[UpdateService] 🚀 Launching update installer: ${this.downloadedUpdatePath}`);

    // Spawn installer detached
    const child = spawn(this.downloadedUpdatePath, [], {
      detached: true,
      stdio: 'ignore',
    });
    child.unref();

    // Terminate current process
    (app as any).isQuitting = true;
    app.quit();
  }

  private fetchLatestGitHubRelease(): Promise<any> {
    return new Promise((resolve) => {
      const options = {
        hostname: 'api.github.com',
        path: `/repos/${this.githubRepo}/releases/latest`,
        headers: {
          'User-Agent': 'PC-Control-Desktop-Updater',
          Accept: 'application/vnd.github.v3+json',
        },
      };

      const req = https.get(options, (res) => {
        if (res.statusCode === 404 || res.statusCode === 403) {
          // No releases yet or rate limited
          return resolve(null);
        }

        let data = '';
        res.on('data', (chunk) => {
          data += chunk;
        });
        res.on('end', () => {
          try {
            const json = JSON.parse(data);
            resolve(json);
          } catch {
            resolve(null);
          }
        });
      });

      req.on('error', () => {
        resolve(null);
      });

      req.setTimeout(5000, () => {
        req.destroy();
        resolve(null);
      });
    });
  }

  private downloadFile(
    fileUrl: string,
    destPath: string,
    onProgress?: (progress: DownloadProgress) => void
  ): Promise<void> {
    return new Promise((resolve, reject) => {
      const getClient = fileUrl.startsWith('https:') ? https : http;

      const handleResponse = (res: http.IncomingMessage) => {
        if (res.statusCode && res.statusCode >= 300 && res.statusCode < 400 && res.headers.location) {
          // Handle redirect
          return this.downloadFile(res.headers.location, destPath, onProgress).then(resolve).catch(reject);
        }

        if (res.statusCode !== 200) {
          return reject(new Error(`Failed to download update: HTTP ${res.statusCode}`));
        }

        const totalBytes = parseInt(res.headers['content-length'] || '0', 10);
        let transferredBytes = 0;

        const fileStream = fs.createWriteStream(destPath);

        res.on('data', (chunk: Buffer) => {
          transferredBytes += chunk.length;
          fileStream.write(chunk);

          if (onProgress && totalBytes > 0) {
            onProgress({
              percent: Math.min(100, Math.round((transferredBytes / totalBytes) * 100)),
              transferredBytes,
              totalBytes,
            });
          }
        });

        res.on('end', () => {
          fileStream.end(() => resolve());
        });

        res.on('error', (err) => {
          fileStream.close();
          fs.rmSync(destPath, { force: true });
          reject(err);
        });
      };

      const req = getClient.get(fileUrl, { headers: { 'User-Agent': 'PC-Control-Updater' } }, handleResponse);
      req.on('error', (err) => {
        fs.rmSync(destPath, { force: true });
        reject(err);
      });
    });
  }
}
