/*
 * 歌单模型：使用关系型数据库（RelationalStore）管理歌单和歌曲关联
 * 表结构：
 *   PLAYLIST: id, userId, name, description, type(0=普通,1=红心), createdAt
 *   PLAYLIST_SONG: id, playlistId, songId(fileUri), songName
 */

import { relationalStore } from '@kit.ArkData';
import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[PlaylistModel]';
const STORE_CONFIG: relationalStore.StoreConfig = {
  name: 'music_playlist.db',
  securityLevel: relationalStore.SecurityLevel.S2
};

const SQL_CREATE_PLAYLIST = `
  CREATE TABLE IF NOT EXISTS PLAYLIST (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    userId TEXT NOT NULL,
    name TEXT NOT NULL,
    description TEXT DEFAULT '',
    type INTEGER DEFAULT 0,
    createdAt TEXT NOT NULL
  )`;

const SQL_CREATE_PLAYLIST_SONG = `
  CREATE TABLE IF NOT EXISTS PLAYLIST_SONG (
    id INTEGER PRIMARY KEY AUTOINCREMENT,
    playlistId INTEGER NOT NULL,
    songId TEXT NOT NULL,
    songName TEXT NOT NULL,
    FOREIGN KEY (playlistId) REFERENCES PLAYLIST(id) ON DELETE CASCADE
  )`;

export interface PlaylistInfo {
  id: number;
  userId: string;
  name: string;
  description: string;
  type: number;       // 0=普通歌单, 1=红心歌单
  createdAt: string;
  songCount: number;  // 查询时填充
}

export interface PlaylistSong {
  id: number;
  playlistId: number;
  songId: string;     // fileUri（rawfile 文件名）
  songName: string;
}

export class PlaylistModel {
  private static instance: PlaylistModel | null = null;
  private store: relationalStore.RdbStore | null = null;

  static getInstance(): PlaylistModel {
    if (!PlaylistModel.instance) {
      PlaylistModel.instance = new PlaylistModel();
    }
    return PlaylistModel.instance;
  }

