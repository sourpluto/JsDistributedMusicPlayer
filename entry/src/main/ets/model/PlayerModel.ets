/*
 * 全局播放器模型（单例）
 * - 页面切换不停止播放
 * - 多页面共享同一播放器状态
 */

import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { resourceManager } from '@kit.LocalizationKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[PlayerModel]';
const AUDIO_EXT = ['.mp3', '.wav', '.flac', '.m4a', '.ogg', '.aac', '.wma'];

export class Song {
  name: string;
  fileUri: string;
  duration: number;

  constructor(name: string, fileUri: string, duration: number) {
    this.name = name;
    this.fileUri = fileUri;
    this.duration = duration;
  }
}

export class Playlist {
  audioFiles: Song[] = [];
}

export class PlayerModel {
  private static instance: PlayerModel | null = null;

  isPlaying: boolean = false;
  playlist: Playlist = new Playlist();
  index: number = 0;

  private player: media.AVPlayer | null = null;
  private playerState: string = 'idle';
  private resMgr: resourceManager.ResourceManager | null = null;

  private statusChangedListener: ((isPlaying: boolean) => void) | null = null;
  private playingProgressListener: ((timeMs: number) => void) | null = null;
  private songChangedListener: ((index: number) => void) | null = null;
  private durationChangedListener: ((durationMs: number) => void) | null = null;

  private intervalID: number = -1;
  private currentTimeMs: number = 0;

  private onResetCallback: (() => void) | null = null;
  private onPrepareCallback: (() => void) | null = null;

  static getInstance(): PlayerModel {
    if (!PlayerModel.instance) {
      PlayerModel.instance = new PlayerModel();
    }
    return PlayerModel.instance;
  }

  setResourceManager(mgr: resourceManager.ResourceManager): void {
    this.resMgr = mgr;
  }

