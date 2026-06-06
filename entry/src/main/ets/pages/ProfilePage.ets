/*
 * 个人主页：修改头像、密码、简介、退出登录 + 占位功能卡片
 * - 所有用户信息从 USER 表实时读取，修改后双写 DB+Pref
 */

import { router } from '@kit.ArkUI';
import { common } from '@kit.AbilityKit';
import { picker } from '@kit.CoreFileKit';
import { fileIo } from '@kit.CoreFileKit';
import { promptAction } from '@kit.ArkUI';
import { CommentModel } from '../model/CommentModel';
import { UserModel, UserInfo } from '../model/UserModel';
import {
  PRIMARY_BLUE, TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT,
  TEXT_ON_PRIMARY, BG_PRIMARY, BG_SECONDARY, BG_CARD, COLOR_DANGER
} from '../common/Theme';

@Entry
@Component
struct ProfilePage {
  @State avatarPath: string = '';
  @State bio: string = '';
  @State username: string = '';
  @State showPasswordDialog: boolean = false;
  @State oldPassword: string = '';
  @State newPassword: string = '';
  @State confirmNewPassword: string = '';
  @State showBioDialog: boolean = false;
  @State editBio: string = '';
  @State nightMode: boolean = false;
  @State unreadNotificationCount: number = 0;

  private userModel: UserModel = UserModel.getInstance();
  private commentModel: CommentModel = CommentModel.getInstance();
  private context: common.UIAbilityContext | null = null;

  aboutToAppear(): void {
    this.context = getContext(this) as common.UIAbilityContext;
    this.loadUserInfo();
  }

  onPageShow(): void {
    this.loadUserInfo();
    this.loadUnreadCount();
  }

  private async loadUnreadCount(): Promise<void> {
    this.unreadNotificationCount = await this.commentModel.getUnreadCount(this.userModel.currentUser);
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

  /** 从 USER 表（或回退 Preferences）加载最新用户信息 */
  private async loadUserInfo(): Promise<void> {
    let info = await this.userModel.getUserInfo();
    this.username = info.username;
    this.bio = info.bio;
    if (info.avatarPath && this.fileExists(info.avatarPath)) {
      this.avatarPath = this.toFileUri(info.avatarPath);
    } else {
      this.avatarPath = '';
    }
  }

  private showToast(msg: string): void {
    promptAction.showToast({ message: msg, duration: 2000 });
  }

  private showDevToast(msg: string): void {
    promptAction.showToast({ message: msg, duration: 1500 });
  }

  private async selectAvatar(): Promise<void> {
    try {
      let photoPicker = new picker.PhotoViewPicker();
      let result = await photoPicker.select({
        MIMEType: picker.PhotoViewMIMETypes.IMAGE_TYPE,
        maxSelectNumber: 1
      });
      if (!result.photoUris || result.photoUris.length === 0) return;
      let srcUri = result.photoUris[0];
      if (!this.context) return;

      let avatarDir = `${this.context.filesDir}/avatar`;
      try { fileIo.mkdirSync(avatarDir, true); } catch (e) { /* 目录可能已存在 */ }

      let fileName = `avatar_${this.username}.jpg`;
      let destPath = `${avatarDir}/${fileName}`;

      try {
        let srcFile = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY);
        let destFile = fileIo.openSync(destPath,
          fileIo.OpenMode.CREATE | fileIo.OpenMode.WRITE_ONLY | fileIo.OpenMode.TRUNC);
        let buf = new ArrayBuffer(4096);
        let readLen = 0;
        while ((readLen = fileIo.readSync(srcFile.fd, buf)) > 0) {
          fileIo.writeSync(destFile.fd, buf, { length: readLen });
        }
        fileIo.closeSync(srcFile);
        fileIo.closeSync(destFile);

        // 验证文件确实写入成功
        if (!this.fileExists(destPath)) {
          this.showToast('头像保存失败，请重试');
          return;
        }

        let ok = await this.userModel.updateAvatar(destPath);
        if (ok) {
          this.avatarPath = this.toFileUri(destPath);
          this.showToast('头像更新成功');
        } else {
          this.showToast('头像保存失败');
        }
      } catch (copyErr) {
        this.showToast('图片保存失败，请重试');
      }
    } catch (err) {
      this.showToast('选择图片失败');
    }
  }

  private async changePassword(): Promise<void> {
    if (this.oldPassword.length === 0 || this.newPassword.length === 0) {
      this.showToast('密码不能为空'); return;
    }
    if (this.newPassword !== this.confirmNewPassword) {
      this.showToast('两次密码输入不一致'); return;
    }
    if (this.newPassword.length < 4) {
      this.showToast('新密码至少4位'); return;
    }
    let ok = await this.userModel.changePassword(this.oldPassword, this.newPassword);
    if (ok) {
      this.showToast('密码修改成功');
      this.showPasswordDialog = false;
      this.oldPassword = '';
      this.newPassword = '';
      this.confirmNewPassword = '';
    } else {
      this.showToast('原密码错误');
    }
  }

