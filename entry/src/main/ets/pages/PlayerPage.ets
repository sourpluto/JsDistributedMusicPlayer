/*
 * 播放器页面 —— 使用全局单例 PlayerModel
 * 页面退出不释放播放器，保持后台播放
 */

import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { PlayerModel, Song } from '../model/PlayerModel';
import { SongDataSource, SongInfo } from '../model/SongDataSource';
import { UserModel } from '../model/UserModel';
import { PlaylistModel } from '../model/PlaylistModel';
import {
  PRIMARY_BLUE, PRIMARY_DARK, TEXT_PRIMARY, TEXT_SECONDARY,
  TEXT_HINT, TEXT_ON_PRIMARY, COLOR_HEART, BG_CARD
} from '../common/Theme';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[PlayerPage]';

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
struct PlayerPage {
  @State title: string = '';
  @State currentTimeText: string = '00:00';
  @State totalTimeText: string = '00:00';
  @State totalMs: number = 0;
  @State currentProgress: number = 0;
  @State btnPlaySrc: Resource = $r('app.media.ic_play');
  @State albumSrc: Resource = $r('app.media.album');
  @State albumRotation: number = 0;
  @State isLiked: boolean = false;
  @State showPlaylist: boolean = false;
  @State isLoggedIn: boolean = false;

  private isSwitching: boolean = false;
  private isSeeking: boolean = false;
  private currentSongIndex: number = 0;
  private songList: SongInfo[] = [];

  private player: PlayerModel = PlayerModel.getInstance();
  private songDataSource: SongDataSource = SongDataSource.getInstance();
  private userModel: UserModel = UserModel.getInstance();
  private playlistModel: PlaylistModel = PlaylistModel.getInstance();

  aboutToAppear(): void {
    let context = getContext(this) as common.UIAbilityContext;
    this.isLoggedIn = this.userModel.isLoggedIn;
    this.songList = this.songDataSource.songs;

    // 获取路由参数
    let params = router.getParams() as Record<string, number | string>;
    if (params && params['songIndex'] !== undefined) {
      this.currentSongIndex = params['songIndex'] as number;
    } else {
      // Bug3 修复：无参数时使用全局播放器当前索引，防止重置为第一首歌
      this.currentSongIndex = this.player.index;
    }

    if (this.songList.length === 0) {
      this.title = '歌曲列表为空';
      return;
    }

    if (this.currentSongIndex < 0 || this.currentSongIndex >= this.songList.length) {
      this.currentSongIndex = 0;
    }

    // 如果播放器还没有扫描歌曲，先扫描
    if (this.player.playlist.audioFiles.length === 0) {
      this.player.setResourceManager(context.resourceManager);
      this.player.scanSongs().then(() => {
        this.bindPlayerAndPlay();
      });
    } else {
      this.bindPlayerAndPlay();
    }
  }

  aboutToDisappear(): void {
    // 只清除监听器，不释放播放器（保持后台播放）
    this.player.clearListeners();
  }

  onPageShow(): void {
    this.isLoggedIn = this.userModel.isLoggedIn;
    // 重新绑定监听器（因为 aboutToDisappear 时清除了）
    this.bindPlayerListeners();
    this.checkHeartStatus();
    // 刷新当前状态
    this.refreshSongInfo(this.player.index);
    this.btnPlaySrc = this.player.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play');
    this.currentTimeText = getShownTimer(this.player.getCurrentMs());
    this.totalMs = this.player.getDuration();
    this.totalTimeText = getShownTimer(this.totalMs);
    if (this.totalMs > 0) {
      this.currentProgress = Math.floor(this.player.getCurrentMs() / this.totalMs * 100);
    }
  }

  private bindPlayerListeners(): void {
    this.player.setOnStatusChangedListener((isPlaying: boolean) => {
      this.btnPlaySrc = isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play');
      if (isPlaying) {
        // 专辑封面旋转动画
        this.albumRotation = 45;
      }
    });

    this.player.setOnPlayingProgressListener((timeMs: number) => {
      if (!this.isSeeking) {
        this.currentTimeText = getShownTimer(timeMs);
        if (this.totalMs > 0) {
          this.currentProgress = Math.floor(timeMs / this.totalMs * 100);
        }
      }
    });

    this.player.setOnSongChangedListener((index: number) => {
      this.refreshSongInfo(index);
    });

    this.player.setOnDurationChangedListener((durMs: number) => {
      this.totalMs = durMs;
      this.totalTimeText = getShownTimer(durMs);
    });
  }