  async initPlayer(): Promise<void> {
    if (this.player) {
      return;
    }
    try {
      this.player = await media.createAVPlayer();
      this.playerState = 'idle';
      hilog.info(DOMAIN, TAG, 'createAVPlayer success');

      this.player.on('stateChange', (state: string) => {
        let prevState = this.playerState;
        this.playerState = state;
        hilog.info(DOMAIN, TAG, 'state: %{public}s -> %{public}s', prevState, state);

        if (state === 'idle' && this.onResetCallback) {
          let cb = this.onResetCallback;
          this.onResetCallback = null;
          cb();
          return;
        }

        if (state === 'prepared' && this.onPrepareCallback) {
          let cb = this.onPrepareCallback;
          this.onPrepareCallback = null;
          this.onPrepared();
          cb();
          return;
        }

        switch (state) {
          case 'initialized':
            this.player!.prepare();
            break;
          case 'prepared':
            this.onPrepared();
            break;
          case 'completed':
            this.onSongCompleted();
            break;
        }
      });

      this.player.on('error', (err: BusinessError) => {
        hilog.error(DOMAIN, TAG, 'player error: %{public}d', err.code);
      });
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'createAVPlayer failed');
    }
  }

  private onPrepared(): void {
    if (this.player && this.index >= 0 && this.index < this.playlist.audioFiles.length) {
      let dur = this.player.duration;
      this.playlist.audioFiles[this.index].duration = dur;
      if (this.durationChangedListener) {
        this.durationChangedListener(dur);
      }
    }
  }

  private onSongCompleted(): void {
    this.notifyPlayingStatus(false);
    let nextIndex = this.index + 1;
    if (nextIndex >= this.playlist.audioFiles.length) {
      nextIndex = 0;
    }
    this.currentTimeMs = 0;
    this.loadSong(nextIndex, true);
  }

  /** 释放播放器资源（仅在应用退出时调用） */
  release(): void {
    if (this.player) {
      this.player.release();
      this.player = null;
    }
    this.cancelTimer();
  }

  async restorePlayingStatus(status: PlayStatus, callback: (index: number) => void): Promise<void> {
    for (let i = 0; i < this.playlist.audioFiles.length; i++) {
      if (this.playlist.audioFiles[i].fileUri === status.uri) {
        await this.loadSong(i, false);
        if (status.isPlaying) {
          this.doPlay(status.seekTo);
        }
        callback(i);
        return;
      }
    }
    callback(-1);
  }

  async scanSongs(): Promise<void> {
    this.playlist = new Playlist();
    if (!this.resMgr) {
      return;
    }
    try {
      let fileList = await this.resMgr.getRawFileList('');
      for (let fileName of fileList) {
        let lower = fileName.toLowerCase();
        for (let ext of AUDIO_EXT) {
          if (lower.endsWith(ext)) {
            let name = fileName.substring(0, fileName.length - ext.length);
            this.playlist.audioFiles.push(new Song(name, fileName, 0));
            break;
          }
        }
      }
      hilog.info(DOMAIN, TAG, 'found %{public}d songs', this.playlist.audioFiles.length);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'scanSongs failed');
    }
  }

  /* ---- 监听器（页面级注册/注销） ---- */
  setOnStatusChangedListener(cb: (isPlaying: boolean) => void): void { this.statusChangedListener = cb; }
  setOnPlayingProgressListener(cb: (timeMs: number) => void): void { this.playingProgressListener = cb; }
  setOnSongChangedListener(cb: (index: number) => void): void { this.songChangedListener = cb; }
  setOnDurationChangedListener(cb: (durationMs: number) => void): void { this.durationChangedListener = cb; }

  /** 页面销毁时清除监听器引用 */
  clearListeners(): void {
    this.statusChangedListener = null;
    this.playingProgressListener = null;
    this.songChangedListener = null;
    this.durationChangedListener = null;
  }

  notifyPlayingStatus(isPlaying: boolean): void {
    this.isPlaying = isPlaying;
    if (this.statusChangedListener) {
      this.statusChangedListener(isPlaying);
    }
    if (isPlaying) {
      this.startTimer();
    } else {
      this.cancelTimer();
    }
  }

  private startTimer(): void {
    if (this.intervalID >= 0) {
      return;
    }
    this.intervalID = setInterval(() => {
      if (this.player && this.isPlaying) {
        this.currentTimeMs = this.player.currentTime;
        if (this.playingProgressListener) {
          this.playingProgressListener(this.currentTimeMs);
        }
      }
    }, 500);
  }

  private cancelTimer(): void {
    if (this.intervalID >= 0) {
      clearInterval(this.intervalID);
      this.intervalID = -1;
    }
  }

  async loadSong(songIndex: number, autoPlay: boolean): Promise<void> {
    if (songIndex < 0 || songIndex >= this.playlist.audioFiles.length) {
      return;
    }
    if (!this.player) {
      await this.initPlayer();
    }
    if (!this.player || !this.resMgr) {
      return;
    }

    let fileName = this.playlist.audioFiles[songIndex].fileUri;
    hilog.info(DOMAIN, TAG, 'loadSong: %{public}s (state=%{public}s)', fileName, this.playerState);

    if (this.playerState !== 'idle') {
      await new Promise<void>((resolve) => {
        this.onResetCallback = resolve;
        this.player!.reset();
        setTimeout(() => {
          if (this.onResetCallback) {
            this.onResetCallback = null;
            resolve();
          }
        }, 2000);
      });
      this.playerState = 'idle';
    }

    this.index = songIndex;
    this.currentTimeMs = 0;

    try {
      let rawFd = await this.resMgr.getRawFd(fileName);

      await new Promise<void>((resolve) => {
        this.onPrepareCallback = resolve;
        this.player!.fdSrc = { fd: rawFd.fd, offset: rawFd.offset, length: rawFd.length };
        setTimeout(() => {
          if (this.onPrepareCallback) {
            this.onPrepareCallback = null;
            resolve();
          }
        }, 5000);
      });

      if (this.songChangedListener) {
        this.songChangedListener(songIndex);
      }

      if (autoPlay) {
        this.doPlay(0);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'loadSong failed: %{public}s', fileName);
    }
  }

  async preLoad(index: number): Promise<void> {
    return this.loadSong(index, false);
  }

  getDuration(): number {
    if (this.index >= 0 && this.index < this.playlist.audioFiles.length) {
      return this.playlist.audioFiles[this.index].duration;
    }
    return 0;
  }

  getCurrentMs(): number {
    return this.currentTimeMs;
  }

  /** 获取当前歌曲名称 */
  getCurrentSongName(): string {
    if (this.index >= 0 && this.index < this.playlist.audioFiles.length) {
      return this.playlist.audioFiles[this.index].name;
    }
    return '';
  }

  /** 是否有歌曲在播放队列中 */
  hasSongLoaded(): boolean {
    return this.playlist.audioFiles.length > 0;
  }

  private doPlay(seekTo: number): void {
    if (!this.player) return;
    if (this.playerState !== 'prepared') {
      hilog.warn(DOMAIN, TAG, 'doPlay: not prepared (state=%{public}s)', this.playerState);
      return;
    }
    this.notifyPlayingStatus(true);
    this.player.play();
    if (seekTo > 0) {
      this.player.seek(seekTo);
    }
  }

  play(seekTo: number, startPlay: boolean): void {
    if (!this.player) return;
    if (startPlay) {
      if (this.playerState === 'prepared') {
        let seek = seekTo > 0 ? seekTo : (this.currentTimeMs > 0 ? this.currentTimeMs : 0);
        this.doPlay(seek);
      } else if (this.playerState === 'paused') {
        this.notifyPlayingStatus(true);
        this.player.play();
        if (seekTo > 0) {
          this.player.seek(seekTo);
        }
      }
    } else if (seekTo > 0) {
      this.currentTimeMs = seekTo;
      if (this.playingProgressListener) {
        this.playingProgressListener(seekTo);
      }
    }
  }

  pause(): void {
    if (!this.isPlaying || !this.player) return;
    this.notifyPlayingStatus(false);
    this.player.pause();
  }

  seek(ms: number): void {
    this.currentTimeMs = ms;
    if (this.player) {
      try {
        this.player.seek(ms);
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'seek error');
      }
    }
    if (this.playingProgressListener) {
      this.playingProgressListener(ms);
    }
  }

  stop(): void {
    if (!this.isPlaying || !this.player) return;
    this.notifyPlayingStatus(false);
    this.player.stop();
  }
}

export interface PlayStatus {
  uri: string;
  seekTo: number;
  isPlaying: boolean;
}
