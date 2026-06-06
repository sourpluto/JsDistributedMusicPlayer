/*
 * 歌曲条目组件：显示歌名、红心按钮
 * 用在歌单详情页、搜索结果列表中
 */

import { SongInfo } from '../model/SongDataSource';
import { TEXT_PRIMARY, TEXT_SECONDARY, TEXT_HINT, PRIMARY_BLUE, COLOR_HEART, COLOR_DANGER } from '../common/Theme';

@Component
export struct SongItem {
  @Prop song: SongInfo;
  @Prop isHearted: boolean = false;
  @Prop showHeart: boolean = true;
  @Prop showRemove: boolean = false;
  @Prop isPlaying: boolean = false;
  @Prop requireLogin: boolean = false;
  onHeartToggle?: () => void;
  /** 红心状态改变后回调，用于通知父页面刷新歌单列表 */
  onFavoriteChanged?: () => void;
  onRemove?: () => void;
  onItemClick?: () => void;

  build() {
    Row() {
      Text(this.song.name)
        .fontSize(14)
        .fontColor(this.isPlaying ? PRIMARY_BLUE : TEXT_PRIMARY)
        .fontWeight(this.isPlaying ? FontWeight.Bold : FontWeight.Normal)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .layoutWeight(1)

      if (this.showHeart) {
        Text(this.isHearted ? '♥' : '♡')
          .fontSize(18)
          .fontColor(this.isHearted ? COLOR_HEART : TEXT_HINT)
          .width(32)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            if (this.onHeartToggle) {
              this.onHeartToggle();
            }
            if (this.onFavoriteChanged) {
              this.onFavoriteChanged();
            }
          })
      }

      if (this.showRemove) {
        Text('✕')
          .fontSize(16)
          .fontColor(COLOR_DANGER)
          .width(32)
          .textAlign(TextAlign.Center)
          .margin({ left: 4 })
          .onClick(() => {
            if (this.onRemove) {
              this.onRemove();
            }
          })
      }
    }
    .width('100%')
    .height(46)
    .padding({ left: 16, right: 16 })
    .onClick(() => {
      if (this.onItemClick) {
        this.onItemClick();
      }
    })
  }
}