  async init(context: common.Context): Promise<void> {
    if (this.store) {
      return;
    }
    try {
      this.store = await relationalStore.getRdbStore(context, STORE_CONFIG);
      await this.store.executeSql(SQL_CREATE_PLAYLIST);
      await this.store.executeSql(SQL_CREATE_PLAYLIST_SONG);
      hilog.info(DOMAIN, TAG, 'database initialized');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'database init failed');
    }
  }

  // ==================== 歌单 CRUD ====================

  /** 获取用户的所有歌单（含红心歌单）—— 供其他用户主页查看 */
  async getPlaylistsByUserId(userId: string): Promise<PlaylistInfo[]> {
    return await this.getPlaylists(userId);
  }

  /**
   * 步骤3：强制刷新缓存的方法（虽然当前无缓存，但为了防御）
   * 直接调用 getPlaylists，不做任何缓存
   */
  public async refreshAllPlaylists(userId: string): Promise<PlaylistInfo[]> {
    hilog.info(DOMAIN, TAG, 'refreshAllPlaylists: forcing refresh for userId=%{public}s', userId);
    return this.getPlaylists(userId);
  }

  /**
   * 获取用户的所有歌单（含红心歌单）
   * 使用 LEFT JOIN 一次性查询歌单信息和歌曲数量，确保数据实时性
   * 步骤2：使用 COUNT(DISTINCT ps.songId) 避免重复计数
   */
  async getPlaylists(userId: string): Promise<PlaylistInfo[]> {
    if (!this.store) {
      return [];
    }
    let result: PlaylistInfo[] = [];
    try {
      // 使用 LEFT JOIN 一次性查询歌单信息和歌曲数量
      // 添加 DISTINCT 避免重复记录影响计数
      const sql = `
        SELECT 
          p.id, p.userId, p.name, p.description, p.type, p.createdAt,
          COUNT(DISTINCT ps.songId) as songCount
        FROM PLAYLIST p
        LEFT JOIN PLAYLIST_SONG ps ON p.id = ps.playlistId
        WHERE p.userId = ?
        GROUP BY p.id
        ORDER BY p.createdAt DESC
      `;
      hilog.info(DOMAIN, TAG, 'getPlaylists: querying for userId=%{public}s', userId);
      let rs = await this.store.querySql(sql, [userId]);
      while (rs.goToNextRow()) {
        let songCount = rs.getLong(rs.getColumnIndex('songCount'));
        let playlistInfo: PlaylistInfo = {
          id: rs.getLong(rs.getColumnIndex('id')),
          userId: rs.getString(rs.getColumnIndex('userId')),
          name: rs.getString(rs.getColumnIndex('name')),
          description: rs.getString(rs.getColumnIndex('description')),
          type: rs.getLong(rs.getColumnIndex('type')),
          createdAt: rs.getString(rs.getColumnIndex('createdAt')),
          songCount: songCount
        };
        result.push(playlistInfo);
        hilog.info(DOMAIN, TAG, '  playlist[%{public}d] %{public}s: %{public}d songs', 
          playlistInfo.id, playlistInfo.name, playlistInfo.songCount);
      }
      rs.close();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getPlaylists failed: %{public}s', JSON.stringify(err));
    }
    return result;
  }

  /** 创建歌单 */
  async createPlaylist(userId: string, name: string, description: string, type: number = 0): Promise<number> {
    if (!this.store) {
      return -1;
    }
    try {
      let valueBucket: relationalStore.ValuesBucket = {
        'userId': userId,
        'name': name,
        'description': description,
        'type': type,
        'createdAt': new Date().toISOString()
      };
      let rowId = await this.store.insert('PLAYLIST', valueBucket);
      hilog.info(DOMAIN, TAG, 'createPlaylist success, id=%{public}d', rowId);
      // 步骤4：创建歌单后发送刷新信号
      AppStorage.setOrCreate<number>('refreshPlaylistSignal', Date.now());
      return rowId;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'createPlaylist failed');
      return -1;
    }
  }

  /** 更新歌单名称和描述 */
  async updatePlaylist(playlistId: number, name: string, description: string): Promise<boolean> {
    if (!this.store) {
      return false;
    }
    try {
      let valueBucket: relationalStore.ValuesBucket = {
        'name': name,
        'description': description
      };
      let predicates = new relationalStore.RdbPredicates('PLAYLIST');
      predicates.equalTo('id', playlistId);
      await this.store.update(valueBucket, predicates);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'updatePlaylist failed');
      return false;
    }
  }

  /** 删除歌单（不删除歌曲文件） */
  async deletePlaylist(playlistId: number): Promise<boolean> {
    if (!this.store) {
      return false;
    }
    try {
      // 先删除关联歌曲
      let songPredicates = new relationalStore.RdbPredicates('PLAYLIST_SONG');
      songPredicates.equalTo('playlistId', playlistId);
      await this.store.delete(songPredicates);
      // 再删除歌单
      let predicates = new relationalStore.RdbPredicates('PLAYLIST');
      predicates.equalTo('id', playlistId);
      await this.store.delete(predicates);
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'deletePlaylist failed');
      return false;
    }
  }

  /**
   * 获取歌单详情
   * 使用 LEFT JOIN 一次性查询歌单信息和歌曲数量，确保数据实时性
   * 步骤2：使用 COUNT(DISTINCT ps.songId) 避免重复计数
   */
  async getPlaylistById(playlistId: number): Promise<PlaylistInfo | null> {
    if (!this.store) {
      return null;
    }
    try {
      const sql = `
        SELECT 
          p.id, p.userId, p.name, p.description, p.type, p.createdAt,
          COUNT(DISTINCT ps.songId) as songCount
        FROM PLAYLIST p
        LEFT JOIN PLAYLIST_SONG ps ON p.id = ps.playlistId
        WHERE p.id = ?
        GROUP BY p.id
      `;
      let rs = await this.store.querySql(sql, [playlistId]);
      if (rs.goToNextRow()) {
        let info: PlaylistInfo = {
          id: rs.getLong(rs.getColumnIndex('id')),
          userId: rs.getString(rs.getColumnIndex('userId')),
          name: rs.getString(rs.getColumnIndex('name')),
          description: rs.getString(rs.getColumnIndex('description')),
          type: rs.getLong(rs.getColumnIndex('type')),
          createdAt: rs.getString(rs.getColumnIndex('createdAt')),
          songCount: rs.getLong(rs.getColumnIndex('songCount'))
        };
        rs.close();
        return info;
      }
      rs.close();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getPlaylistById failed: %{public}s', JSON.stringify(err));
    }
    return null;
  }

  // ==================== 歌单内歌曲管理 ====================

  /** 获取歌单中的歌曲列表 */
  async getSongs(playlistId: number): Promise<PlaylistSong[]> {
    if (!this.store) {
      return [];
    }
    let result: PlaylistSong[] = [];
    try {
      let predicates = new relationalStore.RdbPredicates('PLAYLIST_SONG');
      predicates.equalTo('playlistId', playlistId);
      predicates.orderByAsc('id');
      let rs = await this.store.query(predicates);
      while (rs.goToNextRow()) {
        result.push({
          id: rs.getLong(rs.getColumnIndex('id')),
          playlistId: rs.getLong(rs.getColumnIndex('playlistId')),
          songId: rs.getString(rs.getColumnIndex('songId')),
          songName: rs.getString(rs.getColumnIndex('songName'))
        });
      }
      rs.close();
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getSongs failed');
    }
    return result;
  }

  /** 获取歌单中歌曲数量 */
  async getSongCount(playlistId: number): Promise<number> {
    if (!this.store) {
      return 0;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('PLAYLIST_SONG');
      predicates.equalTo('playlistId', playlistId);
      let rs = await this.store.query(predicates);
      let count = rs.rowCount;
      rs.close();
      return count;
    } catch (err) {
      return 0;
    }
  }

  /** 向歌单中添加歌曲 */
  async addSong(playlistId: number, songId: string, songName: string): Promise<boolean> {
    if (!this.store) {
      return false;
    }
    try {
      // 检查是否已存在
      let checkPredicates = new relationalStore.RdbPredicates('PLAYLIST_SONG');
      checkPredicates.equalTo('playlistId', playlistId);
      checkPredicates.equalTo('songId', songId);
      let rs = await this.store.query(checkPredicates);
      if (rs.rowCount > 0) {
        rs.close();
        return true; // 已存在，不算失败
      }
      rs.close();

      let valueBucket: relationalStore.ValuesBucket = {
        'playlistId': playlistId,
        'songId': songId,
        'songName': songName
      };
      await this.store.insert('PLAYLIST_SONG', valueBucket);
      // 发送刷新信号，通知主页更新歌单列表
      AppStorage.setOrCreate<number>('refreshPlaylistSignal', Date.now());
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'addSong failed');
      return false;
    }
  }

  /** 从歌单中移除歌曲 */
  async removeSong(playlistId: number, songId: string): Promise<boolean> {
    if (!this.store) {
      return false;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('PLAYLIST_SONG');
      predicates.equalTo('playlistId', playlistId);
      predicates.equalTo('songId', songId);
      await this.store.delete(predicates);
      // 发送刷新信号，通知主页更新歌单列表
      AppStorage.setOrCreate<number>('refreshPlaylistSignal', Date.now());
      return true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'removeSong failed');
      return false;
    }
  }

  /** 检查歌曲是否在歌单中 */
  async hasSong(playlistId: number, songId: string): Promise<boolean> {
    if (!this.store) {
      return false;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('PLAYLIST_SONG');
      predicates.equalTo('playlistId', playlistId);
      predicates.equalTo('songId', songId);
      let rs = await this.store.query(predicates);
      let has = rs.rowCount > 0;
      rs.close();
      return has;
    } catch (err) {
      return false;
    }
  }

  // ==================== 红心歌单（我喜欢的音乐） ====================

  /** 获取或创建红心歌单 */
  async getOrCreateHeartPlaylist(userId: string): Promise<number> {
    if (!this.store) {
      return -1;
    }
    try {
      let predicates = new relationalStore.RdbPredicates('PLAYLIST');
      predicates.equalTo('userId', userId);
      predicates.equalTo('type', 1); // type=1 表示红心歌单
      let rs = await this.store.query(predicates);
      if (rs.goToFirstRow()) {
        let id = rs.getLong(rs.getColumnIndex('id'));
        rs.close();
        return id;
      }
      rs.close();
      // 不存在则创建
      return await this.createPlaylist(userId, '我喜欢的音乐', '你的红心歌曲', 1);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'getOrCreateHeartPlaylist failed');
      return -1;
    }
  }

  /** 切换红心状态 */
  async toggleHeart(userId: string, songId: string, songName: string): Promise<boolean> {
    let playlistId = await this.getOrCreateHeartPlaylist(userId);
    if (playlistId < 0) {
      return false;
    }
    let has = await this.hasSong(playlistId, songId);
    let success = false;
    if (has) {
      success = await this.removeSong(playlistId, songId);
    } else {
      success = await this.addSong(playlistId, songId, songName);
    }
    // 注意：addSong 和 removeSong 内部已经发送了刷新信号，这里不需要重复发送
    return success;
  }

  /** 检查歌曲是否已红心 */
  async isHearted(userId: string, songId: string): Promise<boolean> {
    let playlistId = await this.getOrCreateHeartPlaylist(userId);
    if (playlistId < 0) {
      return false;
    }
    return await this.hasSong(playlistId, songId);
  }

  /** 获取红心歌单中的所有歌曲 */
  async getHeartSongs(userId: string): Promise<string[]> {
    let playlistId = await this.getOrCreateHeartPlaylist(userId);
    if (playlistId < 0) {
      return [];
    }
    let songs = await this.getSongs(playlistId);
    let result: string[] = [];
    for (let s of songs) {
      result.push(s.songId);
    }
    return result;
  }
}
