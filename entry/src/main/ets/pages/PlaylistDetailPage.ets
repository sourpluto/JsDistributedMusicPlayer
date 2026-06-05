/*
 * 歌单详情页：展示歌单中的歌曲列表，支持增删改
 * - 蓝白主题 + 底部迷你播放器
 */

import { router } from '@kit.ArkUI';
import { UserModel } from '../model/UserModel';
import { PlaylistModel, PlaylistInfo, PlaylistSong } from '../model/PlaylistModel';
import { SongDataSource, SongInfo } from '../model/SongDataSource';
import { SongItem } from '../components/SongItem';
import { MiniPlayerView } from '../components/MiniPlayerView';
import {
  PRIMARY_BLUE, TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT,
  TEXT_ON_PRIMARY, BG_PRIMARY, BG_SECONDARY, COLOR_HEART, COLOR_DANGER
} from '../common/Theme';

interface RouterParams {
  playlistId: number;
  playlistName: string;
}

@Entry
@Component
struct PlaylistDetailPage {
  @State playlistId: number = -1;
  @State playlistInfo: PlaylistInfo | null = null;
  @State songs: PlaylistSong[] = [];
  @State heartedSet: Set<string> = new Set();
  @State showAddDialog: boolean = false;
  @State showEditDialog: boolean = false;
  @State showDeleteConfirm: boolean = false;
  @State editName: string = '';
  @State editDesc: string = '';
  @State addSearchText: string = '';
  @State allSongs: SongInfo[] = [];
  @State filteredSongs: SongInfo[] = [];
  @State message: string = '';
  @State showMessage: boolean = false;

  private userModel: UserModel = UserModel.getInstance();
  private playlistModel: PlaylistModel = PlaylistModel.getInstance();
  private songDataSource: SongDataSource = SongDataSource.getInstance();
  private showMessageTimer: number = -1;

  aboutToAppear(): void {
    let params = router.getParams() as RouterParams;
    if (params) {
      this.playlistId = params.playlistId;
    }
    this.loadData();
  }

  aboutToDisappear(): void {
    if (this.showMessageTimer >= 0) {
      clearTimeout(this.showMessageTimer);
    }
  }

  onPageShow(): void {
    this.loadData();
  }

  private async loadData(): Promise<void> {
    if (this.playlistId < 0) return;
    this.playlistInfo = await this.playlistModel.getPlaylistById(this.playlistId);
    this.songs = await this.playlistModel.getSongs(this.playlistId);
    if (this.userModel.isLoggedIn) {
      let heartIds = await this.playlistModel.getHeartSongs(this.userModel.currentUser);
      this.heartedSet = new Set(heartIds);
    }
  }

  private showToast(msg: string): void {
    this.message = msg;
    this.showMessage = true;
    if (this.showMessageTimer >= 0) clearTimeout(this.showMessageTimer);
    this.showMessageTimer = setTimeout(() => {
      this.showMessage = false;
    }, 2000);
  }

  // ==================== 播放 ====================

  private playSong(songId: string): void {
    let idx = this.songDataSource.getIndex(songId);
    router.pushUrl({
      url: 'pages/PlayerPage',
      params: { songIndex: idx }
    });
  }

  // ==================== 红心 ====================

