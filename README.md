# 符拍 · 守望

《符拍》是一款以明代浙南沿海为背景的水墨节奏动作游戏。玩家从宁村的一堂拍子课出发，跟随戴斗笠的少年走过六章，在音乐中踏石、过桥、护粮与守舟。

0.5.0「守望」为两幕序章与六章主线配上逐句人声。对白动作由 Godot 逐张播放整身原画。男孩踮脚指船，挑担人躬身道谢，少年告辞时直接面向画外，迈步后收脚站稳。溪上隐士的束发圈、木簪和浅色交领也已接入第一关。[少年告辞实机](build/previews/少年告辞-直接反向实机.mp4) · [完整桥头对话](build/previews/桥上的粮担-完整演出.mp4) · [溪上隐士近景](build/previews/02溪上隐士-束发圈与交领实机.jpg)

主线六章现使用《竹溪试锋》至《江上留一》的六份 MP3 录音。每章先听两小节，再跟拍，并在后面的乐句复习前章节奏。路径编排器、屏幕拍点和判定共用录音的小节标记。《待机界面》在主页和待机画面连续循环，校准时只播放木鱼声。[新谱与音乐对应表](music_source/主线录音.md)

## 下载与游玩

Windows x64 版解压后运行 `符拍.exe`。Android 版安装 APK 后横屏游玩。首次进入可从「新游戏」开始，已推进的章节可在选关页重温剧情。[下载正式版与完整源码包](https://github.com/YBZSG/FuPai_47/releases/latest)

## 运行源码

发行页的 `FuPai-0.5.0-Godot-source.zip` 包含完整可玩的 Godot 工程、实模、配音和剧情动画制作文件。解压后，用 Godot 4.7 打开 `project.godot`，待首次导入完成后按 F5 从主菜单开始。需要修改三维原模或查阅制作参考时，将 `FuPai-0.5.0-Art-source.zip` 解压到同一目录。两个包合在一起对应版本标签下的全部文件。

从 Git 克隆时，先安装 Git LFS，再获取该版本使用的大文件。

```sh
git lfs install
git clone https://github.com/YBZSG/FuPai_47.git
cd FuPai_47
git lfs pull
```

## 项目内容

- `data/story`、`scenes/story` 与 `assets/audio/story` 包含两幕序章和六章的对白、演出逻辑及逐句配音。
- `data/charts`、`scripts/chart`、`scenes/editor` 与 `music_source` 包含谱面、路径编排器及音乐制作文件。
- `assets/art` 与 `assets/world` 包含角色立绘、场景画面与三维模型。字体和对应许可在 `assets/fonts`。
- `assets/art/story/portrait_animations` 包含对白的整身图集和可直接在 Godot 编辑的 `SpriteFrames`。打开对应 `.tres` 可逐格预览并调整每一格的停留时长。[对白序列帧](assets/art/story/portrait_animations)
- `build/art-source/story-motion` 包含动作原画、分层 PSD、早期 Cubism 动作稿与桥头 RAEA 工程。[少年和挑担人的分层原画](build/art-source/story-motion/live2d/characters/角色绑定.md) · [桥头过场的重渲染方式](build/art-source/story-motion/bridge-dialogue/README.md)
