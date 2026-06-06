/*
 * 评论与通知模型 —— 复用 music_playlist.db（与 PlaylistModel 同一数据库）
 * 表：COMMENT、COMMENT_LIKE、NOTIFICATION
 */

import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[CommentModel]';
const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'music_playlist.db',
  securityLevel: relationalStore.SecurityLevel.S2
};

const SQL_CREATE_COMMENT = `
  CREATE TABLE IF NOT EXISTS COMMENT (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    songId TEXT NOT NULL,
    userId TEXT NOT NULL,
    content TEXT NOT NULL,
    parentCommentId INTEGER DEFAULT 0,
    targetUserId TEXT DEFAULT '',
    likeCount INTEGER DEFAULT 0,
    createTime INTEGER NOT NULL
  )`;

const SQL_CREATE_COMMENT_LIKE = `
  CREATE TABLE IF NOT EXISTS COMMENT_LIKE (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    commentId INTEGER NOT NULL,
    userId TEXT NOT NULL,
    createTime INTEGER NOT NULL
  )`;

const SQL_CREATE_NOTIFICATION = `
  CREATE TABLE IF NOT EXISTS NOTIFICATION (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    recipientUserId TEXT NOT NULL,
    senderUserId TEXT NOT NULL,
    type TEXT NOT NULL,
    targetId INTEGER NOT NULL,
    targetContent TEXT DEFAULT '',
    isRead INTEGER DEFAULT 0,
    createTime INTEGER NOT NULL
  )`;

export interface CommentInfo {
  id: number;
  songId: string;
  userId: string;
  content: string;
  parentCommentId: number;
  targetUserId: string;
  likeCount: number;
  createTime: number;
  replies: CommentInfo[];       // 二级回复
  isLiked: boolean;             // 当前用户是否已点赞
}

export interface NotificationInfo {
  id: number;
  recipientUserId: string;
  senderUserId: string;
  type: string;                 // 'like' 或 'comment'
  targetId: number;
  targetContent: string;
  isRead: boolean;
  createTime: number;
}

export interface LikeResult {
  liked: boolean;
  likeCount: number;
}

export class CommentModel {
  private static instance: CommentModel | null = null;
  private store: relationalStore.RdbStore | null = null;

  static getInstance(): CommentModel {
    if (!CommentModel.instance) {
      CommentModel.instance = new CommentModel();
    }
    return CommentModel.instance;
  }

  getStore(): relationalStore.RdbStore | null {
    return this.store;
  }

