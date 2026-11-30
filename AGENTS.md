# 符拍项目入口

开工先读 `docx/agent.md`、`docx/documents/design/gameplay.md`、`docx/memory/index.md` 和对应任务卡，再核对代码。

> 开发需专注模块的低耦合度，注意功能的拆分而不是盲目的一坨直接端上来，同时优先参照已有成熟游戏的经验。

谱面文件 → ChartReader → ChartDocument → 音符渲染与判定。演出走独立时间轴，音符数量由谱面决定。
项目工作目录为此文件所在目录。用户已有改动必须保留。每轮更新同一任务卡，写清验证和待办。文档目录借鉴 AoiSky，玩法决定以符拍用户指令为准。