  private syncPlaylist(): void {
    if (this.player.playlist.audioFiles.length !== this.songList.length) {
      this.player.playlist.audioFiles = [];
      for (let s of this.songList) {
        this.player.playlist.audioFiles.push(new Song(s.name, s.fileUri, s.duration));
      }
    }
  }

  private bindPlayerAndPlay(): void {
    this.bindPlayerListeners();
    this.syncPlaylist();

    // Bug3 修复：播放器已有歌曲时以播放器状态为准，不主动覆盖
    if (this.player.hasSongLoaded()) {
      this.currentSongIndex = this.player.index;
      this.refreshSongInfo(this.currentSongIndex);
    } else if (this.currentSongIndex >= 0 && this.currentSongIndex < this.songList.length) {
      this.loadAndPlay(this.currentSongIndex);
      return;
    }
    this.btnPlaySrc = this.player.isPlaying ? $r('app.media.ic_pause') : $r('app.media.ic_play');
  }

  private loadAndPlay(idx: number): void {
    this.syncPlaylist();
    this.player.loadSong(idx, true).then(() => {
      this.refreshSongInfo(idx);
    });
  }

  private refreshSongInfo(idx: number): void {
    if (idx < 0 || idx >= this.songList.length) {
      return;
    }
    this.currentSongIndex = idx;
    this.title = this.songList[idx].name;
    this.albumSrc = (idx % 2 === 0) ? $r('app.media.album') : $r('app.media.album2');
    this.totalMs = this.player.getDuration();
    this.totalTimeText = getShownTimer(this.totalMs);
    this.currentTimeText = getShownTimer(this.player.getCurrentMs());
    if (this.totalMs > 0) {
      this.currentProgress = Math.floor(this.player.getCurrentMs() / this.totalMs * 100);
    } else {
      this.currentProgress = 0;
    }
    this.checkHeartStatus();
  }

  private async checkHeartStatus(): Promise<void> {
    if (!this.isLoggedIn) {
      this.isLiked = false;
      return;
    }
    let currentSong = this.songList[this.currentSongIndex];
    if (currentSong) {
      this.isLiked = await this.playlistModel.isHearted(this.userModel.currentUser, currentSong.fileUri);
    }
  }

  private switchSong(idx: number): void {
    if (this.isSwitching || idx === this.currentSongIndex ||
      idx < 0 || idx >= this.songList.length) {
      return;
    }
    this.isSwitching = true;
    this.currentProgress = 0;
    this.currentTimeText = '00:00';
    this.player.loadSong(idx, true).then(() => {
      this.refreshSongInfo(idx);
      this.isSwitching = false;
    });
  }

  private onPrev(): void {
    if (this.isSwitching) return;
    let len = this.songList.length;
    if (len === 0) return;
    let prev = this.currentSongIndex - 1;
    if (prev < 0) prev = len - 1;
    this.switchSong(prev);
  }

  private onNext(): void {
    if (this.isSwitching) return;
    let len = this.songList.length;
    if (len === 0) return;
    let next = this.currentSongIndex + 1;
    if (next >= len) next = 0;
    this.switchSong(next);
  }

  private onPlayPause(): void {
    if (this.isSwitching || this.songList.length === 0) return;
    if (this.player.isPlaying) {
      this.player.pause();
    } else {
      if (this.player.getDuration() === 0) {
        this.player.loadSong(this.player.index, true).then(() => {
          this.refreshSongInfo(this.player.index);
        });
      } else {
        this.player.play(-1, true);
      }
    }
  }