  async init(context: common.Context): Promise<void> {
    if (this.store) return;
    try {
      this.store = await relationalStore.getRdbStore(context, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_COMMENT);
      await this.store.executeSql(SQL_CREATE_COMMENT_LIKE);
      await this.store.executeSql(SQL_CREATE_NOTIFICATION);
      hilog.info(DOMAIN, TAG, 'comment tables initialized');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'comment init failed');
    }
  }

  // ==================== 评论 ====================

  /** 添加评论（一级或回复） */
  async addComment(
    songId: string, userId: string, content: string,
    parentCommentId: number = 0, targetUserId: string = ''
  ): Promise<number> {
    if (!this.store) return -1;
    try {
      let vb: relationalStore.ValuesBucket = {
        'songId': songId,
        'userId': userId,
        'content': content,
        'parentCommentId': parentCommentId,
        'targetUserId': targetUserId,
        'likeCount': 0,
        'createTime': Date.now()
      };
      let rowId = await this.store.insert('COMMENT', vb);
      return rowId;
    } catch (err) {
      return -1;
    }
  }

  /** 获取歌曲评论列表（含二级回复），返回含点赞状态的树结构 */
  async getComments(songId: string, currentUserId: string): Promise<CommentInfo[]> {
    if (!this.store) return [];
    let result: CommentInfo[] = [];
    try {
      // 查询一级评论（parentCommentId=0），按时间倒序
      let pred = new relationalStore.RdbPredicates('COMMENT');
      pred.equalTo('songId', songId);
      pred.equalTo('parentCommentId', 0);
      pred.orderByDesc('createTime');
      let rs = await this.store.query(pred);
      while (rs.goToNextRow()) {
        let id = rs.getLong(rs.getColumnIndex('id'));
        let info: CommentInfo = {
          id: id,
          songId: rs.getString(rs.getColumnIndex('songId')),
          userId: rs.getString(rs.getColumnIndex('userId')),
          content: rs.getString(rs.getColumnIndex('content')),
          parentCommentId: 0,
          targetUserId: rs.getString(rs.getColumnIndex('targetUserId')),
          likeCount: rs.getLong(rs.getColumnIndex('likeCount')),
          createTime: rs.getLong(rs.getColumnIndex('createTime')),
          replies: [],
          isLiked: false
        };
        // 查点赞状态
        info.isLiked = await this._isLiked(id, currentUserId);
        // 查二级回复（按时间正序）
        info.replies = await this._getReplies(id, currentUserId);
        result.push(info);
      }
      rs.close();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getComments failed');
    }
    return result;
  }

  /** 获取某条评论的二级回复 */
  private async _getReplies(parentCommentId: number, currentUserId: string): Promise<CommentInfo[]> {
    if (!this.store) return [];
    let replies: CommentInfo[] = [];
    try {
      let pred = new relationalStore.RdbPredicates('COMMENT');
      pred.equalTo('parentCommentId', parentCommentId);
      pred.orderByAsc('createTime');
      let rs = await this.store.query(pred);
      while (rs.goToNextRow()) {
        let id = rs.getLong(rs.getColumnIndex('id'));
        replies.push({
          id: id,
          songId: rs.getString(rs.getColumnIndex('songId')),
          userId: rs.getString(rs.getColumnIndex('userId')),
          content: rs.getString(rs.getColumnIndex('content')),
          parentCommentId: parentCommentId,
          targetUserId: rs.getString(rs.getColumnIndex('targetUserId')),
          likeCount: rs.getLong(rs.getColumnIndex('likeCount')),
          createTime: rs.getLong(rs.getColumnIndex('createTime')),
          replies: [],
          isLiked: await this._isLiked(id, currentUserId)
        });
      }
      rs.close();
    } catch (err) { /* ignore */ }
    return replies;
  }

  /** 根据 ID 获取单条评论 */
  async getCommentById(commentId: number): Promise<CommentInfo | null> {
    if (!this.store) return null;
    try {
      let pred = new relationalStore.RdbPredicates('COMMENT');
      pred.equalTo('id', commentId);
      let rs = await this.store.query(pred);
      if (rs.goToFirstRow()) {
        let info: CommentInfo = {
          id: rs.getLong(rs.getColumnIndex('id')),
          songId: rs.getString(rs.getColumnIndex('songId')),
          userId: rs.getString(rs.getColumnIndex('userId')),
          content: rs.getString(rs.getColumnIndex('content')),
          parentCommentId: rs.getLong(rs.getColumnIndex('parentCommentId')),
          targetUserId: rs.getString(rs.getColumnIndex('targetUserId')),
          likeCount: rs.getLong(rs.getColumnIndex('likeCount')),
          createTime: rs.getLong(rs.getColumnIndex('createTime')),
          replies: [],
          isLiked: false
        };
        rs.close();
        return info;
      }
      rs.close();
    } catch (err) { /* ignore */ }
    return null;
  }

  // ==================== 点赞 ====================

  /** 检查用户是否已点赞某评论 */
  private async _isLiked(commentId: number, userId: string): Promise<boolean> {
    if (!this.store || !userId) return false;
    try {
      let pred = new relationalStore.RdbPredicates('COMMENT_LIKE');
      pred.equalTo('commentId', commentId);
      pred.equalTo('userId', userId);
      let rs = await this.store.query(pred);
      let has = rs.rowCount > 0;
      rs.close();
      return has;
    } catch (err) {
      return false;
    }
  }

  /** 切换点赞状态，返回新点赞数和是否已赞 */
  async toggleLike(commentId: number, userId: string): Promise<LikeResult> {
    let result: LikeResult = { liked: false, likeCount: 0 };
    if (!this.store) return result;
    try {
      let liked = await this._isLiked(commentId, userId);
      if (liked) {
        let pred = new relationalStore.RdbPredicates('COMMENT_LIKE');
        pred.equalTo('commentId', commentId);
        pred.equalTo('userId', userId);
        await this.store.delete(pred);
      } else {
        let vb: relationalStore.ValuesBucket = {
          'commentId': commentId,
          'userId': userId,
          'createTime': Date.now()
        };
        await this.store.insert('COMMENT_LIKE', vb);
      }
      let count = await this._countLikes(commentId);
      let vb: relationalStore.ValuesBucket = { 'likeCount': count };
      let pred2 = new relationalStore.RdbPredicates('COMMENT');
      pred2.equalTo('id', commentId);
      await this.store.update(vb, pred2);
      result.liked = !liked;
      result.likeCount = count;
    } catch (err) { /* ignore */ }
    return result;
  }

  private async _countLikes(commentId: number): Promise<number> {
    if (!this.store) return 0;
    try {
      let pred = new relationalStore.RdbPredicates('COMMENT_LIKE');
      pred.equalTo('commentId', commentId);
      let rs = await this.store.query(pred);
      let count = rs.rowCount;
      rs.close();
      return count;
    } catch (err) { return 0; }
  }

  // ==================== 通知 ====================

  /** 添加通知 */
  async addNotification(
    recipientUserId: string, senderUserId: string,
    type: string, targetId: number, targetContent: string
  ): Promise<boolean> {
    if (!this.store) return false;
    if (recipientUserId === senderUserId) return true; // 不给自己发通知
    try {
      let vb: relationalStore.ValuesBucket = {
        'recipientUserId': recipientUserId,
        'senderUserId': senderUserId,
        'type': type,
        'targetId': targetId,
        'targetContent': targetContent,
        'isRead': 0,
        'createTime': Date.now()
      };
      await this.store.insert('NOTIFICATION', vb);
      return true;
    } catch (err) {
      return false;
    }
  }

  /** 获取用户通知列表 */
  async getNotifications(userId: string): Promise<NotificationInfo[]> {
    if (!this.store) return [];
    let result: NotificationInfo[] = [];
    try {
      let pred = new relationalStore.RdbPredicates('NOTIFICATION');
      pred.equalTo('recipientUserId', userId);
      pred.orderByDesc('createTime');
      let rs = await this.store.query(pred);
      while (rs.goToNextRow()) {
        result.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          recipientUserId: rs.getString(rs.getColumnIndex('recipientUserId')),
          senderUserId: rs.getString(rs.getColumnIndex('senderUserId')),
          type: rs.getString(rs.getColumnIndex('type')),
          targetId: rs.getLong(rs.getColumnIndex('targetId')),
          targetContent: rs.getString(rs.getColumnIndex('targetContent')),
          isRead: rs.getLong(rs.getColumnIndex('isRead')) === 1,
          createTime: rs.getLong(rs.getColumnIndex('createTime'))
        });
      }
      rs.close();
    } catch (err) { /* ignore */ }
    return result;
  }

  /** 获取未读通知数量 */
  async getUnreadCount(userId: string): Promise<number> {
    if (!this.store) return 0;
    try {
      let pred = new relationalStore.RdbPredicates('NOTIFICATION');
      pred.equalTo('recipientUserId', userId);
      pred.equalTo('isRead', 0);
      let rs = await this.store.query(pred);
      let count = rs.rowCount;
      rs.close();
      return count;
    } catch (err) { return 0; }
  }

  /** 标记通知为已读 */
  async markAsRead(notificationId: number): Promise<boolean> {
    if (!this.store) return false;
    try {
      let vb: relationalStore.ValuesBucket = { 'isRead': 1 };
      let pred = new relationalStore.RdbPredicates('NOTIFICATION');
      pred.equalTo('id', notificationId);
      await this.store.update(vb, pred);
      return true;
    } catch (err) { return false; }
  }

  /** 标记所有通知为已读 */
  async markAllAsRead(userId: string): Promise<boolean> {
    if (!this.store) return false;
    try {
      let vb: relationalStore.ValuesBucket = { 'isRead': 1 };
      let pred = new relationalStore.RdbPredicates('NOTIFICATION');
      pred.equalTo('recipientUserId', userId);
      pred.equalTo('isRead', 0);
      await this.store.update(vb, pred);
      return true;
    } catch (err) { return false; }
  }
}
