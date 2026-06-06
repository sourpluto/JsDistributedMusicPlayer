/*
 * 歌曲评论页 —— 展示评论列表 + 发布评论/回复
 * 通过 expandSafeArea 实现顶部沉浸式，消除状态栏下方空白
 */

import { router } from '@kit.ArkUI';
import { promptAction } from '@kit.ArkUI';
import { CommentModel, CommentInfo } from '../model/CommentModel';
import { UserModel } from '../model/UserModel';
import { CommentItem } from '../components/CommentItem';
import { PRIMARY_BLUE, TEXT_PRIMARY, TEXT_HINT, TEXT_ON_PRIMARY,
  BG_PRIMARY, BG_SECONDARY, BG_CARD } from '../common/Theme';

@Entry
@Component
struct CommentPage {
  @State songId: string = '';
  @State songName: string = '';
  @State comments: CommentInfo[] = [];
  @State inputText: string = '';
  @State replyingTo: CommentInfo | null = null;
  @State replyText: string = '';
  @State highlightId: number = -1;
  @State isLoggedIn: boolean = false;

  private commentModel: CommentModel = CommentModel.getInstance();
  private userModel: UserModel = UserModel.getInstance();

  aboutToAppear(): void {
    this.isLoggedIn = this.userModel.isLoggedIn;
    let params = router.getParams() as Record<string, Object>;
    if (params) {
      this.songId = (params['songId'] as string) || '';
      this.songName = (params['songName'] as string) || '歌曲评论';
      this.highlightId = (params['highlightCommentId'] as number) || -1;
    }
    this.loadComments();
  }

  onPageShow(): void {
    this.isLoggedIn = this.userModel.isLoggedIn;
    this.loadComments();
  }

  async loadComments(): Promise<void> {
    this.comments = await this.commentModel.getComments(
      this.songId, this.userModel.currentUser);
  }

  showToast(msg: string): void {
    promptAction.showToast({ message: msg, duration: 1500 });
  }

