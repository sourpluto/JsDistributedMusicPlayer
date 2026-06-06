/*
 * 其他用户主页 —— 实时从 USER 表查询该用户头像/简介
 * 展示该用户的公开信息 + 创建的歌单列表
 */

import { router } from '@kit.ArkUI';
import { fileIo } from '@kit.CoreFileKit';
import { UserModel, UserInfo } from '../model/UserModel';
import { PlaylistModel, PlaylistInfo } from '../model/PlaylistModel';
import {
  PRIMARY_BLUE, TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT,
  TEXT_ON_PRIMARY, BG_PRIMARY, BG_SECONDARY, BG_CARD
} from '../common/Theme';

@Entry
@Component
struct OtherProfilePage {
  @State userId: string = '';
  @State avatarPath: string = '';
  @State bio: string = '';
  @State playlists: PlaylistInfo[] = [];

  private userModel: UserModel = UserModel.getInstance();
  private playlistModel: PlaylistModel = PlaylistModel.getInstance();

  aboutToAppear(): void {
    let params = router.getParams() as Record<string, Object>;
    if (params) {
      this.userId = (params['userId'] as string) || '';
    }
    this.loadUserProfile();
  }

  onPageShow(): void {
    this.loadUserProfile();
  }

  /** 每次进入都从 DB 实时查询，确保头像/简介是最新数据 */
  async loadUserProfile(): Promise<void> {
    if (!this.userId) return;
    let info = await this.userModel.getUserInfoById(this.userId);
    this.bio = info.bio;
    if (info.avatarPath && this.fileExists(info.avatarPath)) {
      this.avatarPath = this.toFileUri(info.avatarPath);
    } else {
      this.avatarPath = '';
    }
    // 加载歌单
    this.playlists = await this.playlistModel.getPlaylistsByUserId(this.userId);
  }

  private toFileUri(path: string): string {
    if (path.startsWith('file://')) return path;
    return 'file://' + path;
  }

  private fileExists(path: string): boolean {
    try {
      let f = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY);
      fileIo.closeSync(f);
      return true;
    } catch (e) {
      return false;
    }
  }

  build() {
    Column() {
      // 顶部栏
      Row() {
        Text('←')
          .fontSize(24).fontColor(TEXT_ON_PRIMARY).width(40).textAlign(TextAlign.Center)
          .onClick(() => { router.back(); })
        Text(`${this.userId} 的主页`)
          .fontSize(18).fontColor(TEXT_ON_PRIMARY).fontWeight(FontWeight.Bold)
          .layoutWeight(1).textAlign(TextAlign.Center).maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Row().width(40)
      }
      .width('100%').height(48).alignItems(VerticalAlign.Center)
      .backgroundColor(PRIMARY_BLUE).padding({ left: 8, right: 8, top: 8 })

      Scroll() {
        Column() {
          // 头像 + 用户名 + 简介（蓝色背景与顶部统一）
          Column() {
            if (this.avatarPath) {
              Image(this.avatarPath)
                .width(76).height(76).borderRadius(38)
                .objectFit(ImageFit.Cover).border({ width: 3, color: '#FFFFFF' })
            } else {
              Text('👤')
                .fontSize(44).width(76).height(76).textAlign(TextAlign.Center)
                .backgroundColor('#33FFFFFF').borderRadius(38)
                .border({ width: 3, color: '#FFFFFF' })
            }
            Text(this.userId)
              .fontSize(18).fontColor(TEXT_ON_PRIMARY).fontWeight(FontWeight.Bold)
              .margin({ top: 10 })
            Text(this.bio || '这个人很懒，还没写简介')
              .fontSize(13).fontColor('#CCE0F0FF')
              .maxLines(3).textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 6 })
              .padding({ left: 16, right: 16 })
          }
          .width('100%').alignItems(HorizontalAlign.Center)
          .padding({ top: 8, bottom: 24 })
          .backgroundColor(PRIMARY_BLUE)

          // 占位功能
          Column({ space: 0 }) {
            Row() {
              Text('🎧').fontSize(18).width(36)
              Text('我的听歌').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
              Text('0 小时').fontSize(13).fontColor(TEXT_HINT)
            }
            .width('100%').height(48)
            Divider().color('#F0F0F0').width('100%')
            Row() {
              Text('🕐').fontSize(18).width(36)
              Text('最近播放').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
              Text('暂无').fontSize(13).fontColor(TEXT_HINT)
            }
            .width('100%').height(48)
          }
          .width('100%').backgroundColor(BG_CARD).borderRadius(12)
          .padding({ left: 16, right: 12 })
          .margin({ left: 12, right: 12, top: 0 })

          // 该用户的歌单
          if (this.playlists.length > 0) {
            Column() {
              Row() {
                Text('📋').fontSize(16).width(32)
                Text('Ta 的歌单').fontSize(15).fontColor(TEXT_PRIMARY)
                  .fontWeight(FontWeight.Bold).layoutWeight(1)
              }
              .width('100%').height(40).alignItems(VerticalAlign.Center)

              ForEach(this.playlists, (pl: PlaylistInfo) => {
                Row() {
                  Text(pl.type === 1 ? '❤️ ' : '🎵 ')
                    .fontSize(16).width(36)
                  Column() {
                    Text(pl.name)
                      .fontSize(14).fontColor(TEXT_PRIMARY).fontWeight(FontWeight.Medium)
                      .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`${pl.songCount} 首歌曲`)
                      .fontSize(11).fontColor(TEXT_HINT).margin({ top: 2 })
                  }
                  .layoutWeight(1).alignItems(HorizontalAlign.Start)
                  Text('›').fontSize(18).fontColor(TEXT_HINT)
                }
                .width('100%').height(56)
                .onClick(() => {
                  router.pushUrl({
                    url: 'pages/PlaylistDetailPage',
                    params: { playlistId: pl.id, editable: false }
                  });
                })
                Divider().color('#F0F0F0').width('100%')
              }, (pl: PlaylistInfo) => pl.id.toString())
            }
            .width('100%').backgroundColor(BG_CARD).borderRadius(12)
            .padding({ left: 16, right: 12 })
            .margin({ left: 12, right: 12, top: 12, bottom: 16 })
          }
        }
        .width('100%')
      }
      .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
      .width('100%').layoutWeight(1).backgroundColor(BG_SECONDARY)
    }
    .width('100%').height('100%').backgroundColor(BG_PRIMARY)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }
}
