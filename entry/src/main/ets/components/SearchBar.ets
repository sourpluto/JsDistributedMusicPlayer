/*
 * 搜索栏组件 - 白底蓝系
 */

import { TEXT_ON_PRIMARY } from '../common/Theme';

@Component
export struct SearchBar {
  @Link searchText: string;
  @Prop placeholder: string = '搜索歌曲...';
  onSearch?: (keyword: string) => void;
  onClear?: () => void;

  build() {
    Row() {
      Text('🔍')
        .fontSize(14)
        .width(32)
        .textAlign(TextAlign.Center)

      TextInput({ text: this.searchText, placeholder: this.placeholder })
        .fontSize(14)
        .backgroundColor('transparent')
        .fontColor(TEXT_ON_PRIMARY)
        .placeholderColor('#AACCFFFF')
        .layoutWeight(1)
        .padding(0)
        .onChange((value: string) => {
          this.searchText = value;
          if (this.onSearch) {
            this.onSearch(value);
          }
        })
        .onSubmit((enterKey: EnterKeyType) => {
          if (this.onSearch) {
            this.onSearch(this.searchText);
          }
        })

      if (this.searchText.length > 0) {
        Text('✕')
          .fontSize(14)
          .fontColor('#AACCFFFF')
          .width(28)
          .textAlign(TextAlign.Center)
          .onClick(() => {
            this.searchText = '';
            if (this.onClear) {
              this.onClear();
            }
          })
      }
    }
    .width('100%')
    .height(36)
    .backgroundColor('#33FFFFFF')
    .borderRadius(18)
    .padding({ left: 12, right: 8 })
  }
}
