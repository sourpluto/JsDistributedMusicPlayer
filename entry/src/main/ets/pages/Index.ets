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

import { Want } from '@kit.AbilityKit';
import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { display } from '@kit.ArkUI';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { resourceManager } from '@kit.LocalizationKit';
import { RemoteDeviceModel, DeviceItem } from '../model/RemoteDeviceModel';
import { PlayerModel, PlayStatus, Song } from '../model/PlayerModel';
import { KvStoreModel } from '../model/KvStoreModel';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[IndexPage]';
const REMOTE_ABILITY_STARTED = 'remoteAbilityStarted';

function getShownTimer(ms: number): string {
  let seconds = Math.floor(ms / 1000);
  let sec = seconds % 60;
  let min = (seconds - sec) / 60;
  let secStr: string = sec < 10 ? '0' + sec : '' + sec;
  let minStr: string = min < 10 ? '0' + min : '' + min;
  return minStr + ':' + secStr;
}

@Entry
@Component
struct Index {
  // --- song info ---
  @State title: string = '扫描歌曲中...';
  @State currentTimeText: string = '00:00';
  @State totalTimeText: string = '00:00';
  @State totalMs: number = 0;
  @State currentProgress: number = 0;
  // --- play/pause icon ---
  @State btnPlaySrc: Resource = $r('app.media.ic_play');
  // --- album cover ---
  @State albumSrc: Resource = $r('app.media.album');
  @State albumRotation: number = 0;
  // --- liked ---
  @State isLiked: boolean = false;
  // --- dialog ---
  @State isDialogShowing: boolean = false;
  @State deviceList: DeviceItem[] = [];
  // --- playlist ---
  @State showPlaylist: boolean = false;
  // --- internal flags ---
  private isSwitching: boolean = false;
  private isSeeking: boolean = false;
  private hasInitialized: boolean = false;
  private likedSet: Set<number> = new Set();

  private remoteDeviceModel: RemoteDeviceModel = new RemoteDeviceModel();
  private playerModel: PlayerModel = new PlayerModel();
  private kvStoreModel: KvStoreModel = new KvStoreModel();
  private resMgr: resourceManager.ResourceManager | null = null;

  aboutToAppear(): void {
    let context = getContext(this) as common.UIAbilityContext;
    this.resMgr = context.resourceManager;
    this.playerModel.setResourceManager(this.resMgr);
    this.grantPermission();
    this.initDisplay();
    this.initDeviceList();
    this.initPlayer();
  }

  aboutToDisappear(): void {
    this.playerModel.release();
    this.remoteDeviceModel.unregisterDeviceListCallback();
  }