  private async toggleHeart(songId: string, songName: string): Promise<void> {
    if (!this.userModel.isLoggedIn) {
      this.showToast('请先登录');
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    await this.playlistModel.toggleHeart(this.userModel.currentUser, songId, songName);
    if (this.heartedSet.has(songId)) {
      this.heartedSet.delete(songId);
    } else {
      this.heartedSet.add(songId);
    }
  }

  // ==================== 移除歌曲 ====================

  private async removeSong(songId: string): Promise<void> {
    await this.playlistModel.removeSong(this.playlistId, songId);
    this.songs = await this.playlistModel.getSongs(this.playlistId);
    this.playlistInfo = await this.playlistModel.getPlaylistById(this.playlistId);
    this.showToast('已从歌单中移除');
  }

  // ==================== 添加歌曲 ====================

  private openAddDialog(): void {
    this.allSongs = this.songDataSource.songs;
    this.filteredSongs = this.allSongs;
    this.addSearchText = '';
    this.showAddDialog = true;
  }

  private filterAddSongs(): void {
    if (!this.addSearchText || this.addSearchText.trim().length === 0) {
      this.filteredSongs = this.allSongs;
    } else {
      this.filteredSongs = this.songDataSource.search(this.addSearchText);
    }
  }

  private async addSong(song: SongInfo): Promise<void> {
    await this.playlistModel.addSong(this.playlistId, song.fileUri, song.name);
    this.songs = await this.playlistModel.getSongs(this.playlistId);
    this.playlistInfo = await this.playlistModel.getPlaylistById(this.playlistId);
  }

  // ==================== 编辑歌单 ====================

  private openEditDialog(): void {
    if (this.playlistInfo) {
      this.editName = this.playlistInfo.name;
      this.editDesc = this.playlistInfo.description;
      this.showEditDialog = true;
    }
  }

  private async saveEdit(): Promise<void> {
    if (this.editName.trim().length === 0) {
      this.showToast('歌单名称不能为空');
      return;
    }
    await this.playlistModel.updatePlaylist(this.playlistId, this.editName.trim(), this.editDesc.trim());
    this.playlistInfo = await this.playlistModel.getPlaylistById(this.playlistId);
    this.showEditDialog = false;
    this.showToast('修改成功');
  }

  private async deletePlaylist(): Promise<void> {
    await this.playlistModel.deletePlaylist(this.playlistId);
    this.showDeleteConfirm = false;
    router.back();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        Column() {
          // 顶部导航
          Row() {
            Text('←')
              .fontSize(24)
              .fontColor(TEXT_ON_PRIMARY)
              .width(40)
              .textAlign(TextAlign.Center)
              .onClick(() => { router.back(); })

            Text(this.playlistInfo ? this.playlistInfo.name : '歌单详情')
              .fontSize(18)
              .fontColor(TEXT_ON_PRIMARY)
              .fontWeight(FontWeight.Bold)
              .layoutWeight(1)
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })

            if (this.playlistInfo && this.playlistInfo.type === 0) {
              Text('⚙')
                .fontSize(20)
                .fontColor(TEXT_ON_PRIMARY)
                .width(40)
                .textAlign(TextAlign.Center)
                .onClick(() => { this.openEditDialog(); })
            } else {
              Row().width(40)
            }
          }
          .width('100%')
          .height(48)
          .alignItems(VerticalAlign.Center)
          .padding({ left: 8, right: 8 })

          // 描述
          if (this.playlistInfo && this.playlistInfo.description) {
            Text(this.playlistInfo.description)
              .fontSize(13)
              .fontColor('#88FFFFFF')
              .width('100%')
              .padding({ left: 16, right: 16, bottom: 10 })
          }
        }
        .width('100%')
        .backgroundColor(PRIMARY_BLUE)
        .padding({ top: 8, bottom: 4 })

