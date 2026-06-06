/*
 * 消息通知页面
 * 通过 expandSafeArea 实现顶部沉浸式，消除状态栏下方空白
 */

import { router } from '@kit.ArkUI';
import { CommentModel, NotificationInfo } from '../model/CommentModel';
import { UserModel } from '../model/UserModel';
import { NotificationItem } from '../components/NotificationItem';
import { PRIMARY_BLUE, TEXT_PRIMARY, TEXT_HINT, TEXT_ON_PRIMARY,
  BG_PRIMARY, BG_SECONDARY } from '../common/Theme';

@Entry
@Component
struct NotificationPage {
  @State notifications: NotificationInfo[] = [];

  private commentModel: CommentModel = CommentModel.getInstance();
  private userModel: UserModel = UserModel.getInstance();

  aboutToAppear(): void {
    this.loadNotifications();
  }

  onPageShow(): void {
    this.loadNotifications();
  }

  async loadNotifications(): Promise<void> {
    this.notifications = await this.commentModel.getNotifications(
      this.userModel.currentUser);
  }

  async handleClick(notification: NotificationInfo): Promise<void> {
    if (!notification.isRead) {
      await this.commentModel.markAsRead(notification.id);
      notification.isRead = true;
    }
    let comment = await this.commentModel.getCommentById(notification.targetId);
    let songId = comment ? comment.songId : '';
    if (songId) {
      router.pushUrl({
        url: 'pages/CommentPage',
        params: { songId: songId, songName: '评论详情', highlightCommentId: notification.targetId }
      });
    }
  }

  async markAllRead(): Promise<void> {
    await this.commentModel.markAllAsRead(this.userModel.currentUser);
    await this.loadNotifications();
  }

  build() {
    Column() {
      // 顶部栏（expandSafeArea 后蓝条延伸到状态栏区域）
      Row() {
        Text('←')
          .fontSize(24).fontColor(TEXT_ON_PRIMARY).width(36).textAlign(TextAlign.Center)
          .onClick(() => { router.back(); })
        Text('消息通知')
          .fontSize(17).fontColor(TEXT_ON_PRIMARY).fontWeight(FontWeight.Bold)
          .layoutWeight(1).textAlign(TextAlign.Center)
        Text('已读')
          .fontSize(13).fontColor('#AACDFF')
          .width(50).textAlign(TextAlign.Center)
          .onClick(() => { this.markAllRead(); })
      }
      .width('100%').height(48).alignItems(VerticalAlign.Center)
      .backgroundColor(PRIMARY_BLUE).padding({ left: 8, right: 8, top: 40 })

      if (this.notifications.length === 0) {
        Column() {
          Text('🔔').fontSize(36)
          Text('暂无通知').fontSize(14).fontColor(TEXT_HINT).margin({ top: 10 })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Center)
        .margin({ top: 80 })
        .layoutWeight(1)
      } else {
        Scroll() {
          Column({ space: 8 }) {
            ForEach(this.notifications, (n: NotificationInfo) => {
              NotificationItem({
                notification: n,
                onClickHandler: (notif: NotificationInfo) => { this.handleClick(notif); }
              })
            }, (n: NotificationInfo) => n.id.toString())
          }
          .width('100%')
          .justifyContent(FlexAlign.Start)
          .padding({ left: 12, right: 12, top: 0, bottom: 16 })
        }
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .backgroundColor(BG_SECONDARY)
        .width('100%')
      }
    }
    .width('100%').height('100%')
    .justifyContent(FlexAlign.Start)
    .backgroundColor(BG_PRIMARY)
    .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])
  }
}
