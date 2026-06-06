/*
 * 通知条目组件 —— 支持用户名点击跳转主页
 */

import { router } from '@kit.ArkUI';
import { NotificationInfo } from '../model/CommentModel';
import { UserModel } from '../model/UserModel';
import { PRIMARY_BLUE, TEXT_PRIMARY, TEXT_HINT } from '../common/Theme';

@Component
export struct NotificationItem {
  @Prop notification: NotificationInfo = {
    id: 0, recipientUserId: '', senderUserId: '', type: '',
    targetId: 0, targetContent: '', isRead: false, createTime: 0
  };

  onClickHandler?: (n: NotificationInfo) => void;

  private userModel: UserModel = UserModel.getInstance();

  private handleUsernameClick(): void {
    let clickedUser = this.notification.senderUserId;
    if (clickedUser === this.userModel.currentUser) {
      router.pushUrl({ url: 'pages/ProfilePage' });
    } else {
      router.pushUrl({ url: 'pages/OtherProfilePage', params: { userId: clickedUser } });
    }
  }

  build() {
    Row() {
      Text(this.notification.type === 'like' ? '❤️' : '💬')
        .fontSize(22)
        .width(40)
        .textAlign(TextAlign.Center)

      Column() {
        // 发送者用户名（可点击）+ 操作描述
        Row() {
          Text(this.notification.senderUserId)
            .fontSize(14)
            .fontColor(PRIMARY_BLUE)
            .fontWeight(this.notification.isRead ? FontWeight.Normal : FontWeight.Bold)
            .decoration({ type: TextDecorationType.Underline, color: PRIMARY_BLUE })
            .onClick(() => { this.handleUsernameClick(); })
          Text(this.notification.type === 'like' ? ' 点赞了你的评论' : ' 回复了你的评论')
            .fontSize(14)
            .fontColor(TEXT_PRIMARY)
            .fontWeight(this.notification.isRead ? FontWeight.Normal : FontWeight.Bold)
        }
        .width('100%')
        .alignItems(VerticalAlign.Center)

        Text(this.formatTime(this.notification.createTime))
          .fontSize(11)
          .fontColor(TEXT_HINT)
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      if (!this.notification.isRead) {
        Circle({ width: 8, height: 8 })
          .fill(PRIMARY_BLUE)
      }
    }
    .width('100%')
    .padding({ left: 12, right: 12, top: 12, bottom: 12 })
    .backgroundColor(this.notification.isRead ? Color.White : '#F0F7FF')
    .borderRadius(6)
    .onClick(() => {
      if (this.onClickHandler) this.onClickHandler(this.notification);
    })
  }

  private formatTime(timestamp: number): string {
    let diff = Date.now() - timestamp;
    if (diff < 60000) return '刚刚';
    if (diff < 3600000) return `${Math.floor(diff / 60000)}分钟前`;
    if (diff < 86400000) return `${Math.floor(diff / 3600000)}小时前`;
    let d = new Date(timestamp);
    return `${d.getMonth() + 1}-${d.getDate()} ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`;
  }
}