  private grantPermission(): void {
    let context = getContext(this) as common.UIAbilityContext;
    let atManager = abilityAccessCtrl.createAtManager();
    try {
      atManager.requestPermissionsFromUser(context, ['ohos.permission.DISTRIBUTED_DATASYNC'])
        .then(() => hilog.info(DOMAIN, TAG, 'permission ok'))
        .catch((err: BusinessError) => hilog.error(DOMAIN, TAG, 'permission fail: %{public}s', err.message));
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'permission exception');
    }
  }

  private initDisplay(): void {
    try {
      display.getDefaultDisplaySync();
      this.hasInitialized = true;
    } catch (err) {
      this.hasInitialized = true;
    }
  }

  private initDeviceList(): void {
    this.deviceList = [{ name: '本机', id: 'localhost' }];
  }

  private initPlayer(): void {
    // Play status listener
    this.playerModel.setOnStatusChangedListener((isPlaying: boolean) => {
      this.btnPlaySrc = isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play');
      // Control rotation animation
      this.albumRotation = isPlaying ? 360 : this.albumRotation % 360;
    });

    // Progress listener (only update UI when not seeking via slider)
    this.playerModel.setOnPlayingProgressListener((timeMs: number) => {
      if (!this.isSeeking) {
        this.currentTimeText = getShownTimer(timeMs);
        if (this.totalMs > 0) {
          this.currentProgress = Math.floor(timeMs / this.totalMs * 100);
        }
      }
    });

    // Song changed (auto-next / manual switch)
    this.playerModel.setOnSongChangedListener((index: number) => {
      this.refreshSongInfo(index);
    });

    // Duration available after prepare
    this.playerModel.setOnDurationChangedListener((durMs: number) => {
      this.totalMs = durMs;
      this.totalTimeText = getShownTimer(durMs);
    });

    // Scan songs then load first
    this.playerModel.scanSongs().then(() => {
      let count = this.playerModel.playlist.audioFiles.length;
      if (count === 0) {
        this.title = '未找到音频文件';
        return;
      }
      this.restoreFromWant();
    });
  }

  private restoreFromWant(): void {
    let want: Want | undefined = AppStorage.get<Want>('startupWant');
    if (want && want.parameters) {
      let params = want.parameters as Record<string, Object>;
      let uri = params['uri'] as string;
      if (uri) {
        let status: PlayStatus = {
          uri: uri,
          seekTo: params['seekTo'] as number,
          isPlaying: params['isPlaying'] as boolean
        };
        this.kvStoreModel.broadcastMessage(REMOTE_ABILITY_STARTED);
        this.playerModel.restorePlayingStatus(status, (idx: number) => {
          if (idx >= 0) {
            this.refreshSongInfo(idx);
          } else {
            this.loadAndPlay(0);
          }
        });
        return;
      }
    }
    this.loadAndPlay(0);
  }

  private loadAndPlay(idx: number): void {
    if (this.playerModel.playlist.audioFiles.length === 0) {
      return;
    }
    this.playerModel.loadSong(idx, false).then(() => {
      this.refreshSongInfo(idx);
    });
  }

  private refreshSongInfo(idx: number): void {
    let songs = this.playerModel.playlist.audioFiles;
    if (idx < 0 || idx >= songs.length) {
      return;
    }
    this.title = songs[idx].name;
    this.albumSrc = (idx % 2 === 0) ? $r('app.media.album') : $r('app.media.album2');
    this.isLiked = this.likedSet.has(idx);
    this.totalMs = this.playerModel.getDuration();
    this.totalTimeText = getShownTimer(this.totalMs);
    this.currentTimeText = '00:00';
    this.currentProgress = 0;
  }

  // --- song switching ---
  private switchSong(idx: number): void {
    if (this.isSwitching || idx === this.playerModel.index ||
      idx < 0 || idx >= this.playerModel.playlist.audioFiles.length) {
      return;
    }
    this.isSwitching = true;
    this.currentProgress = 0;
    this.currentTimeText = '00:00';
    this.playerModel.loadSong(idx, true).then(() => {
      this.refreshSongInfo(idx);
      this.isSwitching = false;
    });
  }

  private onPrev(): void {
    if (this.isSwitching) {
      return;
    }
    let len = this.playerModel.playlist.audioFiles.length;
    if (len === 0) {
      return;
    }
    let prev = this.playerModel.index - 1;
    if (prev < 0) {
      prev = len - 1;
    }
    this.switchSong(prev);
  }

  private onNext(): void {
    if (this.isSwitching) {
      return;
    }
    let len = this.playerModel.playlist.audioFiles.length;
    if (len === 0) {
      return;
    }
    let next = this.playerModel.index + 1;
    if (next >= len) {
      next = 0;
    }
    this.switchSong(next);
  }

  private onPlayPause(): void {
    if (this.isSwitching || this.playerModel.playlist.audioFiles.length === 0) {
      return;
    }
    if (this.playerModel.isPlaying) {
      this.playerModel.pause();
    } else {
      // If duration unknown, reload and play
      if (this.playerModel.getDuration() === 0) {
        this.playerModel.loadSong(this.playerModel.index, true).then(() => {
          this.refreshSongInfo(this.playerModel.index);
        });
      } else {
        this.playerModel.play(-1, true);
      }
    }
  }

  // --- like toggle ---
  private toggleLike(): void {
    let idx = this.playerModel.index;
    if (this.likedSet.has(idx)) {
      this.likedSet.delete(idx);
      this.isLiked = false;
    } else {
      this.likedSet.add(idx);
      this.isLiked = true;
    }
  }

  // --- distributed ---
  private onDistribute(): void {
    this.remoteDeviceModel.registerDeviceListCallback(() => {
      this.deviceList = this.remoteDeviceModel.getDeviceItemList();
    });
    this.isDialogShowing = true;
  }

  private onDeviceSelect(deviceId: string): void {
    if (deviceId === 'localhost') {
      this.isDialogShowing = false;
      return;
    }
    let discoverList = this.remoteDeviceModel.discoverList;
    let found = false;
    for (let d of discoverList) {
      if (d.deviceId === deviceId) { found = true; break; }
    }
    if (found) {
      this.remoteDeviceModel.authDevice(deviceId, () => {
        for (let d of this.remoteDeviceModel.deviceList) {
          if (d.deviceId === deviceId) { this.doContinuation(d.deviceId); return; }
        }
      });
    } else {
      for (let d of this.remoteDeviceModel.deviceList) {
        if (d.deviceId === deviceId) { this.doContinuation(d.deviceId); return; }
      }
    }
  }

  private doContinuation(deviceId: string): void {
    let songs = this.playerModel.playlist.audioFiles;
    let idx = this.playerModel.index;
    let params: Record<string, Object> = (idx >= 0 && idx < songs.length)
      ? { 'uri': songs[idx].fileUri, 'seekTo': this.playerModel.getCurrentMs(), 'isPlaying': this.playerModel.isPlaying }
      : { 'uri': '', 'seekTo': 0, 'isPlaying': false };

    let want: Want = {
      bundleName: 'ohos.samples.distributedmusicplayer',
      abilityName: 'EntryAbility',
      deviceId: deviceId,
      parameters: params
    };

    let timerId = setTimeout(() => {
      (getContext(this) as common.UIAbilityContext).terminateSelf();
    }, 3000);

    this.kvStoreModel.setOnMessageReceivedListener(REMOTE_ABILITY_STARTED, () => {
      clearTimeout(timerId);
      (getContext(this) as common.UIAbilityContext).terminateSelf();
    });

    (getContext(this) as common.UIAbilityContext).startAbility(want)
      .then(() => hilog.info(DOMAIN, TAG, 'continuation ok'))
      .catch((err: BusinessError) => hilog.error(DOMAIN, TAG, 'continuation fail'));
    this.isDialogShowing = false;
  }

  private dismissDialog(): void {
    this.remoteDeviceModel.unregisterDeviceListCallback();
    this.isDialogShowing = false;
  }

  // ==================== UI ====================

  build() {
    Stack() {
      // === main layout ===
      Column() {
        if (this.hasInitialized) {
          // --- top bar: song name + like ---
          Row() {
            Text(this.title)
              .fontSize(19)
              .fontColor('#FFFFFF')
              .fontWeight(FontWeight.Bold)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            // Like button
            Text(this.isLiked ? '♥' : '♡')
              .fontSize(24)
              .fontColor(this.isLiked ? '#FF4081' : '#88FFFFFF')
              .width(32)
              .textAlign(TextAlign.Center)
              .margin({ left: 8 })
              .onClick(() => { this.toggleLike(); })
          }
          .width('100%')
          .padding({ top: 12, bottom: 8 })
          .alignItems(VerticalAlign.Center)

          // --- album cover ---
          Stack() {
            Image(this.albumSrc)
              .objectFit(ImageFit.Contain)
              .width('65%')
              .aspectRatio(1)
              .borderRadius(16)
              .rotate({ angle: this.albumRotation })
              .animation({
                duration: 20000,
                curve: Curve.Linear,
                iterations: -1,
                playMode: PlayMode.Normal
              })
              .onClick(() => { this.showPlaylist = true; })
          }
          .width('100%')
          .layoutWeight(1)

          // --- progress ---
          Column() {
            Slider({
              value: this.currentProgress,
              min: 0,
              max: 100,
              style: SliderStyle.OutSet
            })
              .width('100%')
              .blockColor('#CCE7FF')
              .trackColor('#33666666')
              .selectedColor('#64CCE7FF')
              .onChange((value: number, mode: SliderChangeMode) => {
                this.currentProgress = value;
                if (this.totalMs <= 0 || isNaN(this.totalMs)) {
                  return;
                }
                let ms = value / 100 * this.totalMs;
                this.currentTimeText = getShownTimer(ms);

                if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                  this.isSeeking = true;
                } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                  this.isSeeking = false;
                  this.playerModel.seek(ms);
                }
              })

            Row() {
              Text(this.currentTimeText)
                .fontColor('#CCCCCC')
                .fontSize(12)
                .fontFamily('monospace')
              Blank()
              Text(this.totalTimeText)
                .fontColor('#CCCCCC')
                .fontSize(12)
                .fontFamily('monospace')
            }
            .width('100%')
            .margin({ top: 2 })
          }
          .width('100%')
          .margin({ bottom: '6%' })

          // --- control bar ---
          Row() {
            // 播放列表
            Text('📋')
              .fontSize(22)
              .width('12%')
              .textAlign(TextAlign.Center)
              .onClick(() => { this.showPlaylist = true; })

            // 上一首
            Image($r('app.media.ic_play_previous'))
              .width('16%')
              .aspectRatio(1)
              .fillColor('#FFFFFF')
              .onClick(() => { this.onPrev(); })

            // 播放/暂停
            Image(this.btnPlaySrc)
              .width('20%')
              .aspectRatio(1)
              .fillColor('#FFFFFF')
              .onClick(() => { this.onPlayPause(); })

            // 下一首
            Image($r('app.media.ic_play_next'))
              .width('16%')
              .aspectRatio(1)
              .fillColor('#FFFFFF')
              .onClick(() => { this.onNext(); })

            // 流转
            Text('🔄')
              .fontSize(22)
              .width('12%')
              .textAlign(TextAlign.Center)
              .onClick(() => { this.onDistribute(); })
          }
          .width('100%')
          .justifyContent(FlexAlign.SpaceEvenly)
          .alignItems(VerticalAlign.Center)
          .margin({ bottom: '5%' })
        }
      }
      .width('100%')
      .height('100%')
      .backgroundImage($r('app.media.bg_blurry'))
      .backgroundImageSize(ImageSize.Cover)
      .padding({ left: '5%', right: '5%' })

      // === device picker dialog ===
      if (this.isDialogShowing) {
        Column() {
          Text('选择设备')
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .width('100%')
            .textAlign(TextAlign.Center)
            .padding(16)

          List({ space: 5 }) {
            ForEach(this.deviceList, (item: DeviceItem) => {
              ListItem() {
                Row() {
                  Text(item.name)
                    .fontSize(14)
                    .layoutWeight(1)
                  Radio({ value: item.id, group: 'deviceGroup' })
                    .checked(item.id === 'localhost')
                    .onChange((checked: boolean) => {
                      if (checked) { this.onDeviceSelect(item.id); }
                    })
                }
                .width('100%')
                .height(40)
                .padding({ left: 16, right: 16 })
              }
            }, (item: DeviceItem) => item.id)
          }
          .width('100%')
          .constraintSize({ maxHeight: 200 })

          Button('关闭')
            .type(ButtonType.Normal)
            .width('100%')
            .fontSize(16)
            .onClick(() => { this.dismissDialog(); })
        }
        .width('80%')
        .backgroundColor(Color.White)
        .borderRadius(12)
      }

      // === playlist panel ===
      if (this.showPlaylist) {
        // backdrop
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#80000000')
          .onClick(() => { this.showPlaylist = false; })

        // panel
        Column() {
          Row() {
            Text('播放列表')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .layoutWeight(1)

            Text('✕')
              .fontSize(18)
              .fontColor('#AAAAAA')
              .width(28)
              .textAlign(TextAlign.Center)
              .onClick(() => { this.showPlaylist = false; })
          }
          .width('100%')
          .padding({ left: 20, right: 16, top: 16, bottom: 10 })

          if (this.playerModel.playlist.audioFiles.length === 0) {
            Text('暂无歌曲')
              .fontSize(14)
              .fontColor('#888888')
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 40 })
          }

          List({ space: 0 }) {
            ForEach(this.playerModel.playlist.audioFiles, (song: Song, index: number) => {
              ListItem() {
                Row() {
                  // like indicator
                  Text(this.likedSet.has(index) ? '♥' : '♡')
                    .fontSize(16)
                    .fontColor(this.likedSet.has(index) ? '#FF4081' : '#555555')
                    .width(28)
                    .textAlign(TextAlign.Center)
                    .onClick(() => {
                      if (this.likedSet.has(index)) {
                        this.likedSet.delete(index);
                      } else {
                        this.likedSet.add(index);
                      }
                      if (index === this.playerModel.index) {
                        this.isLiked = this.likedSet.has(index);
                      }
                    })

                  Text(song.name)
                    .fontSize(14)
                    .fontColor(index === this.playerModel.index ? '#CCE7FF' : '#CCCCCC')
                    .fontWeight(index === this.playerModel.index ? FontWeight.Bold : FontWeight.Normal)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                    .margin({ left: 8 })
                }
                .width('100%')
                .height(46)
                .padding({ left: 16, right: 16 })
                .onClick(() => {
                  this.showPlaylist = false;
                  this.switchSong(index);
                })
              }
            }, (song: Song, index: number) => index.toString())
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
        .width('100%')
        .height('55%')
        .backgroundColor('#E5242424')
        .borderRadius({ topLeft: 16, topRight: 16 })
        .position({ bottom: 0 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