  private async updateBio(): Promise<void> {
    let ok = await this.userModel.updateBio(this.editBio);
    if (ok) {
      this.bio = this.editBio;
      this.showBioDialog = false;
      this.showToast('简介更新成功');
    } else {
      this.showToast('更新失败');
    }
  }

  private async handleLogout(): Promise<void> {
    await this.userModel.logout();
    router.back();
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        // 头部
        Column() {
          Row() {
            Text('←')
              .fontSize(24).fontColor(TEXT_ON_PRIMARY).width(40).textAlign(TextAlign.Center)
              .onClick(() => { router.back(); })
            Text('个人主页')
              .fontSize(18).fontColor(TEXT_ON_PRIMARY).fontWeight(FontWeight.Bold)
              .layoutWeight(1).textAlign(TextAlign.Center)
            Row().width(40)
          }
          .width('100%').height(48).alignItems(VerticalAlign.Center)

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
            Text('点击修改头像').fontSize(11).fontColor('#AACCFFFF').margin({ top: 6 })
          }
          .width('100%').alignItems(HorizontalAlign.Center)
          .padding({ top: 16, bottom: 20 })
          .onClick(() => { this.selectAvatar(); })
        }
        .width('100%').backgroundColor(PRIMARY_BLUE).padding({ top: 8 })

        // 内容区
        Scroll() {
          Column() {
            Column() {
              Row() {
                Text('用户名').fontSize(14).fontColor(TEXT_SECONDARY).layoutWeight(1)
                Text(this.username).fontSize(14).fontColor(TEXT_PRIMARY).fontWeight(FontWeight.Medium)
              }
              .width('100%').height(48)
              Divider().color('#F0F0F0').width('100%')
              Row() {
                Text('个人简介').fontSize(14).fontColor(TEXT_SECONDARY).layoutWeight(1)
                Text(this.bio || '未设置')
                  .fontSize(14).fontColor(this.bio ? TEXT_PRIMARY : TEXT_HINT)
                  .maxLines(1).textOverflow({ overflow: TextOverflow.Ellipsis })
                Text('›').fontSize(18).fontColor(TEXT_HINT).margin({ left: 4 })
              }
              .width('100%').height(48)
              .onClick(() => { this.editBio = this.bio; this.showBioDialog = true; })
              Divider().color('#F0F0F0').width('100%')
              Row() {
                Text('修改密码').fontSize(14).fontColor(TEXT_SECONDARY).layoutWeight(1)
                Text('›').fontSize(18).fontColor(TEXT_HINT)
              }
              .width('100%').height(48)
              .onClick(() => { this.showPasswordDialog = true; })
            }
            .width('100%').backgroundColor(BG_CARD).borderRadius(12)
            .padding({ left: 16, right: 12 })
            .margin({ left: 12, right: 12, top: 12 })

            // 占位功能
            Column({ space: 0 }) {
              Row() {
                Text('🎧').fontSize(18).width(36)
                Text('我的听歌').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
                Text('0 小时').fontSize(13).fontColor(TEXT_HINT)
                Text('›').fontSize(18).fontColor(TEXT_HINT).margin({ left: 4 })
              }
              .width('100%').height(48)
              .onClick(() => { this.showDevToast('功能开发中，敬请期待'); })
              Divider().color('#F0F0F0').width('100%')
              Row() {
                Text('🕐').fontSize(18).width(36)
                Text('最近播放').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
                Text('暂无').fontSize(13).fontColor(TEXT_HINT)
                Text('›').fontSize(18).fontColor(TEXT_HINT).margin({ left: 4 })
              }
              .width('100%').height(48)
              .onClick(() => { this.showDevToast('功能开发中，敬请期待'); })
              Divider().color('#F0F0F0').width('100%')
              Row() {
                Text('🌙').fontSize(18).width(36)
                Text('夜间模式').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.nightMode })
                  .onChange((value: boolean) => {
                    this.nightMode = value;
                    this.showDevToast('功能开发中，敬请期待');
                  })
              }
              .width('100%').height(48)
            }
            .width('100%').backgroundColor(BG_CARD).borderRadius(12)
            .padding({ left: 16, right: 12 })
            .margin({ left: 12, right: 12, top: 12 })

            // 消息通知入口
            Row() {
              Text('🔔').fontSize(18).width(36)
              Text('消息通知').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
              if (this.unreadNotificationCount > 0) {
                Row() {
                  Text(`${this.unreadNotificationCount}`)
                    .fontSize(11).fontColor(TEXT_ON_PRIMARY)
                }
                .backgroundColor(PRIMARY_BLUE).borderRadius(9)
                .padding({ left: 6, right: 6, top: 1, bottom: 1 })
                .margin({ right: 4 })
              }
              Text('›').fontSize(18).fontColor(TEXT_HINT)
            }
            .width('100%').height(48).backgroundColor(BG_CARD).borderRadius(12)
            .padding({ left: 16, right: 12 })
            .margin({ left: 12, right: 12, top: 10 })
            .onClick(() => { router.pushUrl({ url: 'pages/NotificationPage' }); })

