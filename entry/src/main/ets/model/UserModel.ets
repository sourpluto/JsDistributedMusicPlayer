/*
 * 用户模型：Preferences 存登录认证，USER 表存用户公开信息（头像/简介）
 * USER 表为唯一数据源，getUserInfoById 每次实时查询，杜绝缓存不一致
 * login 时自动将旧用户迁移至 USER 表，updateAvatar/updateBio 使用 upsert 模式
 */

import { preferences } from '@kit.ArkData';
import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[UserModel]';
const PREF_NAME = 'music_user_data';
const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'music_playlist.db',
  securityLevel: relationalStore.SecurityLevel.S2
};

const SQL_CREATE_USER = `
  CREATE TABLE IF NOT EXISTS USER (
    userId TEXT PRIMARY KEY,
    password TEXT NOT NULL,
    avatarPath TEXT DEFAULT '',
    bio TEXT DEFAULT '',
    createTime INTEGER NOT NULL
  )`;

export interface UserInfo {
  username: string;
  avatarPath: string;
  bio: string;
}

export class UserModel {
  private static instance: UserModel | null = null;
  private pref: preferences.Preferences | null = null;
  private store: relationalStore.RdbStore | null = null;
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
      this._currentUser = await this.pref.get('currentUser', '') as string;

      this.store = await relationalStore.getRdbStore(context, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_USER);

