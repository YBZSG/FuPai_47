# 毛笔刀痕 v1

用途：二维命中笔触与三维剑尖轨迹共用透明蒙版。

2026-11-27 使用内置 `image_gen` 生成，`transparent_background=true`。原始输出：`C:/Users/21293/.codex/generated_images/01a20847-accf-7372-a401-a45ce7a8cf9f/exec-12fe9f40-0479-4ef6-adba-8e290f66874a.png`。项目文件：`assets/art/campaign/combat_brush_v1.png`。2172×724，RGBA；背景 alpha 为 0，最大 alpha 为 255。源图保留不改，游戏仅取 alpha，颜色由命中种类决定。

生成规格（衔接记录中保留的提示词）：

> Production game VFX texture, one single horizontal Chinese calligraphy brush stroke on a truly transparent background. Wide 4:1 canvas. Monochrome opaque black ink only; RGB color will be ignored by the game which uses its alpha as a tintable mask. Small gathered starting tip at x=5%, broad pressure belly at x=35%-65%, long tapered release ending at x=95%. Center vertically, thickness about 55% of image height. Mostly straight for deformation along sword trajectory. 4–6 broad long dry-brush channels, readable solid major mass, organic bristles, low noise. No grain blanket, detached splatter, repeated strokes, text, glow, paper, weapon or shadow.

验收：按浅纸底检查透明通道，笔身是连续大形，内部有疏朗的飞白，不含均匀颗粒。实际输出为 3:1；UV 截取空白边距后映射到挥刀曲面。参考《忍者必须死3》官方预告 22.45–25.20 秒的轨迹汇聚与重击展开，不复制其粒子密度。
