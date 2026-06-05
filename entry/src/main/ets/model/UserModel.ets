/*
 * 用户模型：使用 Preferences 存储用户账号信息
 * 存储字段：用户名、密码（简单哈希）、头像路径、个人简介
 */

import { preferences } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { util } from '@kit.ArkTS';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[UserModel]';
const PREF_NAME = 'music_user_data';

export interface UserInfo {
  username: string;
  avatarPath: string;
  bio: string;
}

export class UserModel {
  private static instance: UserModel | null = null;
  private pref: preferences.Preferences | null = null;

  // 当前登录用户
  private _currentUser: string = '';

  static getInstance(): UserModel {
    if (!UserModel.instance) {
      UserModel.instance = new UserModel();
    }
    return UserModel.instance;
  }

  get currentUser(): string {
    return this._currentUser;
  }

  get isLoggedIn(): boolean {
    return this._currentUser !== '';
  }

  async init(context: common.Context): Promise<void> {
    try {
      this.pref = await preferences.getPreferences(context, PREF_NAME);
      // 读取上次登录的用户
      this._currentUser = await this.pref.get('currentUser', '') as string;
      hilog.info(DOMAIN, TAG, 'UserModel init, currentUser: %{public}s', this._currentUser);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'UserModel init failed');
    }
  }

  /** 简单哈希函数（用于密码存储，非强安全场景） */
  private simpleHash(input: string): string {
    let hash = 0;
    for (let i = 0; i < input.length; i++) {
      let char = input.charCodeAt(i);
      hash = ((hash << 5) - hash) + char;
      hash = hash & hash; // Convert to 32bit integer
    }
    return hash.toString(16);
  }

  /** 注册新用户 */
  async register(username: string, password: string): Promise<boolean> {
    if (!this.pref) {
      return false;
    }
    let trimmedName = username.trim();
    if (trimmedName.length === 0 || password.length === 0) {
      return false;
    }
    try {
      // 检查用户是否已存在
      let userList = await this.pref.get('userList', '') as string;
      let users = userList ? userList.split(',') : [];
      if (users.indexOf(trimmedName) >= 0) {
        hilog.warn(DOMAIN, TAG, 'user already exists: %{public}s', trimmedName);
        return false;
      }
      // 存储密码哈希
      await this.pref.put(`user_${trimmedName}_password`, this.simpleHash(password));
      await this.pref.put(`user_${trimmedName}_avatar`, '');
      await this.pref.put(`user_${trimmedName}_bio`, '');
      // 更新用户列表
      users.push(trimmedName);
      await this.pref.put('userList', users.join(','));
      await this.pref.flush();
      hilog.info(DOMAIN, TAG, 'register success: %{public}s', trimmedName);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'register failed');
      return false;
    }
  }

  /** 登录 */
  async login(username: string, password: string): Promise<boolean> {
    if (!this.pref) {
      return false;
    }
    let trimmedName = username.trim();
    try {
      let storedHash = await this.pref.get(`user_${trimmedName}_password`, '') as string;
      if (storedHash === '' || storedHash !== this.simpleHash(password)) {
        return false;
      }
      this._currentUser = trimmedName;
      await this.pref.put('currentUser', trimmedName);
      await this.pref.flush();
      hilog.info(DOMAIN, TAG, 'login success: %{public}s', trimmedName);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'login failed');
      return false;
    }
  }

  /** 退出登录 */
  async logout(): Promise<void> {
    this._currentUser = '';
    if (this.pref) {
      await this.pref.put('currentUser', '');
      await this.pref.flush();
    }
    hilog.info(DOMAIN, TAG, 'logout');
  }

  /** 修改密码 */
  async changePassword(oldPassword: string, newPassword: string): Promise<boolean> {
    if (!this.pref || !this._currentUser) {
      return false;
    }
    try {
      let storedHash = await this.pref.get(`user_${this._currentUser}_password`, '') as string;
      if (storedHash !== this.simpleHash(oldPassword)) {
        return false;
      }
      await this.pref.put(`user_${this._currentUser}_password`, this.simpleHash(newPassword));
      await this.pref.flush();
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'changePassword failed');
      return false;
    }
  }

  /** 获取当前用户信息 */
  async getUserInfo(): Promise<UserInfo> {
    let info: UserInfo = { username: '', avatarPath: '', bio: '' };
    if (!this.pref || !this._currentUser) {
      return info;
    }
    try {
      info.username = this._currentUser;
      info.avatarPath = await this.pref.get(`user_${this._currentUser}_avatar`, '') as string;
      info.bio = await this.pref.get(`user_${this._currentUser}_bio`, '') as string;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getUserInfo failed');
    }
    return info;
  }

  /** 更新头像路径 */
  async updateAvatar(avatarPath: string): Promise<boolean> {
    if (!this.pref || !this._currentUser) {
      return false;
    }
    try {
      await this.pref.put(`user_${this._currentUser}_avatar`, avatarPath);
      await this.pref.flush();
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'updateAvatar failed');
      return false;
    }
  }

  /** 更新个人简介 */
  async updateBio(bio: string): Promise<boolean> {
    if (!this.pref || !this._currentUser) {
      return false;
    }
    try {
      await this.pref.put(`user_${this._currentUser}_bio`, bio);
      await this.pref.flush();
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'updateBio failed');
      return false;
    }
  }
}
