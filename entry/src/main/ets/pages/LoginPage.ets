/*
 * 登录/注册页面 - 蓝白主题
 */

import { router } from '@kit.ArkUI';
import { UserModel } from '../model/UserModel';
import { hilog } from '@kit.PerformanceAnalysisKit';
import {
  PRIMARY_BLUE, TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT,
  TEXT_ON_PRIMARY, BG_PRIMARY
} from '../common/Theme';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[LoginPage]';

@Entry
@Component
struct LoginPage {
  @State username: string = '';
  @State password: string = '';
  @State confirmPassword: string = '';
  @State isRegisterMode: boolean = false;
  @State message: string = '';
  @State showMessage: boolean = false;

  private userModel: UserModel = UserModel.getInstance();
  private showMessageTimer: number = -1;

  aboutToDisappear(): void {
    if (this.showMessageTimer >= 0) {
      clearTimeout(this.showMessageTimer);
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

  private async handleSubmit(): Promise<void> {
    if (this.username.trim().length === 0) {
      this.showToast('请输入用户名');
      return;
    }
    if (this.password.length === 0) {
      this.showToast('请输入密码');
      return;
    }

    if (this.isRegisterMode) {
      if (this.password !== this.confirmPassword) {
        this.showToast('两次密码输入不一致');
        return;
      }
      if (this.password.length < 4) {
        this.showToast('密码至少4位');
        return;
      }
      let ok = await this.userModel.register(this.username, this.password);
      if (ok) {
        this.showToast('注册成功，请登录');
        this.isRegisterMode = false;
        this.password = '';
        this.confirmPassword = '';
      } else {
        this.showToast('注册失败，用户名可能已存在');
      }
    } else {
      let ok = await this.userModel.login(this.username, this.password);
      if (ok) {
        hilog.info(DOMAIN, TAG, 'login success');
        router.back();
      } else {
        this.showToast('用户名或密码错误');
      }
    }
  }

  private switchMode(): void {
    this.isRegisterMode = !this.isRegisterMode;
    this.message = '';
    this.showMessage = false;
  }

  build() {
    Stack({ alignContent: Alignment.TopStart }) {
      Column() {
        // 顶部导航
        Row() {
          Text('←')
            .fontSize(24)
            .fontColor(TEXT_ON_PRIMARY)
            .width(40)
            .textAlign(TextAlign.Center)
            .onClick(() => { router.back(); })
          Text(this.isRegisterMode ? '注册' : '登录')
            .fontSize(18)
            .fontColor(TEXT_ON_PRIMARY)
            .fontWeight(FontWeight.Bold)
            .layoutWeight(1)
            .textAlign(TextAlign.Center)
          Row().width(40)
        }
        .width('100%')
        .height(48)
        .alignItems(VerticalAlign.Center)

        // Logo
        Column() {
          Text('🎵')
            .fontSize(64)
        }
        .width('100%')
        .margin({ top: 48, bottom: 32 })
        .alignItems(HorizontalAlign.Center)

        // 输入表单
        Column({ space: 16 }) {
          TextInput({ text: this.username, placeholder: '用户名' })
            .width('100%')
            .height(44)
            .fontSize(15)
            .backgroundColor('#33FFFFFF')
            .fontColor(TEXT_ON_PRIMARY)
            .placeholderColor('#88FFFFFF')
            .borderRadius(8)
            .padding({ left: 14 })
            .onChange((value: string) => { this.username = value; })

          TextInput({ text: this.password, placeholder: '密码' })
            .width('100%')
            .height(44)
            .fontSize(15)
            .backgroundColor('#33FFFFFF')
            .fontColor(TEXT_ON_PRIMARY)
            .placeholderColor('#88FFFFFF')
            .borderRadius(8)
            .padding({ left: 14 })
            .type(InputType.Password)
            .onChange((value: string) => { this.password = value; })

          if (this.isRegisterMode) {
            TextInput({ text: this.confirmPassword, placeholder: '确认密码' })
              .width('100%')
              .height(44)
              .fontSize(15)
              .backgroundColor('#33FFFFFF')
              .fontColor(TEXT_ON_PRIMARY)
              .placeholderColor('#88FFFFFF')
              .borderRadius(8)
              .padding({ left: 14 })
              .type(InputType.Password)
              .onChange((value: string) => { this.confirmPassword = value; })
          }

          Button(this.isRegisterMode ? '注 册' : '登 录')
            .width('100%')
            .height(44)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor(TEXT_ON_PRIMARY)
            .backgroundColor(PRIMARY_BLUE)
            .borderRadius(22)
            .margin({ top: 12 })
            .onClick(() => { this.handleSubmit(); })

          Row() {
            Text(this.isRegisterMode ? '已有账号？' : '没有账号？')
              .fontSize(13)
              .fontColor('#88FFFFFF')
            Text(this.isRegisterMode ? '去登录' : '去注册')
              .fontSize(13)
              .fontColor(TEXT_ON_PRIMARY)
              .fontWeight(FontWeight.Bold)
              .onClick(() => { this.switchMode(); })
          }
          .justifyContent(FlexAlign.Center)
          .width('100%')
          .margin({ top: 8 })
        }
        .width('100%')
        .padding({ left: 24, right: 24 })
      }
      .width('100%')
      .height('100%')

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
    }
    .width('100%')
    .height('100%')
    .backgroundColor(PRIMARY_BLUE)
  }
}