        // 内容区
        Column() {
          // 歌曲计数 + 添加
          Row() {
            Text(`${this.songs.length} 首歌曲`)
              .fontSize(13)
              .fontColor(TEXT_HINT)
              .layoutWeight(1)
              .padding({ left: 16 })

            Button('+ 添加歌曲')
              .height(30)
              .fontSize(12)
              .fontColor(PRIMARY_BLUE)
              .backgroundColor('#1A007DFF')
              .borderRadius(15)
              .padding({ left: 12, right: 12 })
              .onClick(() => { this.openAddDialog(); })
              .margin({ right: 12 })
          }
          .width('100%')
          .height(36)

          // 歌曲列表
          if (this.songs.length === 0) {
            Column() {
              Text('歌单中还没有歌曲')
                .fontSize(14)
                .fontColor(TEXT_HINT)
                .margin({ top: 60 })

              Button('+ 添加歌曲')
                .height(36)
                .fontSize(14)
                .fontColor(TEXT_ON_PRIMARY)
                .backgroundColor(PRIMARY_BLUE)
                .borderRadius(18)
                .padding({ left: 24, right: 24 })
                .margin({ top: 16 })
                .onClick(() => { this.openAddDialog(); })
            }
            .width('100%')
            .layoutWeight(1)
            .alignItems(HorizontalAlign.Center)
          } else {
            List({ space: 0 }) {
              ForEach(this.songs, (item: PlaylistSong) => {
                ListItem() {
                  Row() {
                    Text(item.songName)
                      .fontSize(14)
                      .fontColor(TEXT_PRIMARY)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                      .layoutWeight(1)

                    // 红心
                    Text(this.heartedSet.has(item.songId) ? '♥' : '♡')
                      .fontSize(18)
                      .fontColor(this.heartedSet.has(item.songId) ? COLOR_HEART : TEXT_HINT)
                      .width(32)
                      .textAlign(TextAlign.Center)
                      .onClick(() => { this.toggleHeart(item.songId, item.songName); })

                    // 移除
                    if (this.playlistInfo && this.playlistInfo.type === 0) {
                      Text('✕')
                        .fontSize(14)
                        .fontColor(COLOR_DANGER)
                        .width(28)
                        .textAlign(TextAlign.Center)
                        .margin({ left: 4 })
                        .onClick(() => { this.removeSong(item.songId); })
                    }
                  }
                  .width('100%')
                  .height(48)
                  .padding({ left: 16, right: 12 })
                  .onClick(() => { this.playSong(item.songId); })
                }
              }, (item: PlaylistSong) => item.id.toString())
            }
            .width('100%')
            .layoutWeight(1)
            .divider({ strokeWidth: 0.5, color: '#EEEEEE', startMargin: 16, endMargin: 16 })
          }

          // 删除按钮（仅普通歌单）
          if (this.playlistInfo && this.playlistInfo.type === 0) {
            Button('删除歌单')
              .width('90%')
              .height(40)
              .fontSize(14)
              .fontColor(COLOR_DANGER)
              .backgroundColor('#1AFF4D4F')
              .borderRadius(20)
              .margin({ top: 8, bottom: 12 })
              .onClick(() => { this.showDeleteConfirm = true; })
          }
        }
        .width('100%')
        .layoutWeight(1)
        .backgroundColor(BG_SECONDARY)

