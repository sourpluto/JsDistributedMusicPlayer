/*
 * 歌单列表页（应用主入口）
 * - 顶部搜索栏 + 全部歌曲列表 + 歌单列表
 * - 底部迷你播放器（MiniPlayerView）
 *
 * Bug1 修复：onPageShow 发送 AppStorage 信号，MiniPlayerView 重新注册监听器
 * Bug2 修复：用 @State allSongs 驱动 ForEach，确保 scanSongs 完成后立即渲染
 */

import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { UserModel } from '../model/UserModel';
import { PlaylistModel, PlaylistInfo } from '../model/PlaylistModel';
import { CommentModel } from '../model/CommentModel';
import { SongDataSource, SongInfo } from '../model/SongDataSource';
import { PlayerModel } from '../model/PlayerModel';
import { SearchBar } from '../components/SearchBar';
import { MiniPlayerView } from '../components/MiniPlayerView';
import {
  PRIMARY_BLUE, TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT,
  TEXT_ON_PRIMARY, BG_PRIMARY, BG_SECONDARY, BG_CARD, COLOR_HEART
} from '../common/Theme';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[PlaylistListPage]';

@Entry
@Component
struct PlaylistListPage {
  @State isLoggedIn: boolean = false;
  @State username: string = '';
  @State playlists: PlaylistInfo[] = [];
  @State searchText: string = '';
  @State searchResults: SongInfo[] = [];
  @State heartedSet: Set<string> = new Set();
  @State showCreateDialog: boolean = false;
  @State newPlaylistName: string = '';
  @State newPlaylistDesc: string = '';
  @State message: string = '';
  @State showMessage: boolean = false;

  /** Bug2 修复：用 @State 持有歌曲列表，确保异步加载后触发重渲染 */
  @State allSongs: SongInfo[] = [];
  /** 标记扫描是否完成 */
  @State songsLoaded: boolean = false;

  /** 监听歌单刷新信号，当其他页面修改歌单数据时自动刷新 */
  @StorageProp('refreshPlaylistSignal') @Watch('onPlaylistRefresh') refreshSignal: number = 0;

  private userModel: UserModel = UserModel.getInstance();
  private playlistModel: PlaylistModel = PlaylistModel.getInstance();
  private songDataSource: SongDataSource = SongDataSource.getInstance();
  private playerModel: PlayerModel = PlayerModel.getInstance();
  private commentModel: CommentModel = CommentModel.getInstance();
  private showMessageTimer: number = -1;

  aboutToAppear(): void {
    let context = getContext(this) as common.UIAbilityContext;
    this.playerModel.setResourceManager(context.resourceManager);
    // 初始化 AppStorage 信号
    AppStorage.setOrCreate<number>('miniPlayerRefresh', 0);
    AppStorage.setOrCreate<number>('refreshPlaylistSignal', 0);
    this.initialize();
  }

  aboutToDisappear(): void {
    if (this.showMessageTimer >= 0) {
      clearTimeout(this.showMessageTimer);
    }
  }

  onPageShow(): void {
    // Bug1 修复：发送信号让 MiniPlayerView 重新注册监听器
    AppStorage.set<number>('miniPlayerRefresh', Date.now());
    // 刷新歌单数据（包括红心后数量变化）
    this.refreshState();
  }

  private async initialize(): Promise<void> {
    let context = getContext(this) as common.UIAbilityContext;
    await this.userModel.init(context);
    await this.playlistModel.init(context);
    // 初始化评论/通知数据库
    await this.commentModel.init(context);
    await this.songDataSource.setResourceManager(context.resourceManager);
    // 等待扫描完成
    await this.songDataSource.scanSongs();
    // Bug2 修复：拷贝到 @State 触发渲染
    this.allSongs = [...this.songDataSource.songs];
    this.songsLoaded = true;

    if (this.playerModel.playlist.audioFiles.length === 0) {
      this.playerModel.setResourceManager(context.resourceManager);
      await this.playerModel.scanSongs();
    }
    await this.refreshState();
  }

