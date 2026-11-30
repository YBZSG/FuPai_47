# 谱面协议与编谱

## 入口

Godot 4.7 打开根 project.godot，运行主菜单，进入「谱面编辑器」。也可以直接运行 scenes/editor/ChartEditor.tscn。编辑器默认读取第一章。文件路径支持 res://、user:// 和本地绝对路径。

点击空白放置音符，点击起点选择，拖动起点移拍。工具栏提供 1/1 到 1/16 拍吸附、缩放、方向和时值。复制会生成新 ID，并复制绑定。撤销与重做覆盖本次编辑。播放提供同步音频与红色播放头，定位时间以毫秒为单位。

乐句下拉框与 enemy_type、立绘路径输入框提供整句外观编辑。「应用整句敌人立绘」会替换该句单音符的外观覆盖，这一动作可以撤销。

下方属性区可编辑选中音符的 JSON，包括长按尾方向、连斩子拍和格挡弹列。第二页编辑 BPM、音频路径、偏移、乐句和路线。第三页编辑演出绑定、表演资源及事件。修改属性后按「应用属性」。完整校验在保存与游玩测试前执行。首次放进入行后，可以继续放退出行，配对完整后再保存。

「游玩测试」把当前内存谱写入 user://editor-preview.json 后进入正常 GameStage。按 Escape 返回编辑器，并恢复未保存草稿。测试游玩使用预览标记，不记录章节解锁和成绩。正式保存目标由上方路径决定，另存为支持选择文件。

## 模块

| 文件 | 责任 |
| --- | --- |
| scripts/chart/ChartNote.gd | 五类音符的纯数据字段 |
| scripts/chart/ChartDocument.gd | 谱面文档与乐句、单音符演出绑定查询 |
| scripts/chart/ChartReader.gd | JSON 解析、错误列表、版本迁移和校验 |
| scripts/chart/ChartWriter.gd | 同一协议序列化、校验与临时文件替换保存 |
| scripts/chart/NoteRuntime.gd | 每次游玩重新创建判定状态 |
| scripts/playback/ChartNoteRenderer.gd | 每个音符的独立实例、路线投影和提示更新 |
| scripts/playback/PerformanceTimeline.gd | 绝对曲时求演出段，支持倒退与跳转 |
| scripts/playback/PerformancePlayer.gd | 通用 3D 场景和动画播放器 |
| scenes/gameplay/JudgeEngine.gd | 既有玩家输入、判定和分数规则 |
| scenes/editor/ChartEditor.gd | 文档编辑、保存、预览 |
| scenes/editor/ChartTimeline.gd | 五种音符行及 3D 进入、退出两行 |

GameStage 负责组合模块与关卡流程。原水墨美术、地形和溪段专用动作继续使用现有适配器。ChartDocument.gameplay_data 是既有表现组件的兼容投影，序列化仍由纯 notes 和独立 performance 组成。

## 数据

format_version 为 2。顶层保存 song_id、bpm、audio_path、audio_offset_ms、phrases、speed_segments、route、stage_profile、notes 与 performance。谱面时间以毫秒计，音频时间为谱面时间加 audio_offset_ms。stage_profile 的 valley 启用第一章既有美术，其余使用 generic。路线只决定空间位置，音符数量来自 notes。

每个音符独立包含正整数 id、type、time_ms，以及对应类型的字段。方向为 up、down、left、right。

| 类型 | 字段与行为 |
| --- | --- |
| note | dir，方向斩击 |
| hold | dir、duration_ms，可选 end_note_dir，在尾部接尾斩 |
| parry | duration_ms，可选 volley_offsets_ms，逐发格挡 |
| slash | sub_hits，每项包含 offset_ms 与 dir，子拍依序独立判定 |
| frenzy | duration_ms、fever_max_taps，可选 roll_offsets_ms，限定时间连点 |