  async handleLike(commentId: number): Promise<void> {
    if (!this.isLoggedIn) {
      this.showToast('请先登录');
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    let result = await this.commentModel.toggleLike(commentId, this.userModel.currentUser);
    if (result.liked) {
      let targetComment = this.findComment(commentId);
      if (targetComment && targetComment.userId !== this.userModel.currentUser) {
        let summary = targetComment.content.length > 30
          ? targetComment.content.substring(0, 30) + '...' : targetComment.content;
        await this.commentModel.addNotification(
          targetComment.userId, this.userModel.currentUser, 'like', commentId, summary);
      }
    }
    await this.loadComments();
  }

  handleReply(comment: CommentInfo): void {
    if (!this.isLoggedIn) {
      this.showToast('请先登录');
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    this.replyingTo = comment;
    this.replyText = '';
  }

  async submitReply(): Promise<void> {
    if (!this.replyingTo) return;
    if (this.replyText.trim().length === 0) {
      this.showToast('请输入回复内容');
      return;
    }
    let ok = await this.commentModel.addComment(
      this.songId, this.userModel.currentUser,
      this.replyText.trim(), this.replyingTo.id, this.replyingTo.userId);
    if (ok >= 0) {
      if (this.replyingTo.userId !== this.userModel.currentUser) {
        let summary = this.replyText.trim().length > 30
          ? this.replyText.trim().substring(0, 30) + '...' : this.replyText.trim();
        await this.commentModel.addNotification(
          this.replyingTo.userId, this.userModel.currentUser, 'comment', ok, summary);
      }
      this.replyingTo = null;
      this.replyText = '';
      await this.loadComments();
    } else {
      this.showToast('回复失败');
    }
  }

  async submitComment(): Promise<void> {
    if (!this.isLoggedIn) {
      this.showToast('请先登录');
      router.pushUrl({ url: 'pages/LoginPage' });
      return;
    }
    if (this.inputText.trim().length === 0) {
      this.showToast('请输入评论内容');
      return;
    }
    let ok = await this.commentModel.addComment(
      this.songId, this.userModel.currentUser, this.inputText.trim(), 0, '');
    if (ok >= 0) {
      this.inputText = '';
      await this.loadComments();
    } else {
      this.showToast('评论失败');
    }
  }

  private findComment(commentId: number): CommentInfo | null {
    for (let c of this.comments) {
      if (c.id === commentId) return c;
      for (let r of c.replies) {
        if (r.id === commentId) return r;
      }
    }
    return null;
  }

  build() {
    Stack() {
      Column() {
        // 顶部栏（expandSafeArea 后蓝条延伸到状态栏区域）
        Row() {
          Text('←')
            .fontSize(24).fontColor(TEXT_ON_PRIMARY).width(36).textAlign(TextAlign.Center)
            .onClick(() => { router.back(); })
          Text(this.songName)
            .fontSize(17).fontColor(TEXT_ON_PRIMARY).fontWeight(FontWeight.Bold)
            .layoutWeight(1).maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .textAlign(TextAlign.Center)
          Row().width(36)
        }
        .width('100%').height(48).alignItems(VerticalAlign.Center)
        .backgroundColor(PRIMARY_BLUE).padding({ left: 8, right: 8, top: 40 })

        // 评论列表
        Scroll() {
          Column() {
            if (this.comments.length === 0) {
              Column() {
                Text('💬').fontSize(36)
                Text('暂无评论，快来抢沙发吧~')
                  .fontSize(14).fontColor(TEXT_HINT).margin({ top: 10 })
              }
              .width('100%').alignItems(HorizontalAlign.Center)
              .margin({ top: 80 })
            }

            ForEach(this.comments, (comment: CommentInfo) => {
              CommentItem({
                comment: comment,
                isReply: false,
                highlightId: this.highlightId,
                onLikeHandler: (cid: number) => { this.handleLike(cid); },
                onReplyHandler: (c: CommentInfo) => { this.handleReply(c); }
              })
            }, (c: CommentInfo) => `c_${c.id}`)

            Blank().height(80)
          }
          .width('100%')
          .justifyContent(FlexAlign.Start)
          .padding({ left: 12, right: 12, top: 0 })
        }
        .scrollBar(BarState.Off)
        .layoutWeight(1)
        .backgroundColor(BG_SECONDARY)
        .width('100%')

        // 底部输入框
        Row() {
          TextInput({ text: this.inputText, placeholder: '发表评论...' })
            .fontSize(13).height(36).layoutWeight(1).borderRadius(18)
            .backgroundColor(BG_SECONDARY).padding({ left: 14, right: 14 })
            .onChange((v: string) => { this.inputText = v; })
            .onSubmit(() => { this.submitComment(); })
          Button('发送')
            .height(36).fontSize(13).fontColor(TEXT_ON_PRIMARY)
            .backgroundColor(PRIMARY_BLUE).borderRadius(18)
            .padding({ left: 14, right: 14 }).margin({ left: 8 })
            .onClick(() => { this.submitComment(); })
        }
        .width('100%')
        .padding({ left: 12, right: 12, top: 8, bottom: 6 })
        .backgroundColor(BG_CARD)
        .border({ width: { top: 1 }, color: '#E8ECF1' })
      }
      .width('100%').height('100%')
      .justifyContent(FlexAlign.Start)
      .backgroundColor(BG_PRIMARY)
      .expandSafeArea([SafeAreaType.SYSTEM], [SafeAreaEdge.TOP])

      // 回复弹框
      if (this.replyingTo !== null) {
        Column() {
          Column()
            .width('100%').height('100%')
            .backgroundColor('#80000000')
            .onClick(() => { this.replyingTo = null; })
          Column({ space: 8 }) {
            Text(`回复 ${this.replyingTo?.userId}`)
              .fontSize(14).fontColor(TEXT_PRIMARY).fontWeight(FontWeight.Bold).width('100%')
            TextInput({ text: this.replyText, placeholder: '写下你的回复...' })
              .width('100%').height(60).fontSize(13).borderRadius(8)
              .backgroundColor(BG_SECONDARY)
              .padding({ left: 10, top: 8, right: 10, bottom: 8 })
              .onChange((v: string) => { this.replyText = v; })
            Row({ space: 10 }) {
              Button('取消')
                .layoutWeight(1).height(36).fontSize(13)
                .backgroundColor(BG_SECONDARY).fontColor('#666').borderRadius(8)
                .onClick(() => { this.replyingTo = null; })
              Button('回复')
                .layoutWeight(1).height(36).fontSize(13)
                .backgroundColor(PRIMARY_BLUE).fontColor(TEXT_ON_PRIMARY).borderRadius(8)
                .onClick(() => { this.submitReply(); })
            }
            .width('100%').margin({ top: 4 })
          }
          .width('80%').backgroundColor(Color.White).borderRadius(12).padding(16)
          .position({ x: '10%', y: '40%' })
        }
        .width('100%').height('100%')
      }
    }
    .width('100%').height('100%')
  }
}