            // 其他
            Column({ space: 0 }) {
              Row() {
                Text('📤').fontSize(18).width(36)
                Text('分享应用').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
                Text('›').fontSize(18).fontColor(TEXT_HINT)
              }
              .width('100%').height(48)
              .onClick(() => { this.showDevToast('功能开发中，敬请期待'); })
              Divider().color('#F0F0F0').width('100%')
              Row() {
                Text('ℹ️').fontSize(18).width(36)
                Text('关于我们').fontSize(14).fontColor(TEXT_PRIMARY).layoutWeight(1)
                Text('v1.0.0').fontSize(13).fontColor(TEXT_HINT)
                Text('›').fontSize(18).fontColor(TEXT_HINT).margin({ left: 4 })
              }
              .width('100%').height(48)
              .onClick(() => { this.showDevToast('HarmonyOS 音乐播放器\nQQ2672079484，承接本硕毕设'); })
            }
            .width('100%').backgroundColor(BG_CARD).borderRadius(12)
            .padding({ left: 16, right: 12 })
            .margin({ left: 12, right: 12, top: 12 })

            Button('退出登录')
              .width('90%').height(44).fontSize(16)
              .fontColor(COLOR_DANGER).backgroundColor('#0DFF4D4F').borderRadius(22)
              .margin({ top: 20, bottom: 16 })
              .onClick(() => { this.handleLogout(); })
          }
          .width('100%')
        }
        .scrollBar(BarState.Off).edgeEffect(EdgeEffect.Spring)
        .width('100%').layoutWeight(1).backgroundColor(BG_SECONDARY)
      }
      .width('100%').height('100%').backgroundColor(BG_PRIMARY)

      // 弹窗
      if (this.showPasswordDialog) { this.PasswordDialog() }
      if (this.showBioDialog) { this.BioDialog() }
    }
    .width('100%').height('100%')
  }

  @Builder PasswordDialog() {
    Column() {
      Column()
        .width('100%').height('100%').backgroundColor('#80000000')
        .onClick(() => { this.showPasswordDialog = false; })
      Column({ space: 12 }) {
        Text('修改密码')
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT_PRIMARY)
          .width('100%').textAlign(TextAlign.Center)
        TextInput({ text: this.oldPassword, placeholder: '原密码' })
          .width('100%').height(40).fontSize(14).type(InputType.Password)
          .borderRadius(8).backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.oldPassword = v; })
        TextInput({ text: this.newPassword, placeholder: '新密码' })
          .width('100%').height(40).fontSize(14).type(InputType.Password)
          .borderRadius(8).backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.newPassword = v; })
        TextInput({ text: this.confirmNewPassword, placeholder: '确认新密码' })
          .width('100%').height(40).fontSize(14).type(InputType.Password)
          .borderRadius(8).backgroundColor(BG_SECONDARY)
          .onChange((v: string) => { this.confirmNewPassword = v; })
        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1).height(40).fontSize(14)
            .backgroundColor(BG_SECONDARY).fontColor(TEXT_SECONDARY).borderRadius(8)
            .onClick(() => { this.showPasswordDialog = false; })
          Button('确认')
            .layoutWeight(1).height(40).fontSize(14)
            .backgroundColor(PRIMARY_BLUE).fontColor(TEXT_ON_PRIMARY).borderRadius(8)
            .onClick(() => { this.changePassword(); })
        }
        .width('100%').margin({ top: 4 })
      }
      .width('80%').backgroundColor(Color.White).borderRadius(12).padding(20)
      .position({ x: '10%', y: '35%' })
    }
    .width('100%').height('100%')
  }

  @Builder BioDialog() {
    Column() {
      Column()
        .width('100%').height('100%').backgroundColor('#80000000')
        .onClick(() => { this.showBioDialog = false; })
      Column({ space: 12 }) {
        Text('编辑个人简介')
          .fontSize(17).fontWeight(FontWeight.Bold).fontColor(TEXT_PRIMARY)
          .width('100%').textAlign(TextAlign.Center)
        TextInput({ text: this.editBio, placeholder: '写一段自我介绍...' })
          .width('100%').height(80).fontSize(14).borderRadius(8)
          .backgroundColor(BG_SECONDARY)
          .padding({ left: 12, top: 8, right: 12, bottom: 8 })
          .onChange((v: string) => { this.editBio = v; })
        Row({ space: 12 }) {
          Button('取消')
            .layoutWeight(1).height(40).fontSize(14)
            .backgroundColor(BG_SECONDARY).fontColor(TEXT_SECONDARY).borderRadius(8)
            .onClick(() => { this.showBioDialog = false; })
          Button('保存')
            .layoutWeight(1).height(40).fontSize(14)
            .backgroundColor(PRIMARY_BLUE).fontColor(TEXT_ON_PRIMARY).borderRadius(8)
            .onClick(() => { this.updateBio(); })
        }
        .width('100%')
      }
      .width('80%').backgroundColor(Color.White).borderRadius(12).padding(20)
      .position({ x: '10%', y: '35%' })
    }
    .width('100%').height('100%')
  }
}
