/*
 * 评论条目组件 —— 可复用于一级评论和二级回复
 * 支持点赞、显示回复列表、回复按钮、用户名点击跳转主页
 */

import { router } from '@kit.ArkUI';
import { CommentInfo } from '../model/CommentModel';
import { UserModel } from '../model/UserModel';
import { PRIMARY_BLUE, TEXT_PRIMARY, TEXT_HINT, TEXT_ON_PRIMARY } from '../common/Theme';

@Component
export struct CommentItem {
  @Prop comment: CommentInfo = {
    id: 0, songId: '', userId: '', content: '', parentCommentId: 0,
    targetUserId: '', likeCount: 0, createTime: 0, replies: [], isLiked: false
  };
  @Prop isReply: boolean = false;
  @Prop highlightId: number = -1;

  onLikeHandler?: (commentId: number) => void;
  onReplyHandler?: (comment: CommentInfo) => void;

  private userModel: UserModel = UserModel.getInstance();

  private handleUsernameClick(): void {
    let clickedUser = this.comment.userId;
    if (clickedUser === this.userModel.currentUser) {
      router.pushUrl({ url: 'pages/ProfilePage' });
    } else {
      router.pushUrl({ url: 'pages/OtherProfilePage', params: { userId: clickedUser } });
    }
  }

  build() {
    Column() {
      // 主评论行
      Row() {
        Column() {
          // 用户 + 时间（用户名可点击跳转主页）
          Row() {
            Text(this.comment.userId)
              .fontSize(13)
              .fontColor(PRIMARY_BLUE)
              .fontWeight(FontWeight.Medium)
              .decoration({ type: TextDecorationType.Underline, color: PRIMARY_BLUE })
              .onClick(() => { this.handleUsernameClick(); })
            Text(this.formatTime(this.comment.createTime))
              .fontSize(11)
              .fontColor(TEXT_HINT)
              .margin({ left: 8 })
          }
          .width('100%')

          Text(this.comment.content)
            .fontSize(14)
            .fontColor(TEXT_PRIMARY)
            .width('100%')
            .margin({ top: 4 })
        }
        .layoutWeight(1)

        // 点赞按钮
        Column() {
          Text('👍')
            .fontSize(this.comment.isLiked ? 16 : 15)
            .fontColor(this.comment.isLiked ? TEXT_ON_PRIMARY : '#AAAAAA')
          Text(`${this.comment.likeCount}`)
            .fontSize(10)
            .fontColor(this.comment.isLiked ? PRIMARY_BLUE : '#AAAAAA')
            .fontWeight(this.comment.isLiked ? FontWeight.Bold : FontWeight.Normal)
            .margin({ top: 1 })
        }
        .alignItems(HorizontalAlign.Center)
        .justifyContent(FlexAlign.Center)
        .width(38).height(38)
        .borderRadius(19)
        .backgroundColor(this.comment.isLiked ? PRIMARY_BLUE : '#F0F0F0')
        .margin({ right: 2 })
        .onClick(() => {
          if (this.onLikeHandler) this.onLikeHandler(this.comment.id);
        })

        // 回复按钮
        Text('💬')
          .fontSize(16)
          .width(30).textAlign(TextAlign.Center)
          .onClick(() => {
            if (this.onReplyHandler) this.onReplyHandler(this.comment);
          })
      }
      .width('100%')
      .padding({ top: 8, bottom: 4, left: this.isReply ? 12 : 0, right: 4 })

      // 二级回复列表
      if (this.comment.replies && this.comment.replies.length > 0) {
        Column() {
          ForEach(this.comment.replies, (reply: CommentInfo) => {
            Column() {
              Divider().color('#F0F0F0').width('100%')
              CommentItem({
                comment: reply,
                isReply: true,
                highlightId: this.highlightId,
                onLikeHandler: this.onLikeHandler,
                onReplyHandler: this.onReplyHandler
              })
            }
            .width('100%')
            .padding({ left: 12 })
          }, (r: CommentInfo) => `r_${r.id}`)
        }
        .width('100%')
        .backgroundColor('#F8FAFD')
        .borderRadius(6)
        .margin({ top: 2, bottom: 4 })
      }

      Divider().color('#EEEEEE').width('100%')
    }
    .width('100%')
    .backgroundColor(this.comment.id === this.highlightId ? '#FFF9E6' : Color.Transparent)
    .borderRadius(this.comment.id === this.highlightId ? 4 : 0)
    .padding(this.comment.id === this.highlightId ? { left: 4, right: 4 } : {})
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