运行时 state、hold_touch_id、volley 判定状态等由 NoteRuntime 构建，每次重试隔离。敌人及其资源在 performance，修改外观不会更改音符判定类型。

performance.phrase_bindings 以乐句 id 为键，可设置 enemy_type 和 portrait_path。portrait_path 指向 Texture2D 立绘。performance.note_bindings 以音符 id 字符串为键，覆盖该乐句默认值。旧谱迁移时每个原 enemy_type 保留为单音符绑定。要改整句外观，先移除该句相应的单音符覆盖，或同时修改覆盖。音符没有绑定时使用 grunt。

## 3D 表演

performance.clips 以 clip_id 为键，每个条目指定 scene_path、adapter 和 segment。segment 是编谱者可读的段落名。通用 adapter 为 animation，指定 AnimationPlayer 节点路径 animation_player、动画名 animation、可选 offset_ms。

```json
{
  "clips": {
    "boss_intro": {
      "adapter": "animation",
      "scene_path": "res://演出/首领.tscn",
      "segment": "首领拔刀",
      "animation_player": "AnimationPlayer",
      "animation": "draw_sword",
      "offset_ms": 0
    }
  },
  "events": [
    {"time_ms": 16000, "type": "enter_3d", "clip_id": "boss_intro"},
    {"time_ms": 24000, "type": "exit_3d", "clip_id": "boss_intro"}
  ]
}
```

示例资源路径需替换为工程里实际存在的场景。场景根为 Node3D，需要 Camera3D 和指定的 AnimationPlayer。进入、退出两条事件引用同一 clip_id，使用半开区间，退出时间点立即退出。动画时间由曲时计算，暂停、练习回退后重建画面，不依赖按帧累加。通用 3D 使用独立视口绘制在音符层后方，音符层仍承担交互。

第一章的 creek adapter 复用 CreekSet 和现有动作，source_start_ms、source_end_ms 定义动作段，bank_end_ms 定义上岸衔接终点。进入和退出事件定义整个溪段可见区间。该适配器目前使用既有溪段石块与骨架布局，编辑它的空间路径仍需修改对应资源。通用动画可以引用不同场景。

## 参考依据

采用成熟编辑器中的节拍吸附、时间轴放置、对象属性和即时测试方法。引用描述用于实现工作流，当前界面采用本项目独立布局。

- osu! 官方 Compose 文档 https://osu.ppy.sh/wiki/en/Client/Beatmap_editor/Compose
- osu! 官方 Timing 文档 https://osu.ppy.sh/wiki/en/Client/Beatmap_editor/Timing

## 验证

Godot 4.7 运行 tests/ChartSystemTest.tscn，覆盖七份谱面读写往返、旧谱迁移、状态隔离、无效输入、编辑操作与正常 GameStage 的音符实例化及重试。返回值 0 且输出 CHART_TEST_FAILURES=0 表示断言通过。真实设备音频延迟与触屏手感需要实机验收。

## 行进路径与跟随镜头

2026-11-29 增加「路径编排」入口。进入后选择全曲或某个乐句查看主角行进线，点击「从当前路线生成控制点」启用独立路径。转换旧路线时按运行时采样，再在一个世界像素误差内简化。控制点使用世界坐标，Y 向下为正。支持向左、向右、上下移动、折返和曲线。

拖动控制点改变位置，双击线附近添加时间吸附的控制点。选中点后可在底栏精确修改毫秒时间和世界 X、Y，生成金色曲线手柄后可拖动调整弧度。起点和终点保留整曲时间覆盖，中间点可以删除。滚轮缩放、中键平移、适应视图、撤销和重做均可用。播放或定位时，金色主角标记和取景框沿路径移动。返回编谱后保存或游玩测试会使用同一份文档。

motion_path 是顶层可选数组，每项包含 time_ms、position，可选相对偏移 in 和 out。时间严格递增，起点为 0，终点为乐句总结束时间。世界坐标可在任意方向变化。两个端点均没有手柄时采用线性插值，否则使用三次贝塞尔曲线。

