/*
 * Copyright (c) 2022 Huawei Device Co., Ltd.
 * Licensed under the Apache License, Version 2.0 (the "License");
 * you may not use this file except in compliance with the License.
 * You may obtain a copy of the License at
 *
 *     http://www.apache.org/licenses/LICENSE-2.0
 *
 * Unless required by applicable law or agreed to in writing, software
 * distributed under the License is distributed on an "AS IS" BASIS,
 * WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
 * See the License for the specific language governing permissions and
 * limitations under the License.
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

  // One-time callbacks for async operations
  private onResetCallback: (() => void) | null = null;
  private onPrepareCallback: (() => void) | null = null;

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

        // Handle one-time callbacks first
        if (state === 'idle' && this.onResetCallback) {
          let cb = this.onResetCallback;
          this.onResetCallback = null;
          cb();
          return; // Don't process further for reset transitions
        }

        if (state === 'prepared' && this.onPrepareCallback) {
          let cb = this.onPrepareCallback;
          this.onPrepareCallback = null;
          this.onPrepared();
          cb();
          return;
        }

        // Normal state handling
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
      hilog.info(DOMAIN, TAG, 'duration: %{public}d ms', dur);
      if (this.durationChangedListener) {
        this.durationChangedListener(dur);
      }
    }
  }

  private onSongCompleted(): void {
    hilog.info(DOMAIN, TAG, 'song completed');
    this.notifyPlayingStatus(false);
    let nextIndex = this.index + 1;
    if (nextIndex >= this.playlist.audioFiles.length) {
      nextIndex = 0;
    }
    this.currentTimeMs = 0;
    this.loadSong(nextIndex, true);
  }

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
    hilog.info(DOMAIN, TAG, 'scanSongs');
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

  setOnStatusChangedListener(cb: (isPlaying: boolean) => void): void { this.statusChangedListener = cb; }
  setOnPlayingProgressListener(cb: (timeMs: number) => void): void { this.playingProgressListener = cb; }
  setOnSongChangedListener(cb: (index: number) => void): void { this.songChangedListener = cb; }
  setOnDurationChangedListener(cb: (durationMs: number) => void): void { this.durationChangedListener = cb; }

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

  /**
   * Load a song with proper reset sequence.
   * Returns when the song is prepared and ready to play.
   */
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
    hilog.info(DOMAIN, TAG, '>>> loadSong: %{public}s (state=%{public}s)', fileName, this.playerState);

    // Step 1: Reset if needed
    if (this.playerState !== 'idle') {
      hilog.info(DOMAIN, TAG, 'resetting...');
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
      hilog.info(DOMAIN, TAG, 'reset done');
    }

    // Step 2: Set new source and wait for prepare
    this.index = songIndex;
    this.currentTimeMs = 0;

    try {
      let rawFd = await this.resMgr.getRawFd(fileName);
      hilog.info(DOMAIN, TAG, 'fd obtained: %{public}s', fileName);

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

      hilog.info(DOMAIN, TAG, 'prepared: %{public}s', fileName);

      // Notify UI
      if (this.songChangedListener) {
        this.songChangedListener(songIndex);
      }

      // Auto-play
      if (autoPlay) {
        this.doPlay(0);
      }
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'loadSong failed: %{public}s', fileName);
    }
  }

  // Keep preLoad as alias for compatibility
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

  private doPlay(seekTo: number): void {
    if (!this.player) {
      return;
    }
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
    if (!this.player) {
      return;
    }
    if (startPlay) {
      if (this.playerState === 'prepared') {
        let seek = seekTo > 0 ? seekTo : (this.currentTimeMs > 0 ? this.currentTimeMs : 0);
        this.doPlay(seek);
      } else if (this.playerState === 'paused') {
        // Resume from pause
        this.notifyPlayingStatus(true);
        this.player.play();
        if (seekTo > 0) {
          this.player.seek(seekTo);
        }
      } else {
        hilog.warn(DOMAIN, TAG, 'play: unexpected state %{public}s', this.playerState);
      }
    } else if (seekTo > 0) {
      this.currentTimeMs = seekTo;
      if (this.playingProgressListener) {
        this.playingProgressListener(seekTo);
      }
    }
  }

  pause(): void {
    if (!this.isPlaying || !this.player) {
      return;
    }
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
    if (!this.isPlaying || !this.player) {
      return;
    }
    this.notifyPlayingStatus(false);
    this.player.stop();
  }
}

export interface PlayStatus {
  uri: string;
  seekTo: number;
  isPlaying: boolean;
}
