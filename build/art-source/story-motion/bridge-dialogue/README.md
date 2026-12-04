# 桥上的粮担

游戏在五句对话中使用 Godot 的整身序列帧。空桥底画位于 `assets/art/story/bridge_film/bridge_stage.png`。首句带一个 14 帧、24 fps 的 RAEA 仓印特写。少年开始扶袋时特写收起，玩家提前翻页也会立即回到双人舞台。其余四句直接显示说话者与听者。

`grain_insert.tsx` 控制仓印特写的取景和保持时间。用 `./render_insert.ps1` 重建 `assets/art/story/bridge_film/grain_insert.ogv`。原画 `assets/grain-detail.png` 以游戏中少年手里的粮袋为参考，由内置 ImageGen 生成。画面取束口麻袋、圆墨仓印、木桥和水面，人物单独在 Godot 中显示。空桥由同一工具以原桥头画为参照，移去了中景挑担人和他们的担子。

第三句起少年腾手询问，`grain_prop.py` 从第一格扶袋原画拆出的同一袋米落在原位桥板上。当前的 `build/previews/桥上的粮担-完整演出.mp4` 来自 Godot Movie Maker。`qa_temp/BridgeStoryPlayback.tscn` 在独立测试存档打开实际桥头关卡，按五句配音结束依次翻页。

## 早期完整影片制作源

下列五镜是此前的线性影片版本。分享影片共 1,856 帧，在 RAEA 0.1.12 中以 1280 × 720、48 fps 渲染。每段附带实际 Theora 解码的末帧。

| 剧情台词 | 分享影片起始帧（从 0 计） | 游戏段帧数 |
| --- | ---: | ---: |
| 少年扶袋、看仓印 | 40 | 404 |
| 挑担人道谢、说明去处 | 444 | 406 |
| 少年追问损失 | 850 | 142 |
| 挑担人指向西山 | 992 | 294 |
| 少年发现脚印、转身上路 | 1286 | 570 |

两幅环境画以本版游戏的桥头机位为参考重绘。前景人物取自五张各含 113 幅整身画格的图集。备料时按支撑脚的鞋底对齐桥面，袋子落地后使用第一幅提袋原画里的同一件道具。

提袋、俯身、指路和离场的节奏由 `../live2d/bridge-dialogue.motion3.json` 驱动，经 Live2D 官方 Cubism Framework 采样。影片末句起算 9.47 秒，少年说到「我去追回来」时抬头，转出背影，向画面左侧的山路迈步。11.27 秒后保持落脚姿势。旧影片的鞋底、支撑脚与髋部数据在 `../portrait-sources/traveler_turn_registration.json`。镜头在 `picture.tsx`，配音起点及分句在 `timing.json`。分享版的江水、衣料、桥板和步声均取自游戏内音效。

### 重渲染早期影片

本机需要 RAEA、Python、Pillow，以及提供 FFprobe 和 libtheora 的 FFmpeg。从本目录运行下列命令。也可通过 `-Raea`、`-Theora` 指定可执行文件。

```powershell
.\render.ps1 -Work "$env:TEMP\fupai-bridge-film"
```

分享版写入 `build/previews/桥上的粮担-旧版RAEA分镜.mp4`。早期五镜的 Theora 和末帧写入 `assets/art/story/bridge_film/line_01` 至 `line_05`。工作目录保留有字幕、无字幕两次 RAEA 输出及独立立体声混音。
