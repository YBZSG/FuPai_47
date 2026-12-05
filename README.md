# 符拍 · 守望

![《符拍》游戏封面](assets/art/menu_cover.jpg)

《符拍》是一款以明代浙南沿海为背景的水墨节奏动作游戏。玩家从宁村的一堂拍子课出发，跟随戴斗笠的少年走过六章，在音乐中踏石、过桥、护粮与守舟。

0.5.4 更新六章的原创录音与谱面，并将待机曲接入主菜单和加载页。手机首页以题字和转动的墨环居中，战败后可直接重试。网页发行包及解压后的文件总量均须小于 1,000,000,000 字节。

0.5.3 为第三章木寨普通刀兵加入独立的灰绿短褐二维挥刀动作。寨主仍穿赭色马甲。第四至六章修订了夜城店主的肖像，以及夜城店主、糕铺摊主和岸上乡亲的四句配音。

0.5.2 增加动态水墨开场。墨环在封面题字后旋转，两侧随机落墨。电脑端使用居中的竖排主菜单，手机端从底部进入新游戏或继续游戏，其余入口在右上角。选章页通过一笔墨痕呈现各卷场景，设置按演奏、画面和音频分组。待机、首页和关卡界面沿用对白的暖宣纸色，暂停菜单融入左侧山雾，首次通关时漆匣在场景里开盖显符。该版恢复二维主角原画分件，并精修对话立绘、剧情场景与短片。

0.5.0「守望」为两幕序章与六章主线配上逐句人声。对白动作由 Godot 逐张播放整身原画。男孩踮脚指船，挑担人躬身道谢，少年告辞时直接面向画外，迈步后收脚站稳。溪上隐士的束发圈、木簪和浅色交领也已接入第一关。[少年告辞实机](build/previews/少年告辞-直接反向实机.mp4) · [完整桥头对话](build/previews/桥上的粮担-完整演出.mp4) · [溪上隐士近景](build/previews/02溪上隐士-束发圈与交领实机.jpg)

0.5.1 修订了《山径练拍》中原二维刀客的站姿、出刀和接叶动作。少年与人告辞时，等本句配音结束再迈步离场。成年少年和溪上隐士的剧情立绘也已更新。

主线六章现使用《竹溪试锋》至《江上留一》的六份 MP3 录音。每章先听两小节，再跟拍，并在后面的乐句复习前章节奏。路径编排器、屏幕拍点和判定共用录音的小节标记。《待机界面》在主页和待机画面连续循环，校准时只播放木鱼声。[新谱与音乐对应表](music_source/主线录音.md)

## 下载与游玩

Windows x64 版解压后运行 `符拍.exe`。Android 版安装 APK 后横屏游玩。首次进入可从「新游戏」开始，已推进的章节可在选关页重温剧情。[下载正式版与完整源码包](https://github.com/YBZSG/FuPai_47/releases/latest)

H5 版解压后，将整个目录通过 HTTP 或 HTTPS 提供，打开 `index.html` 游玩。用 Godot 4.7 和对应的 Web 导出模板重建时，运行 `python tools/export_web.py FuPai-0.5.4-H5.zip --godot <Godot路径>`。脚本单独生成 Web 贴图，并检查网页文件总大小和 ZIP 是否低于 1 GB。

## 运行源码

发行页的 `FuPai-0.5.4-Godot-source.zip` 包含可玩的 Godot 工程、实模、配音与剧情资源。解压后，用 Godot 4.7 打开 `project.godot`，待首次导入完成后按 F5 进入开场。需要修改三维原模或查阅制作参考时，将 `FuPai-0.5.4-Art-source.zip` 解压到同一目录。两个包合在一起对应版本标签下的全部文件。

从 Git 克隆时，先安装 Git LFS，再获取该版本使用的大文件。

```sh
git lfs install
git clone https://github.com/YBZSG/FuPai_47.git
cd FuPai_47
git lfs pull
```

## 恢复制作材料

[0.5.3 下载页](https://github.com/YBZSG/FuPai_47/releases/tag/v0.5.3)提供 Windows、Android、H5 和对应的 Godot 工程、美术源文件。恢复工程时，把 Godot-source 和 Art-source 解压到同一目录，再用 Godot 4.7 打开 `project.godot`。

0.5.3 的原始角色交付包、补充的 Blender 分件与贴图、预告工程和制作参考分别保存在 0.5.3 下载页的 Artist-deliveries、Modeling-sources 和 Promo-and-reference 附件里。每份附有逐文件 SHA-256 清单。

[早期试玩包与实机录像](https://github.com/YBZSG/FuPai_47/releases/tag/archive-early-builds-20261205)保留了 0.4.4 及以前的独有产物。旧角色制作变体和检查工程的差异可从[历史制作分支](https://github.com/YBZSG/FuPai_47/tree/cde/legacy-authoring-sources-20261205)恢复。原始[《竹影试招》原型](https://github.com/YBZSG/FuPai_47/tree/cde/original-paper-prototype-0.1.0)单独保存。

同一历史下载页的 `FuPai-Workspace-Character-authoring.zip` 收录角色制作文件，`FuPai-Workspace-Development-references.zip` 收录制作参考，`FuPai-Workspace-Review-recordings.zip` 收录验收录像。按 ZIP 内的原相对路径取回所需文件，可用包内的 `SHA256.json` 校验。

0.5.4 发布后的[工作区迁移与界面验收记录](build/手机界面验收-20261206/迁移记录.md)保留了桌面包在两种手机横屏比例下的画面和败退后重试的复测结果。

[追舟原型分支](https://github.com/YBZSG/FuPai_47/tree/cde/boat-chase-source-20261205)保存未发行的隐藏关、谱面和编曲源文件。[第三章二维动作实录](build/评审/2026-12-05_木寨小兵二维/小兵二维挥刀-第三章实录.mp4)与[原画对照](build/评审/2026-12-05_木寨小兵二维/小兵原画与关卡对照.jpg)随主线保存。

## 项目内容

- `data/story`、`scenes/story` 与 `assets/audio/story` 包含两幕序章和六章的对白、演出逻辑及逐句配音。
- `data/charts`、`scripts/chart`、`scenes/editor` 与 `music_source` 包含谱面、路径编排器及音乐制作文件。
- `assets/art` 与 `assets/world` 包含角色立绘、场景画面与三维模型。字体和对应许可在 `assets/fonts`。
- `assets/art/story/portrait_animations` 包含对白的整身图集和可直接在 Godot 编辑的 `SpriteFrames`。打开对应 `.tres` 可逐格预览并调整每一格的停留时长。[对白序列帧](assets/art/story/portrait_animations)
- `build/art-source/story-motion` 包含动作原画、分层 PSD、早期 Cubism 动作稿与桥头 RAEA 工程。[少年和挑担人的分层原画](build/art-source/story-motion/live2d/characters/角色绑定.md) · [桥头过场的重渲染方式](build/art-source/story-motion/bridge-dialogue/README.md)
