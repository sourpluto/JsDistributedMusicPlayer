/*
 * 迷你播放器组件 - 显示在主页底部
 * - 监听 PlayerModel 单例状态
 * - 通过 AppStorage 信号解决页面切换后监听器被覆盖的问题
 * - 点击跳转完整 PlayerPage
 */

import { PlayerModel, Song } from '../model/PlayerModel';
import { router } from '@kit.ArkUI';
import {
  PRIMARY_BLUE, TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT,
  MINI_PLAYER_BG, MINI_PLAYER_BORDER
} from '../common/Theme';

@Component
export struct MiniPlayerView {
  private player: PlayerModel = PlayerModel.getInstance();

  // 通过 AppStorage 接收刷新信号，解决页面切换后监听器被清除的问题
  @StorageLink('miniPlayerRefresh') @Watch('onForceRefresh') miniRefreshTrigger: number = 0;

  @State currentSongName: string = '';
  @State isPlaying: boolean = false;
  @State currentTimeMs: number = 0;
  @State durationMs: number = 0;
  @State hasSong: boolean = false;

  aboutToAppear(): void {
    this.registerListenersAndRefresh();
  }

  /** 强制刷新：页面 onPageShow 时通过 AppStorage 信号触发 */
  onForceRefresh(): void {
    this.registerListenersAndRefresh();
  }

  /** 注册监听器并立即刷新当前状态 */
  private registerListenersAndRefresh(): void {
    // 先获取当前状态
    this.hasSong = this.player.hasSongLoaded();
    this.currentSongName = this.player.getCurrentSongName();
    this.isPlaying = this.player.isPlaying;
    this.currentTimeMs = this.player.getCurrentMs();
    this.durationMs = this.player.getDuration();

    // 重新注册监听器（覆盖之前可能被清除的）
    this.player.setOnStatusChangedListener((playing: boolean) => {
      this.isPlaying = playing;
    });
    this.player.setOnPlayingProgressListener((timeMs: number) => {
      this.currentTimeMs = timeMs;
    });
    this.player.setOnDurationChangedListener((durMs: number) => {
      this.durationMs = durMs;
    });
    this.player.setOnSongChangedListener((index: number) => {
      this.hasSong = this.player.hasSongLoaded();
      this.currentSongName = this.player.getCurrentSongName();
      this.isPlaying = this.player.isPlaying;
    });
  }

  private formatTime(ms: number): string {
    if (ms <= 0) return '00:00';
    let totalSec = Math.floor(ms / 1000);
    let min = Math.floor(totalSec / 60);
    let sec = totalSec % 60;
    return `${min.toString().padStart(2, '0')}:${sec.toString().padStart(2, '0')}`;
  }

  private handlePrev(): void {
    if (this.player.index > 0) {
      this.player.loadSong(this.player.index - 1, true);
    }
  }

  private handleNext(): void {
    if (this.player.index < this.player.playlist.audioFiles.length - 1) {
      this.player.loadSong(this.player.index + 1, true);
    }
  }

  private handlePlayPause(): void {
    if (this.isPlaying) {
      this.player.pause();
    } else {
      this.player.play(0, true);
    }
  }

  private openPlayerPage(): void {
    // Bug3 修复：传递当前播放索引，避免 PlayerPage 重置为第一首歌
    router.pushUrl({
      url: 'pages/PlayerPage',
      params: { songIndex: this.player.index }
    });
  }

  build() {
    Column() {
      if (this.hasSong) {
        // 进度条
        Slider({
          value: this.currentTimeMs,
          min: 0,
          max: this.durationMs > 0 ? this.durationMs : 100,
          style: SliderStyle.InSet
        })
          .width('100%')
          .height(4)
          .blockColor(PRIMARY_BLUE)
          .trackColor('#D9E5F2')
          .selectedColor(PRIMARY_BLUE)
          .blockSize({ width: 10, height: 10 })
          .onChange((value: number) => {
            this.player.seek(value);
          })

        Row() {
          // 歌曲信息（点击跳转播放页）
          Column() {
            Text(this.currentSongName)
              .fontSize(13)
              .fontColor(TEXT_PRIMARY)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .fontWeight(FontWeight.Medium)

            Row() {
              Text(this.formatTime(this.currentTimeMs))
                .fontSize(10).fontColor(TEXT_HINT)
              Text(' / ')
                .fontSize(10).fontColor(TEXT_HINT)
              Text(this.formatTime(this.durationMs))
                .fontSize(10).fontColor(TEXT_HINT)
            }
            .margin({ top: 1 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)
          .padding({ left: 4 })
          .onClick(() => { this.openPlayerPage(); })

          // 控制按钮
          Row({ space: 6 }) {
            Image($r('app.media.ic_play_previous'))
              .width(24).height(24)
              .fillColor(this.player.index > 0 ? TEXT_PRIMARY : TEXT_HINT)
              .onClick(() => { this.handlePrev(); })

            Image(this.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play'))
              .width(32).height(32)
              .fillColor(PRIMARY_BLUE)
              .onClick(() => { this.handlePlayPause(); })

            Image($r('app.media.ic_play_next'))
              .width(24).height(24)
              .fillColor(this.player.index < this.player.playlist.audioFiles.length - 1 ? TEXT_PRIMARY : TEXT_HINT)
              .onClick(() => { this.handleNext(); })
          }
          .alignItems(VerticalAlign.Center)
          .padding({ right: 8 })
        }
        .width('100%')
        .height(36)
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)
      } else {
        // 无歌曲时显示灰色占位
        Row() {
          Text('暂无播放')
            .fontSize(12).fontColor(TEXT_HINT).layoutWeight(1)
          Image($r('app.media.ic_play'))
            .width(20).height(20).fillColor(TEXT_HINT)
        }
        .width('100%').height(28)
        .padding({ left: 12, right: 12 })
        .justifyContent(FlexAlign.SpaceBetween)
        .alignItems(VerticalAlign.Center)
      }
    }
    .width('100%')
    .padding({ top: 6, bottom: 6, left: 10, right: 10 })
    .backgroundColor(MINI_PLAYER_BG)
    .border({ width: { top: 1 }, color: MINI_PLAYER_BORDER })
  }
}