```json
"motion_path": [
  {"time_ms": 0, "position": [0, 750], "out": [150, -100]},
  {"time_ms": 8000, "position": [1200, 300], "in": [-150, 0]},
  {"time_ms": 16000, "position": [200, 300]}
]
```

模块边界如下。

| 模块 | 责任 |
| --- | --- |
| scripts/chart/ChartMotionPath.gd | 纯路径数据、校验、按时间采样、曲线自适应细分 |
| scripts/editor/RoutePreview.gd | 将既有地形生成线转换为编辑器控制点 |
| scenes/editor/RouteCanvas.gd | 路径绘制、点和手柄拖动、缩放与平移、取景预览 |
| scenes/editor/RouteEditor.gd | 路径编辑操作和属性，向主编辑器提交文档变化 |
| scripts/playback/PathCameraRig.gd | 根据路径采样接口计算前瞻取景与平滑跟随 |
| scenes/gameplay/RouteTerrain.gd | 适配现有地形，并提供游玩曲线和曲时距离映射 |

镜头根据当前和前方曲时的轨迹位置取景，转向、上坡、下坡和折返都会改变前瞻方向。前瞻距离受屏幕空间约束。平滑中心独立保存，震屏叠加到最终画面。练习回退和大幅跳转会重新定位中心。

运行 GameStage.tscn 时可在 RouteCameraRig 节点调节 lookahead_ms、follow_response、headroom_ratio。编辑器取景框采用该模块默认参数，显示 1920×1080 的构图范围。speed_segments 中既有 camera_anchor_x 作为前瞻空间比例的兼容输入。

行进路径和地形布局分别由 motion_path、route 保存。地形美术继续由 route 和场景资源配置。原溪段三维模型、石块和表演使用已有专用场景适配器，其空间布局需通过对应场景资源编辑。

运行 tests/MotionPathTest.tscn 可验证路径转换、任意方向、贝塞尔曲线、保存读取、点编辑与撤销、主角和音符位置、四向镜头前瞻与回退重定位。运行 tests/ChartSystemTest.tscn 回归既有谱面与演出链路。

## 判定点与音符轨道

2026-11-30 增加脸前判定点，按用户描述参考移动音符到达判定点时输入的节奏玩法。进入「谱面编辑器 → 路径编排」，拖动红色判定点调整位置，也可在底栏输入偏移 X、Y 后应用。复位恢复默认脸前位置。拖动支持撤销、重做、保存和游玩测试，旧谱使用默认值。

顶层 hit_point_offset 保存相对主角的世界坐标偏移，默认 [130,-130]。世界 Y 向下为正。行进线用于主角运动，蓝色音符轨道采用同一轨迹曲线并叠加该偏移。拖动判定点时整条音符轨道同步偏移，判定点始终随主角移动。运行时投影使用现有路径与三维合成适配器，并按主角当前渲染位置校正，以保持视觉接触。

音符圆心由各自的谱面时刻采样，主角到达该曲时时，音符中心与判定点中心重合。长按头尾、连斩每个子拍、格挡每发和连点谱点分别使用各自时刻。Perfect / Good 由现有音频时间窗判定。方向键或触屏滑动触发方向斩，按住处理长按和格挡，连点进入对应判定。

JudgementLayout 是编辑器和游戏共用的空间模型及偏移默认值来源。RhythmLane 是独立音符显示层，消费路径采样、判定运行状态和曲时。NoteObject 承担敌人与既有演出表现，JudgeEngine 承担输入和分数规则。判定点调整写入谱面文档，沿用原有历史栈与读写器。

运行 tests/JudgementPointTest.tscn 验证实际视窗拖动、存读、撤销重做、任意方向与三维合成中的重合、提前输入与 Perfect、长按尾端/弹列/连斩/连点谱点。tests/CaptureJudgement.tscn 可生成临时实机预览截图。