        // 迷你播放器
        MiniPlayerView()
      }
      .width('100%')
      .height('100%')
      .backgroundColor(BG_PRIMARY)

      // Toast
      if (this.showMessage) {
        Column() {
          Text(this.message)
            .fontSize(14)
            .fontColor(TEXT_ON_PRIMARY)
            .padding({ left: 20, right: 20, top: 10, bottom: 10 })
            .backgroundColor('#CC000000')
            .borderRadius(20)
        }
        .position({ bottom: 120 })
        .width('100%')
        .alignItems(HorizontalAlign.Center)
      }

      // 弹窗
      if (this.showAddDialog) {
        this.AddSongDialog()
      }
      if (this.showEditDialog) {
        this.EditPlaylistDialog()
      }
      if (this.showDeleteConfirm) {
        this.DeleteConfirmDialog()
      }
    }
    .width('100%')
    .height('100%')
  }

  @Builder AddSongDialog() {
    Column() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .onClick(() => { this.showAddDialog = false; })

      Column() {
        Row() {
          Text('添加歌曲')
            .fontSize(17)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_PRIMARY)
            .layoutWeight(1)
          Text('✕')
            .fontSize(18)
            .fontColor(TEXT_HINT)
            .width(32)
            .textAlign(TextAlign.Center)
            .onClick(() => { this.showAddDialog = false; })
        }
        .width('100%')
        .padding({ bottom: 8 })

        TextInput({ text: this.addSearchText, placeholder: '搜索歌曲...' })
          .width('100%')
          .height(36)
          .fontSize(13)
          .borderRadius(8)
          .backgroundColor(BG_SECONDARY)
          .padding({ left: 12 })
          .onChange((v: string) => {
            this.addSearchText = v;
            this.filterAddSongs();
          })

        if (this.filteredSongs.length === 0) {
          Text('无匹配歌曲')
            .fontSize(13)
            .fontColor(TEXT_HINT)
            .width('100%')
            .textAlign(TextAlign.Center)
            .margin({ top: 20 })
        } else {
          List({ space: 0 }) {
            ForEach(this.filteredSongs, (song: SongInfo) => {
              ListItem() {
                Row() {
                  Text(song.name)
                    .fontSize(13)
                    .fontColor(TEXT_PRIMARY)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Button('添加')
                    .height(28)
                    .fontSize(12)
                    .fontColor(TEXT_ON_PRIMARY)
                    .backgroundColor(PRIMARY_BLUE)
                    .borderRadius(14)
                    .padding({ left: 12, right: 12 })
                    .onClick(() => { this.addSong(song); })
                }
                .width('100%')
                .height(44)
              }
            }, (song: SongInfo) => song.fileUri)
          }
          .width('100%')
          .constraintSize({ maxHeight: 260 })
          .scrollBar(BarState.Off)
        }
      }
      .width('90%')
      .backgroundColor(Color.White)
      .borderRadius(12)
      .padding(16)
      .constraintSize({ maxHeight: '60%' })
    }
    .width('100%')
    .height('100%')
  }

  @Builder EditPlaylistDialog() {
    Column() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .onClick(() => { this.showEditDialog = false; })

      Column({ space: 12 }) {
        Text('编辑歌单')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
          .width('100%')
          .textAlign(TextAlign.Center)

        TextInput({ text: this.editName, placeholder: '歌单名称' })
          .width('100%')
          .height(40)
          .fontSize(14)
          .borderRadius(8)
          .backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.editName = v; })

        TextInput({ text: this.editDesc, placeholder: '描述' })
          .width('100%')
          .height(40)
          .fontSize(14)
          .borderRadius(8)
          .backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.editDesc = v; })

        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor(BG_SECONDARY)
            .fontColor(TEXT_SECONDARY)
            .borderRadius(8)
            .onClick(() => { this.showEditDialog = false; })
          Button('保存')
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor(PRIMARY_BLUE)
            .fontColor(TEXT_ON_PRIMARY)
            .borderRadius(8)
            .onClick(() => { this.saveEdit(); })
        }
        .width('100%')
      }
      .width('80%')
      .backgroundColor(Color.White)
      .borderRadius(12)
      .padding(20)
      .position({ x: '10%', y: '35%' })
    }
    .width('100%')
    .height('100%')
  }

  @Builder DeleteConfirmDialog() {
    Column() {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#80000000')
        .onClick(() => { this.showDeleteConfirm = false; })

      Column({ space: 16 }) {
        Text('确认删除')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor(TEXT_PRIMARY)
          .width('100%')
          .textAlign(TextAlign.Center)

        Text('删除歌单不会删除歌曲文件，确定要继续吗？')
          .fontSize(14)
          .fontColor(TEXT_SECONDARY)
          .width('100%')
          .textAlign(TextAlign.Center)

        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor(BG_SECONDARY)
            .fontColor(TEXT_SECONDARY)
            .borderRadius(8)
            .onClick(() => { this.showDeleteConfirm = false; })
          Button('删除')
            .layoutWeight(1)
            .height(40)
            .fontSize(14)
            .backgroundColor(COLOR_DANGER)
            .fontColor(TEXT_ON_PRIMARY)
            .borderRadius(8)
            .onClick(() => { this.deletePlaylist(); })
        }
        .width('100%')
      }
      .width('80%')
      .backgroundColor(Color.White)
      .borderRadius(12)
      .padding(20)
      .position({ x: '10%', y: '38%' })
    }
    .width('100%')
    .height('100%')
  }
}