  private async refreshState(): Promise<void> {
    // 步骤5：确保 userId 始终是最新的
    const currentUser = this.userModel.currentUser;
    if (currentUser && currentUser !== this.username) {
      this.username = currentUser;
      hilog.info(DOMAIN, TAG, 'userId updated: %{public}s', this.username);
    }
    
    this.isLoggedIn = this.userModel.isLoggedIn;
    this.username = this.userModel.currentUser;
    // 刷新歌曲列表（rawfile 可能在运行时新增文件）
    this.allSongs = [...this.songDataSource.songs];
    if (this.isLoggedIn) {
      let playlists = await this.playlistModel.getPlaylists(this.username);
      // 步骤1：创建新数组和新对象，强制触发 ForEach 重新渲染
      this.playlists = playlists.map(p => ({
        id: p.id,
        userId: p.userId,
        name: p.name,
        description: p.description,
        type: p.type,
        createdAt: p.createdAt,
        songCount: p.songCount
      } as PlaylistInfo));
      
      // 添加日志输出 songCount 值以便调试
      hilog.info(DOMAIN, TAG, 'refreshState: loaded %{public}d playlists', this.playlists.length);
      for (let p of this.playlists) {
        hilog.info(DOMAIN, TAG, '  playlist[%{public}d] %{public}s: %{public}d songs', 
          p.id, p.name, p.songCount);
      }
      
      await this.loadHeartStates();
    }
  }

  /**
   * 监听歌单刷新信号变化
   * 当其他页面（PlayerPage、PlaylistDetailPage）修改歌单数据时触发
   */
  private onPlaylistRefresh(): void {
    if (this.refreshSignal > 0 && this.isLoggedIn) {
      // 异步刷新歌单列表和红心状态
      this.refreshState();
    }
  }

  private async loadHeartStates(): Promise<void> {
    if (!this.isLoggedIn) return;
    let heartIds = await this.playlistModel.getHeartSongs(this.username);
    this.heartedSet = new Set(heartIds);
  }

  private showToast(msg: string): void {
    this.message = msg;
    this.showMessage = true;
    if (this.showMessageTimer >= 0) clearTimeout(this.showMessageTimer);
    this.showMessageTimer = setTimeout(() => {
      this.showMessage = false;
    }, 2000);
  }

  // ==================== 搜索 ====================

  private onSearch(keyword: string): void {
    this.searchText = keyword;
    if (!keyword || keyword.trim().length === 0) {
      this.searchResults = [];
      return;
    }
    this.searchResults = this.songDataSource.search(keyword);
  }

  private onClearSearch(): void {
    this.searchText = '';
    this.searchResults = [];
  }

  // ==================== 播放 ====================

  private playSong(song: SongInfo): void {
    let idx = this.songDataSource.getIndex(song.fileUri);
    this.playerModel.loadSong(idx, true);
    router.pushUrl({
      url: 'pages/PlayerPage',
      params: { songIndex: idx }
    });
  }

  // ==================== 红心 ====================

