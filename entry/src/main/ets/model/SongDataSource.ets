/*
 * 歌曲数据源：从 rawfile 目录扫描并缓存所有音频文件
 * 全局单例，所有页面共享同一份歌曲数据
 */

import { resourceManager } from '@kit.LocalizationKit';
import { hilog } from '@kit.PerformanceAnalysisKit';

const DOMAIN = 0x0000;
const TAG = 'MusicPlayer[SongDataSource]';
const AUDIO_EXT = ['.mp3', '.wav', '.flac', '.m4a', '.ogg', '.aac', '.wma'];

export class SongInfo {
  name: string;     // 歌曲显示名称（去除扩展名）
  fileUri: string;  // rawfile 中的文件名
  duration: number; // 时长（ms）

  constructor(name: string, fileUri: string, duration: number) {
    this.name = name;
    this.fileUri = fileUri;
    this.duration = duration;
  }
}

export class SongDataSource {
  private static instance: SongDataSource | null = null;
  songs: SongInfo[] = [];
  private resMgr: resourceManager.ResourceManager | null = null;
  private scanned: boolean = false;

  static getInstance(): SongDataSource {
    if (!SongDataSource.instance) {
      SongDataSource.instance = new SongDataSource();
    }
    return SongDataSource.instance;
  }

  setResourceManager(mgr: resourceManager.ResourceManager): void {
    this.resMgr = mgr;
  }

  async scanSongs(): Promise<SongInfo[]> {
    if (this.scanned && this.songs.length > 0) {
      return this.songs;
    }
    this.songs = [];
    if (!this.resMgr) {
      hilog.error(DOMAIN, TAG, 'scanSongs: resMgr is null');
      return this.songs;
    }
    try {
      let fileList = await this.resMgr.getRawFileList('');
      for (let fileName of fileList) {
        let lower = fileName.toLowerCase();
        for (let ext of AUDIO_EXT) {
          if (lower.endsWith(ext)) {
            let name = fileName.substring(0, fileName.length - ext.length);
            this.songs.push(new SongInfo(name, fileName, 0));
            break;
          }
        }
      }
      hilog.info(DOMAIN, TAG, 'found %{public}d songs', this.songs.length);
      this.scanned = true;
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'scanSongs failed');
    }
    return this.songs;
  }

  /** 根据文件名查找歌曲 */
  findByFileUri(fileUri: string): SongInfo | null {
    for (let s of this.songs) {
      if (s.fileUri === fileUri) {
        return s;
      }
    }
    return null;
  }

  /** 根据名称搜索（模糊匹配） */
  search(keyword: string): SongInfo[] {
    if (!keyword || keyword.trim().length === 0) {
      return this.songs;
    }
    let kw = keyword.toLowerCase().trim();
    let result: SongInfo[] = [];
    for (let s of this.songs) {
      if (s.name.toLowerCase().indexOf(kw) >= 0) {
        result.push(s);
      }
    }
    return result;
  }

  /** 获取歌曲在全部列表中的索引 */
  getIndex(fileUri: string): number {
    for (let i = 0; i < this.songs.length; i++) {
      if (this.songs[i].fileUri === fileUri) {
        return i;
      }
    }
    return -1;
  }
}