      hilog.info(DOMAIN, TAG, 'UserModel init, currentUser: %{public}s', this._currentUser);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'UserModel init failed');
    }
  }

  private simpleHash(input: string): string {
    let hash = 0;
    for (let i = 0; i < input.length; i++) {
      let char = input.charCodeAt(i);
      hash = ((hash << 5) - hash) + char;
      hash = hash & hash;
    }
    return hash.toString(16);
  }

  /** 确保用户在 USER 表中有记录（不存在则从 Preferences 迁移/新建） */
  private async ensureUserInTable(username: string, passwordHash: string): Promise<void> {
    if (!this.store || !username) return;
    try {
      let pred = new relationalStore.RdbPredicates('USER');
      pred.equalTo('userId', username);
      let rs = await this.store.query(pred);
      if (rs.rowCount > 0) {
        rs.close();
        return; // 已存在，无需迁移
      }
      rs.close();

      // 从 Preferences 读取可能的旧头像/简介
      let avatarPath = '';
      let bio = '';
      if (this.pref) {
        avatarPath = await this.pref.get(`user_${username}_avatar`, '') as string;
        bio = await this.pref.get(`user_${username}_bio`, '') as string;
      }

      let vb: relationalStore.ValuesBucket = {
        'userId': username,
        'password': passwordHash,
        'avatarPath': avatarPath,
        'bio': bio,
        'createTime': Date.now()
      };
      await this.store.insert('USER', vb);
      hilog.info(DOMAIN, TAG, 'migrated user to USER table: %{public}s', username);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'ensureUserInTable failed');
    }
  }

  /** 注册：双写 Preferences + USER 表 */
  async register(username: string, password: string): Promise<boolean> {
    if (!this.pref || !this.store) return false;
    let trimmedName = username.trim();
    if (trimmedName.length === 0 || password.length === 0) return false;
    try {
      let pred = new relationalStore.RdbPredicates('USER');
      pred.equalTo('userId', trimmedName);
      let rs = await this.store.query(pred);
      if (rs.rowCount > 0) {
        rs.close();
        hilog.warn(DOMAIN, TAG, 'user already exists: %{public}s', trimmedName);
        return false;
      }
      rs.close();

      let hash = this.simpleHash(password);

      // USER 表
      let vb: relationalStore.ValuesBucket = {
        'userId': trimmedName,
        'password': hash,
        'avatarPath': '',
        'bio': '',
        'createTime': Date.now()
      };
      await this.store.insert('USER', vb);

      // Preferences 兼容
      await this.pref.put(`user_${trimmedName}_password`, hash);
      await this.pref.put(`user_${trimmedName}_avatar`, '');
      await this.pref.put(`user_${trimmedName}_bio`, '');
      let userList = await this.pref.get('userList', '') as string;
      let users = userList ? userList.split(',') : [];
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

  /** 登录：验证密码后自动迁移至 USER 表 */
  async login(username: string, password: string): Promise<boolean> {
    if (!this.pref) return false;
    let trimmedName = username.trim();
    try {
      let storedHash = await this.pref.get(`user_${trimmedName}_password`, '') as string;
      let hash = this.simpleHash(password);
      if (storedHash === '' || storedHash !== hash) return false;

      this._currentUser = trimmedName;
      await this.pref.put('currentUser', trimmedName);
      await this.pref.flush();

      // 自动迁移：确保旧用户也存在于 USER 表
      await this.ensureUserInTable(trimmedName, storedHash);

      hilog.info(DOMAIN, TAG, 'login success: %{public}s', trimmedName);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'login failed');
      return false;
    }
  }

  async logout(): Promise<void> {
    this._currentUser = '';
    if (this.pref) {
      await this.pref.put('currentUser', '');
      await this.pref.flush();
    }
  }

  async changePassword(oldPassword: string, newPassword: string): Promise<boolean> {
    if (!this.pref || !this.store || !this._currentUser) return false;
    try {
      let storedHash = await this.pref.get(`user_${this._currentUser}_password`, '') as string;
      if (storedHash !== this.simpleHash(oldPassword)) return false;
      let newHash = this.simpleHash(newPassword);
      await this.pref.put(`user_${this._currentUser}_password`, newHash);
      await this.pref.flush();
      let vb: relationalStore.ValuesBucket = { 'password': newHash };
      let pred = new relationalStore.RdbPredicates('USER');
      pred.equalTo('userId', this._currentUser);
      await this.store.update(vb, pred);
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 获取当前用户信息（从 DB 实时查，不存在则回退 Preferences） */
  async getUserInfo(): Promise<UserInfo> {
    return await this.getUserInfoById(this._currentUser);
  }

  /** 根据 userId 查询用户信息：优先 USER 表，不存在则回退 Preferences */
  async getUserInfoById(userId: string): Promise<UserInfo> {
    let info: UserInfo = { username: userId, avatarPath: '', bio: '' };
    if (!userId) return info;

    // 1. 优先从 USER 表查询
    if (this.store) {
      try {
        let pred = new relationalStore.RdbPredicates('USER');
        pred.equalTo('userId', userId);
        let rs = await this.store.query(pred);
        if (rs.goToFirstRow()) {
          info.username = rs.getString(rs.getColumnIndex('userId'));
          info.avatarPath = rs.getString(rs.getColumnIndex('avatarPath'));
          info.bio = rs.getString(rs.getColumnIndex('bio'));
          rs.close();
          return info;
        }
        rs.close();
      } catch (err) {
        hilog.error(DOMAIN, TAG, 'getUserInfoById from DB failed');
      }
    }

    // 2. USER 表无记录，回退 Preferences（兼容旧数据）
    if (this.pref) {
      try {
        info.username = userId;
        info.avatarPath = await this.pref.get(`user_${userId}_avatar`, '') as string;
        info.bio = await this.pref.get(`user_${userId}_bio`, '') as string;
      } catch (err) { /* ignore */ }
    }

    return info;
  }

  /** 更新头像：先确保 USER 表有记录，再 UPDATE（upsert 模式） */
  async updateAvatar(avatarPath: string): Promise<boolean> {
    if (!this.pref || !this.store || !this._currentUser) return false;
    try {
      // Preferences（向后兼容）
      await this.pref.put(`user_${this._currentUser}_avatar`, avatarPath);
      await this.pref.flush();

      // USER 表：先确保记录存在（upsert）
      let storedHash = await this.pref.get(`user_${this._currentUser}_password`, '') as string;
      await this.ensureUserInTable(this._currentUser, storedHash);

      let vb: relationalStore.ValuesBucket = { 'avatarPath': avatarPath };
      let pred = new relationalStore.RdbPredicates('USER');
      pred.equalTo('userId', this._currentUser);
      await this.store.update(vb, pred);

      hilog.info(DOMAIN, TAG, 'updateAvatar success, path: %{public}s', avatarPath);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'updateAvatar failed');
      return false;
    }
  }

  /** 更新简介：先确保 USER 表有记录，再 UPDATE（upsert 模式） */
  async updateBio(bio: string): Promise<boolean> {
    if (!this.pref || !this.store || !this._currentUser) return false;
    try {
      // Preferences（向后兼容）
      await this.pref.put(`user_${this._currentUser}_bio`, bio);
      await this.pref.flush();

      // USER 表：先确保记录存在（upsert）
      let storedHash = await this.pref.get(`user_${this._currentUser}_password`, '') as string;
      await this.ensureUserInTable(this._currentUser, storedHash);

      let vb: relationalStore.ValuesBucket = { 'bio': bio };
      let pred = new relationalStore.RdbPredicates('USER');
      pred.equalTo('userId', this._currentUser);
      await this.store.update(vb, pred);

      hilog.info(DOMAIN, TAG, 'updateBio success');
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'updateBio failed');
      return false;
    }
  }
}