  private async toggleHeart(song: SongInfo): Promise<void> {
    if (!this.isLoggedIn) {
      this.showToast('请先登录');
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    let ok = await this.playlistModel.toggleHeart(this.username, song.fileUri, song.name);
    if (ok) {
      if (this.heartedSet.has(song.fileUri)) {
        this.heartedSet.delete(song.fileUri);
      } else {
        this.heartedSet.add(song.fileUri);
      }
      // 创建新数组和新对象，强制触发 ForEach 重新渲染
      let playlists = await this.playlistModel.getPlaylists(this.username);
      this.playlists = playlists.map(p => ({
        id: p.id,
        userId: p.userId,
        name: p.name,
        description: p.description,
        type: p.type,
        createdAt: p.createdAt,
        songCount: p.songCount
      } as PlaylistInfo));
    }
  }

  // ==================== 歌单操作 ====================

  private gotoPlaylist(playlist: PlaylistInfo): void {
    router.pushUrl({
      url: 'pages/PlaylistDetailPage',
      params: { playlistId: playlist.id, playlistName: playlist.name }
    });
  }

  private async createPlaylist(): Promise<void> {
    if (this.newPlaylistName.trim().length === 0) {
      this.showToast('请输入歌单名称');
      return;
    }
    let id = await this.playlistModel.createPlaylist(
      this.username, this.newPlaylistName.trim(), this.newPlaylistDesc.trim(), 0);
    if (id >= 0) {
      this.showCreateDialog = false;
      this.newPlaylistName = '';
      this.newPlaylistDesc = '';
      // 创建新数组和新对象，强制触发 ForEach 重新渲染
      let playlists = await this.playlistModel.getPlaylists(this.username);
      this.playlists = playlists.map(p => ({
        id: p.id,
        userId: p.userId,
        name: p.name,
        description: p.description,
        type: p.type,
        createdAt: p.createdAt,
        songCount: p.songCount
      } as PlaylistInfo));
      this.showToast('歌单创建成功');
    } else {
      this.showToast('创建失败');
    }
  }

  private gotoLogin(): void {
    router.pushUrl({ url: 'pages/LoginPage' });
  }

  private gotoProfile(): void {
    router.pushUrl({ url: 'pages/ProfilePage' });
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        // ===== 头部（固定） =====
        Column() {
          Row() {
            Text('我的音乐')
              .fontSize(22)
              .fontColor(TEXT_ON_PRIMARY)
              .fontWeight(FontWeight.Bold)
              .layoutWeight(1)

            if (this.isLoggedIn) {
              Text('👤')
                .fontSize(22).width(40).textAlign(TextAlign.Center)
                .onClick(() => { this.gotoProfile(); })
            } else {
              Button('登录')
                .height(30).fontSize(13)
                .fontColor(TEXT_ON_PRIMARY).backgroundColor(PRIMARY_BLUE).borderRadius(15)
                .padding({ left: 14, right: 14 })
                .onClick(() => { this.gotoLogin(); })
            }
          }
          .width('100%').height(48).alignItems(VerticalAlign.Center)
          .padding({ left: 16, right: 16 })

          SearchBar({
            searchText: $searchText,
            placeholder: '搜索歌曲...',
            onSearch: (kw: string) => { this.onSearch(kw); },
            onClear: () => { this.onClearSearch(); }
          })
        }
        .width('100%')
        .backgroundColor(PRIMARY_BLUE)
        .padding({ top: 8, bottom: 12 })

        // ===== 内容区（可滚动） =====
        Scroll() {
          Column() {
            if (this.searchText.trim().length > 0) {
              this.SearchResultView()
            } else {
              this.AllSongsView()
              if (this.isLoggedIn) {
                this.PlaylistView()
              } else {
                this.LoginGuideView()
              }
            }
            Blank().height(16)
          }
          .width('100%')
        }
        .scrollBar(BarState.Off)
        .edgeEffect(EdgeEffect.Spring)
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(BG_SECONDARY)

        // ===== 底部迷你播放器（始终可见） =====
        MiniPlayerView()
      }
      .width('100%').height('100%')
      .backgroundColor(BG_PRIMARY)

      // Toast
      if (this.showMessage) {
        Column() {
          Text(this.message)
            .fontSize(14).fontColor(TEXT_ON_PRIMARY)
            .padding({ left: 20, right: 20, top: 10, bottom: 10 })
            .backgroundColor('#CC000000').borderRadius(20)
        }
        .position({ bottom: 130 }).width('100%')
        .alignItems(HorizontalAlign.Center)
      }

      if (this.showCreateDialog) {
        this.CreatePlaylistDialog()
      }
    }
    .width('100%').height('100%')
  }

  // ==================== 全部歌曲 ====================

  @Builder AllSongsView() {
    Column() {
      Row() {
        Text('全部歌曲')
          .fontSize(16).fontColor(TEXT_PRIMARY).fontWeight(FontWeight.Bold).layoutWeight(1)
        Text(`${this.allSongs.length}首`)
          .fontSize(12).fontColor(TEXT_HINT)
      }
      .width('100%').padding({ left: 16, right: 16, top: 14, bottom: 8 })

      if (!this.songsLoaded || this.allSongs.length === 0) {
        Text(this.songsLoaded ? '没有找到歌曲文件' : '加载中...')
          .fontSize(13).fontColor(TEXT_HINT)
          .width('100%').textAlign(TextAlign.Center)
          .margin({ top: 30, bottom: 30 })
      }

      ForEach(this.allSongs, (song: SongInfo, index: number) => {
        Column() {
          Row() {
            Text(song.name)
              .fontSize(14).fontColor(TEXT_PRIMARY)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1).padding({ left: 16 })

            if (this.isLoggedIn) {
              Text(this.heartedSet.has(song.fileUri) ? '♥' : '♡')
                .fontSize(18)
                .fontColor(this.heartedSet.has(song.fileUri) ? COLOR_HEART : TEXT_HINT)
                .width(36).textAlign(TextAlign.Center)
                .onClick(() => { this.toggleHeart(song); })
            } else {
              Text('♡')
                .fontSize(18).fontColor(TEXT_HINT)
                .width(36).textAlign(TextAlign.Center)
                .onClick(() => {
                  this.showToast('请先登录');
                  router.pushUrl({ url: 'pages/LoginPage' });
                })
            }

            Text('▶')
              .fontSize(14).fontColor(PRIMARY_BLUE)
              .width(36).textAlign(TextAlign.Center).margin({ right: 8 })
          }
          .width('100%').height(50)
          .onClick(() => { this.playSong(song); })

          if (index < this.allSongs.length - 1) {
            Divider().color('#EEEEEE').width('100%').margin({ left: 16, right: 16 })
          }
        }
        .width('100%')
      }, (song: SongInfo) => song.fileUri)
    }
    .width('100%')
    .backgroundColor(BG_CARD).borderRadius(12)
    .margin({ left: 12, right: 12, top: 10 })
  }

  // ==================== 搜索结果 ====================

  @Builder SearchResultView() {
    Column() {
      if (this.searchResults.length === 0) {
        Text('无匹配歌曲')
          .fontSize(14).fontColor(TEXT_HINT)
          .width('100%').textAlign(TextAlign.Center)
          .margin({ top: 60, bottom: 60 })
      }
      ForEach(this.searchResults, (song: SongInfo, index: number) => {
        Column() {
          Row() {
            Text(song.name)
              .fontSize(14).fontColor(TEXT_PRIMARY)
              .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1).padding({ left: 16 })

            if (this.isLoggedIn) {
              Text(this.heartedSet.has(song.fileUri) ? '♥' : '♡')
                .fontSize(18)
                .fontColor(this.heartedSet.has(song.fileUri) ? COLOR_HEART : TEXT_HINT)
                .width(36).textAlign(TextAlign.Center)
                .onClick(() => { this.toggleHeart(song); })
            }

            Text('▶')
              .fontSize(14).fontColor(PRIMARY_BLUE)
              .width(36).textAlign(TextAlign.Center).margin({ right: 8 })
          }
          .width('100%').height(50)
          .onClick(() => { this.playSong(song); })

          if (index < this.searchResults.length - 1) {
            Divider().color('#EEEEEE').width('100%').margin({ left: 16, right: 16 })
          }
        }
        .width('100%')
      }, (song: SongInfo) => song.fileUri)
    }
    .width('100%')
    .backgroundColor(BG_CARD).borderRadius(12)
    .margin({ left: 12, right: 12, top: 10, bottom: 12 })
  }

  // ==================== 未登录引导 ====================

  @Builder LoginGuideView() {
    Column() {
      Text('🎵').fontSize(48).margin({ top: 20 })
      Text('登录后解锁完整功能').fontSize(15).fontColor(TEXT_SECONDARY).margin({ top: 12 })
      Text('创建歌单、收藏歌曲、查看个人主页').fontSize(12).fontColor(TEXT_HINT).margin({ top: 6 })
      Button('登录 / 注册')
        .width('60%').height(40).fontSize(15).fontWeight(FontWeight.Bold)
        .fontColor(TEXT_ON_PRIMARY).backgroundColor(PRIMARY_BLUE).borderRadius(20)
        .margin({ top: 20, bottom: 24 })
        .onClick(() => { this.gotoLogin(); })
    }
    .width('100%').backgroundColor(BG_CARD).borderRadius(12)
    .margin({ left: 12, right: 12, top: 4 })
    .alignItems(HorizontalAlign.Center)
  }

  // ==================== 歌单列表 ====================

  @Builder PlaylistView() {
    Column() {
      Row() {
        Text('我的歌单')
          .fontSize(16).fontColor(TEXT_PRIMARY).fontWeight(FontWeight.Bold)
          .layoutWeight(1).padding({ left: 16 })
        Button('+ 新建')
          .height(30).fontSize(12)
          .fontColor(PRIMARY_BLUE).backgroundColor('#1A007DFF').borderRadius(15)
          .padding({ left: 12, right: 12 })
          .onClick(() => { this.showCreateDialog = true; })
          .margin({ right: 12 })
      }
      .width('100%').height(44)

      if (this.playlists.length === 0) {
        Text('还没有歌单，点击上方按钮创建')
          .fontSize(13).fontColor(TEXT_HINT)
          .width('100%').textAlign(TextAlign.Center)
          .margin({ top: 30, bottom: 30 })
      }

      ForEach(this.playlists, (playlist: PlaylistInfo, index: number) => {
        Column() {
          Row() {
            Text(playlist.type === 1 ? '❤️' : '📁')
              .fontSize(22).width(44).textAlign(TextAlign.Center)

            Column() {
              Text(playlist.name)
                .fontSize(15).fontColor(TEXT_PRIMARY).fontWeight(FontWeight.Medium)
                .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis }).width('100%')
              Row() {
                Text(`${playlist.songCount}首`).fontSize(12).fontColor(TEXT_HINT)
                if (playlist.description) {
                  Text(` · ${playlist.description}`)
                    .fontSize(12).fontColor(TEXT_SECONDARY).maxLines(1)
                }
              }
              .width('100%').margin({ top: 2 })
            }
            .layoutWeight(1).margin({ left: 8 })

            Text('›').fontSize(20).fontColor(TEXT_HINT)
              .width(32).textAlign(TextAlign.Center).margin({ right: 8 })
          }
          .width('100%').height(64).padding({ left: 8, right: 8 })
          .onClick(() => { this.gotoPlaylist(playlist); })

          if (index < this.playlists.length - 1) {
            Divider().color('#EEEEEE').width('100%').margin({ left: 60, right: 16 })
          }
        }
        .width('100%')
      }, (playlist: PlaylistInfo) => `${playlist.id}_${playlist.songCount}`)
    }
    .width('100%')
    .backgroundColor(BG_CARD).borderRadius(12)
    .margin({ left: 12, right: 12, top: 10, bottom: 12 })
  }

  // ==================== 弹窗 ====================

  @Builder CreatePlaylistDialog() {
    Column() {
      Column()
        .width('100%').height('100%')
        .backgroundColor('#80000000')
        .onClick(() => { this.showCreateDialog = false; })

      Column({ space: 12 }) {
        Text('新建歌单')
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT_PRIMARY)
          .width('100%').textAlign(TextAlign.Center)

        TextInput({ text: this.newPlaylistName, placeholder: '歌单名称（必填）' })
          .width('100%').height(40).fontSize(14).borderRadius(8)
          .backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.newPlaylistName = v; })

        TextInput({ text: this.newPlaylistDesc, placeholder: '描述（可选）' })
          .width('100%').height(40).fontSize(14).borderRadius(8)
          .backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.newPlaylistDesc = v; })

        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1).height(40).fontSize(14)
            .backgroundColor(BG_SECONDARY).fontColor(TEXT_SECONDARY).borderRadius(8)
            .onClick(() => { this.showCreateDialog = false; })
          Button('创建')
            .layoutWeight(1).height(40).fontSize(14)
            .backgroundColor(PRIMARY_BLUE).fontColor(TEXT_ON_PRIMARY).borderRadius(8)
            .onClick(() => { this.createPlaylist(); })
        }
        .width('100%')
      }
      .width('80%').backgroundColor(Color.White).borderRadius(12).padding(20)
      .position({ x: '10%', y: '35%' })
    }
    .width('100%').height('100%')
  }
}