  private gotoComment(): void {
    if (!this.isLoggedIn) {
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    let song = this.songList[this.currentSongIndex];
    if (song) {
      router.pushUrl({
        url: 'pages/CommentPage',
        params: { songId: song.fileUri, songName: song.name }
      });
    }
  }

  private async toggleLike(): Promise<void> {
    if (!this.isLoggedIn) {
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    let currentSong = this.songList[this.currentSongIndex];
    if (!currentSong) return;
    let ok = await this.playlistModel.toggleHeart(
      this.userModel.currentUser, currentSong.fileUri, currentSong.name);
    if (ok) {
      this.isLiked = !this.isLiked;
    }
  }

  build() {
    Stack() {
      Column() {
        // 顶部栏：返回 + 歌名 + 红心
        Row() {
          Text('←')
            .fontSize(24)
            .fontColor(TEXT_ON_PRIMARY)
            .width(36)
            .textAlign(TextAlign.Center)
            .onClick(() => { router.back(); })

          Text(this.title)
            .fontSize(18)
            .fontColor(TEXT_ON_PRIMARY)
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)

          Text(this.isLiked ? '♥' : '♡')
            .fontSize(24)
            .fontColor(this.isLiked ? COLOR_HEART : '#88FFFFFF')
            .width(36)
            .textAlign(TextAlign.Center)
            .onClick(() => { this.toggleLike(); })

          Text('💬')
            .fontSize(20)
            .margin({ left: 6, right: 2 })
            .onClick(() => { this.gotoComment(); })
        }
        .width('100%')
        .padding({ top: 12, bottom: 8 })

        // 专辑封面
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
              iterations: -1
            })
            .onClick(() => { this.showPlaylist = true; })
        }
        .width('100%')
        .layoutWeight(1)

        // 进度条
        Column() {
          Slider({
            value: this.currentProgress,
            min: 0,
            max: 100,
            style: SliderStyle.OutSet
          })
            .width('100%')
            .blockColor(TEXT_ON_PRIMARY)
            .trackColor('#33FFFFFF')
            .selectedColor('#88FFFFFF')
            .onChange((value: number, mode: SliderChangeMode) => {
              this.currentProgress = value;
              if (this.totalMs <= 0 || isNaN(this.totalMs)) return;
              let ms = value / 100 * this.totalMs;
              this.currentTimeText = getShownTimer(ms);
              if (mode === SliderChangeMode.Begin || mode === SliderChangeMode.Moving) {
                this.isSeeking = true;
              } else if (mode === SliderChangeMode.End || mode === SliderChangeMode.Click) {
                this.isSeeking = false;
                this.player.seek(ms);
              }
            })

          Row() {
            Text(this.currentTimeText)
              .fontColor(TEXT_SECONDARY)
              .fontSize(12)
              .fontFamily('monospace')
            Blank()
            Text(this.totalTimeText)
              .fontColor(TEXT_SECONDARY)
              .fontSize(12)
              .fontFamily('monospace')
          }
          .width('100%')
          .margin({ top: 2 })
        }
        .width('100%')
        .margin({ bottom: '6%' })

        // 控制栏
        Row() {
          Text('📋')
            .fontSize(22)
            .width('12%')
            .textAlign(TextAlign.Center)
            .onClick(() => { this.showPlaylist = true; })

          Image($r('app.media.ic_play_previous'))
            .width('16%')
            .aspectRatio(1)
            .fillColor(TEXT_ON_PRIMARY)
            .onClick(() => { this.onPrev(); })

          Image(this.btnPlaySrc)
            .width('20%')
            .aspectRatio(1)
            .fillColor(TEXT_ON_PRIMARY)
            .onClick(() => { this.onPlayPause(); })

          Image($r('app.media.ic_play_next'))
            .width('16%')
            .aspectRatio(1)
            .fillColor(TEXT_ON_PRIMARY)
            .onClick(() => { this.onNext(); })

          Row().width('12%')
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceEvenly)
        .alignItems(VerticalAlign.Center)
        .margin({ bottom: '5%' })
      }
      .width('100%')
      .height('100%')
      .backgroundImage($r('app.media.bg_blurry'))
      .backgroundImageSize(ImageSize.Cover)
      .padding({ left: '5%', right: '5%' })

      // 播放列表面板
      if (this.showPlaylist) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#80000000')
          .onClick(() => { this.showPlaylist = false; })

        Column() {
          Row() {
            Text('播放列表')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor(TEXT_ON_PRIMARY)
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

          if (this.songList.length === 0) {
            Text('暂无歌曲')
              .fontSize(14)
              .fontColor(TEXT_HINT)
              .width('100%')
              .textAlign(TextAlign.Center)
              .margin({ top: 40 })
          }

          List({ space: 0 }) {
            ForEach(this.songList, (song: SongInfo, index: number) => {
              ListItem() {
                Row() {
                  Text(song.name)
                    .fontSize(14)
                    .fontColor(index === this.currentSongIndex ? PRIMARY_BLUE : TEXT_SECONDARY)
                    .fontWeight(index === this.currentSongIndex ? FontWeight.Bold : FontWeight.Normal)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                    .margin({ left: 16 })
                }
                .width('100%')
                .height(46)
                .onClick(() => {
                  this.showPlaylist = false;
                  this.switchSong(index);
                })
              }
            }, (song: SongInfo, index: number) => index.toString())
          }
          .width('100%')
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }
        .width('100%')
        .height('55%')
        .backgroundColor('#E51A2E3E')
        .borderRadius({ topLeft: 16, topRight: 16 })
        .position({ bottom: 0 })
      }
    }
    .width('100%')
    .height('100%')
  }
}
