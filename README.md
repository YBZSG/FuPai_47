<a href="https://2026gamejam.osgame.org/"><img src="https://atompie.osgame.org/api/v1/promotions/9/revisions/14/image?file_id=2963" alt="2026 开源游戏开发大赛" width="100%" /></a>

# 符拍 · 守望

![Dora SSR 1.10.2](https://img.shields.io/badge/Dora%20SSR-1.10.2-526D82?style=for-the-badge)
![Godot 4.7](https://img.shields.io/badge/Godot-4.7-478CBF?style=for-the-badge)
[![原创代码 AGPL-3.0](https://img.shields.io/badge/License-AGPL--3.0-527A35?style=for-the-badge)](LICENSE)
[![原创资产 CC BY 4.0](https://img.shields.io/badge/Assets-CC%20BY%204.0-647B36?style=for-the-badge)](LICENSES/CC-BY-4.0.txt)

## 游戏介绍

《符拍》是一款以明代浙南沿海为背景的单人水墨节奏动作游戏。玩家从宁村的一堂拍子课出发，跟随戴斗笠的少年走过六章，在音乐中踏石、过桥、护粮与守舟。

本作以本届赛题「守·望」串起六段旅程。每章先听两小节，再跟着音乐和墨圈提示出刀、格挡或收刀。回到永昌水门时，开篇学过的拍子成为为乡邻护粮、守住归路的方法。

[![《符拍》桌面主菜单实机画面](.dora/banner.jpg)](.dora/banner.jpg)

| 剧情对白 · 桥头行 | 二维演奏 · 四拍连步 |
| --- | --- |
| [![少年与持杆人在桥头对话](docs/screenshots/bridge-dialogue.png)](docs/screenshots/bridge-dialogue.png) | [![少年在石桥上跟随墨圈提示出刀](docs/screenshots/bridge-2d.png)](docs/screenshots/bridge-2d.png) |
| **入溪转场 · 竹溪试锋** | **三维演奏 · 踏石过溪** |
| [![少年从二维岸边跑向三维溪谷](docs/screenshots/creek-transition.png)](docs/screenshots/creek-transition.png) | [![少年与隐士在溪中踏石对峙](docs/screenshots/creek-3d.png)](docs/screenshots/creek-3d.png) |

## 操作说明

1. **Windows 10/11 x64**。完整解压 `FuPai-0.5.5-Windows-x64.zip` 后双击 `符拍.exe`。在标题页选择「点击进入游戏」，首次游玩选「新游戏」。也可下载 GitHub 发行版的独立 EXE 直接运行。 [0.5.5 发行页](https://github.com/YBZSG/FuPai_47/releases/tag/v0.5.5)
2. **Godot 源码**。克隆时安装 Git LFS，并在项目目录执行 `git lfs pull`。用 Godot 4.7 打开根目录的 `project.godot`，等待资源导入完成，按 `F5` 运行。
3. **Dora SSR 源码**。Windows 可使用带 Godot 4.7.2 运行库的 Dora SSR 1.10.2 D3D12 版。将项目目录放进 Dora 工作区，用匹配的 Godot 4.7 编辑器在该目录完成资源导入，再在 Dora 桌面 Web IDE 选中项目目录并点击「运行」。根目录的 `init.lua` 通过 `GodotNode` 加载同目录的 `project.godot`。 [Dora SSR 安装指南](https://dora-ssr.net/zh-Hans/docs/tutorial/installation/) · [GodotNode 官方教程](https://dora-ssr.net/zh-Hans/docs/tutorial/Using%20Nodes/using-godot-node/)
4. **正常退出**。Windows 独立版回到主菜单点「退出游戏」。Godot 和 Dora 中可用各自工具栏的「停止」。

| 操作 | 键盘 | 鼠标或触屏 |
| --- | --- | --- |
| 菜单选项 | 方向键或 `WASD` 移动焦点，`Enter` 或空格确认 | 点击或轻触 |
| 推进对白 | `Enter` 或空格推进，`Esc` 或退格跳过 | 点击推进，在屏幕上选择相应的跳过选项 |
| 方向斩与踏步 | 按提示按方向键或 `WASD` | 按住鼠标左键向提示方向拖动，或沿方向滑动 |
| 长按与连斩 | 保持提示方向键完成长拍，按谱面提示逐拍出手 | 按提示长按、连续划动或点按 |
| 格挡 | 按住空格 | 按住左键或屏幕 |
| 手动释放斩意 | 在可用时按 `F` | 点击斩意符纸 |
| 暂停与返回 | `Esc` 或退格，按菜单选继续、重试或返回 | 点击「暂停」，按菜单选择 |

## 开源协议

| 范围 | 适用许可证 | 署名 |
| --- | --- | --- |
| 团队有权授权的项目原创代码，包括游戏脚本、原创着色器代码及启动入口 | [GNU AGPL-3.0](LICENSE)（SPDX 标识为 `AGPL-3.0-only`） | Copyright (c) 2026 FuPai contributors（《符拍》项目贡献者） |
| 团队有权授权的原创非代码资产，包括美术、关卡数据、剧情文本及七首团队自制配乐 | [CC BY 4.0](https://creativecommons.org/licenses/by/4.0/)（[许可全文](LICENSES/CC-BY-4.0.txt)） | 署名《符拍》项目贡献者，注明作品来源和许可链接。如有修改，请标明修改情况 |
| 第三方组件、素材和服务生成的合成音频 | 文件原有许可或相应服务条款 | 按下表所列来源保留声明 |

### 参赛版本的补充授权

自 2026 年 12 月 22 日起，《符拍》项目贡献者将本仓库中的原创代码按 [GNU Affero General Public License 第 3 版](LICENSE)（AGPL-3.0-only）授权。本授权明确涵盖 2026 开源游戏开发大赛锁定的评审提交 [`3f34f93eb9c0ef6f7492daa5552ce1ca1983101c`](https://atomgit.com/YBZSG/FuPai_47/commit/3f34f93eb9c0ef6f7492daa5552ce1ca1983101c) 中由团队享有授权权利的原创代码。此次补充授权仅更新许可及说明，保留原评审提交和游戏内容。

此前按 MIT 许可取得代码的使用者仍享有原许可授予的权利。[原 MIT 许可与版权声明](LICENSES/FuPai-MIT-2026.txt)留作历史记录。原创非代码资产和第三方内容分别按上表及下列声明处理。

## 第三方素材与组件

- **赛前已有内容**。本作围绕「守·望」立项。最早的可核实工程提交为 2026 年 11 月 24 日，队伍未申报赛题公布前的项目专用玩法、代码或自制素材。复用的外部引擎、字体和基础网格列于下表。 [早期工程提交](https://github.com/YBZSG/FuPai_47/commit/4b05084)
- **第三方素材比例**。按 `assets/` 内 435 个图像、音视频、字体和 GLB 文件计，即使把含队内原创模型的全部 80 个 GLB 与 3 个外部字体都按第三方算，文件数占比上限也约为 19.1%。引擎随附字体单列。七首现行章节与待机配乐由团队自制。 [主线录音与新谱](music_source/主线录音.md)

| 素材或组件 | 来源与作者 | 许可证或授权依据 | 用途 |
| --- | --- | --- | --- |
| shader-skills 着色器片段 | [gokayfem](https://github.com/gokayfem/shader-skills) | [MIT 许可与版权声明](scenes/gameplay/InkFields.gdshaderinc#L1-L22) | `InkFields.gdshaderinc` 中引用的水面波动、反射与吸收等着色器代码片段，保留原许可 |
| Godot Engine | [Godot Engine 及贡献者](https://github.com/godotengine/godot) | [MIT](LICENSES/Godot-LICENSE.txt) · [随附第三方声明](LICENSES/Godot-COPYRIGHT.txt) | 游戏逻辑、资源加载与独立版运行 |
| Dora SSR | [Dora SSR 及贡献者](https://github.com/IppClub/Dora-SSR) | [MIT](https://github.com/IppClub/Dora-SSR/blob/v1.10.2/LICENSE) | 通过 GodotNode 加载工程 |
| 马善政楷书 | [The MaShanZheng Project Authors](https://github.com/googlefonts/mashanzheng) | [SIL OFL 1.1](LICENSES/MaShanZheng-OFL-1.1.txt) | 标题与书法文字 |
| 霞鹜文楷 Lite · Regular | [LXGW](https://github.com/lxgw/LxgwWenKai-Lite) · [Klee](https://github.com/fontworks-fonts/Klee) | [SIL OFL 1.1](LICENSES/LXGWWenKaiLite-OFL-1.1.txt) | 正文、菜单与对白 |
| Noto Serif SC 符号子集 | [Adobe / 思源宋体](https://github.com/adobe-fonts/source-han-serif) | [SIL OFL 1.1](LICENSES/NotoSerifSC-Symbols-OFL-1.1.txt) | 补足书法字体的符号字形 |
| Godot 内置 Open Sans Semibold | [The Open Sans Project Authors](https://github.com/googlefonts/opensans) | [SIL OFL 1.1](LICENSES/Godot-OpenSans-OFL-1.1.txt) | 引擎默认主题的后备字体 |
| MPFB2 / MakeHuman 基础人体数据 | [MakeHuman Community](build/art-source/campaign/anatomy/SOURCE.md) | [CC0 1.0](LICENSES/MPFB2-CC0-1.0.md) | 部分角色的头部、手部及相关绑定权重，在 Blender 中按角色比例重塑 |

## AIGC 声明

| 工具或模型 | 使用范围 | 人工修改与核对 |
| --- | --- | --- |
| OpenAI Codex | 辅助编写 GDScript、谱面工具、导出流程和文档 | 按实机反馈修订玩法、键位、摄像机与资源路径，分章节验证 |
| OpenAI ImageGen | 角色原画、场景、道具、纹样和部分序列帧 | 挑选画面后分件，整理构图、轮廓、动作接触点，并在引擎内检查合成效果 |
| 腾讯混元 Hunyuan3D-2mv | 由三视图生成部分角色的三维基础网格 | 在 Blender 中清理网格、调整衣装与分指绑定，复核实际接触和姿势 |
| Qwen3-TTS-Flash、Microsoft Edge TTS | 部分角色对白与旁白配音 | 按角色试听选声，修正读音、停顿、语速和音量，再和对白演出复核 |
| YuE2 Studio | 早期配器、器乐生成与原型音乐 | 团队编写或修订乐谱，整理分轨并校对音画同步，相关记录保存在 `music_source/` |

## 开发记录与历史版本

0.5.5 重编六章谱面，修订判定提示、桥头街屋和角色站位，路径编排器可加载、试听和试玩六章。 [六章配乐与谱面](music_source/主线录音.md)

0.5.4 更新六章的原创录音与谱面，并将待机曲接入主菜单和加载页。手机首页以题字和转动的墨环居中，战败后可直接重试。网页发行包及解压后的文件总量均须小于 1,000,000,000 字节。

0.5.3 为第三章木寨普通刀兵加入独立的灰绿短褐二维挥刀动作。寨主仍穿赭色马甲。第四至六章修订了夜城店主的肖像，以及夜城店主、糕铺摊主和岸上乡亲的四句配音。

0.5.2 增加动态水墨开场。墨环在封面题字后旋转，两侧随机落墨。电脑端使用居中的竖排主菜单，手机端从底部进入新游戏或继续游戏，其余入口在右上角。选章页通过一笔墨痕呈现各卷场景，设置按演奏、画面和音频分组。待机、首页和关卡界面沿用对白的暖宣纸色，暂停菜单融入左侧山雾，首次通关时漆匣在场景里开盖显符。该版恢复二维主角原画分件，并精修对话立绘、剧情场景与短片。

0.5.0「守望」为两幕序章与六章主线配上逐句人声。对白动作由 Godot 逐张播放整身原画。男孩踮脚指船，挑担人躬身道谢，少年告辞时直接面向画外，迈步后收脚站稳。溪上隐士的束发圈、木簪和浅色交领也已接入第一关。[少年告辞实机](build/previews/少年告辞-直接反向实机.mp4) · [完整桥头对话](build/previews/桥上的粮担-完整演出.mp4)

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

[追舟原型分支](https://github.com/YBZSG/FuPai_47/tree/cde/boat-chase-source-20261205)保存未发行的隐藏关、谱面和编曲源文件。[第三章二维动作实录](build/评审/2026-12-05_木寨小兵二维/小兵二维挥刀-第三章实录.mp4)随主线保存。

## 项目内容

- `data/story`、`scenes/story` 与 `assets/audio/story` 包含两幕序章和六章的对白、演出逻辑及逐句配音。
- `data/charts`、`scripts/chart`、`scenes/editor` 与 `music_source` 包含谱面、路径编排器及音乐制作文件。
- `assets/art` 与 `assets/world` 包含角色立绘、场景画面与三维模型。字体和对应许可在 `assets/fonts`。
- `assets/art/story/portrait_animations` 包含对白的整身图集和可直接在 Godot 编辑的 `SpriteFrames`。打开对应 `.tres` 可逐格预览并调整每一格的停留时长。[对白序列帧](assets/art/story/portrait_animations)
- `build/art-source/story-motion` 包含动作原画、分层 PSD、早期 Cubism 动作稿与桥头 RAEA 工程。[少年和挑担人的分层原画](build/art-source/story-motion/live2d/characters/角色绑定.md) · [桥头过场的重渲染方式](build/art-source/story-motion/bridge-dialogue/README.md)
