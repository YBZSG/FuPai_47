# 短刀客衣料源文件

这是实际 Blender Cloth 求解的源文件。`guard.blend` 是衣装与守势入口；`right / left / up / down` 是四向挥刀，`air_` 前缀是腾空版本，`recoil / air_recoil` 是受击，`push` 是顶住对手，`retreat` 是后撤步。每个文件含衣片、固定边、身体碰撞体、来自游戏的关节关键帧和布料修改器。

七片衣料为内衫、双袖、左右分摆、两条头带。领襟、腰带、护臂、鞋和弯刀保留独立实体几何。游戏通过 `CampaignFigure.gdshader` 作三段明暗与墨边，并对刀客衣料单独调至灰墨色；Blender 预览的明暗和颜色不等于游戏最终画面。

重建顺序：

1. 在隔离 QA 工程运行 `qa_temp/KnifePoses.tscn`，唯一参数是本目录上一级 `knife_poses.json` 的绝对路径。它采样正式 `CampaignActor.enemy_pose()`，每组 240 帧、60 Hz，单次交锋在第 144 帧接触。
2. 从项目根分别运行 `build/art-source/campaign/bake_knife.ps1 first` 和 `second`。脚本在独立后台 Blender 中计算，不会打开或覆盖用户正在编辑的窗口。日志位于 `%TEMP%/fupai-knife-cloth/`。共十三组，包含新增的撤步腿部碰撞；两批都完成后再打包。
3. 运行 `python build/art-source/campaign/pack_cloth.py knife`。物理解算为 60 Hz；游戏缓存每隔一帧取样，运行时连续插值。原十二组共 720 帧，撤步取最后一个半秒周期的 15 帧，共 735 帧。
4. 在 QA 工程运行 `ImportCloth.tscn`，参数依次是 `cloth_knife_pack` 与正式项目 `assets/world/campaign/cloth_knife` 的绝对路径。复制 `cloth_knife/knife.glb` 至 `assets/world/campaign/knife.glb`，然后重新导入工程。
5. 运行 `qa_temp/KnifeMotion.tscn`、`KnifeFootwork.tscn`、`NightSpace.tscn` 和六关流程回归，并录制 `KnifeReview.tscn` 与 `review_night.ps1 footwork`。检查四向接触、连招换势、衣摆和手臂碰撞、飘带固定点、受击消散、落瓦和侧镜衔接。旧 `NightMotion.tscn` 只对应局部屋顶，不能用来证明当前整关空间。

动作、关节比例或碰撞体改变后必须重新采样和烘焙，不能沿用旧衣料缓存。两片分摆读取撤步的腿部碰撞缓存，上衣、双袖和头带保持对应刀势、格挡与受击缓存；这属于离线物理缓存混合，不是运行时完整布料求解。缓存采用所有刀客共享的资源；当前纹理展开约 135 MiB，手机性能和内存仍需专门实测。`.bin`、打包目录和 Blender 点缓存均为可重建中间文件，不纳入 Git；`.blend`、脚本、动作采样和游戏资源应一同保留。
