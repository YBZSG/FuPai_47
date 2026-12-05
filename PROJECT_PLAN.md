# 《符拍》研发目标与任务

**2026 年 12 月 3 日 · 溪战广袖与水门二维骑兵**

- 隐士的肩、肘和腕分别驱动实体手臂与内衫。外袍从腋下到袖口渐宽。第 53、57、61 秒的三次刀扇交锋和第 61.30 秒用户同镜头作为复查位置。[溪战同帧对照](build/previews/第一关-隐士袖型与用户截图对照.jpg)
- 第五、六关的二维骑兵以主角实际跑姿的墨色和笔触绘制。用四蹄换步、收刀过缰、上挑和进出纵深的实机画面检查分层。换画后以蹄线、胸甲和刀的位置复查转场。[昼夜同屏对照](build/previews/二维骑兵-与主角同屏对照.jpg) · [水墨母稿](build/art-source/campaign/角色定稿/水门骑兵-水墨侧绘.png)

**六关共用分件主角，2026 年 11 月 30 日。** 第一关溪战、后五关的三维段和无尽模式现已使用同一套 17 件主角模型。验收覆盖纸面转入三维、木台起落、夜城交刀、登船接手与末章牵孩子。两种平台的导出资源包均已逐关加载核对。[六关实机节选](build/previews/六关新版主角实录.mp4) · [后五关同帧对照](build/previews/后五关主角同帧对照.jpg)

**多人协作 · 模块低耦合**

- 写谱器和游戏通过谱面文件交换数据。编辑器导出的谱面应能由游戏独立加载，编辑器布局可以单独调整。
- 输入层把按键和手势转换成带曲时的动作，判定层按谱点计分。对同一个向上单音符，在同一时刻按 W、按 ↑ 或向上滑动，应得到相同判定。
- 路径按曲时提供位置，镜头取样后决定取景。调整跟拍角度后，用同一组输入回放同一份谱，逐音符的命中时刻和判定结果应一致。[写谱与运镜分支的架构约定](https://github.com/YBZSG/FuPai_47/blob/5e76a878e9af44632eafaa276ba489676791cb47/docx/memory/knowledge/K001-chart-architecture.md)

**2026-11-30 混元角色建模与关卡验收。** 本机使用腾讯 Hunyuan3D-2mv 标准版和正、侧、背三视图生成主角、隐士与骑将，保留原始网格和 Blender 分指绑定文件。游戏版已接入关卡。刀、扇、握缰和双脚蹬的接触均已按实际网格复核。当轮以新骑将烘焙了 270 帧侧视动作，桥头最后一击后镜头转向三名挑担人。六章已分别录到结算，实机动作、原始参考与仍可见的造型差距见验收记录。[模型与三视图](build/art-source/hunyuan/验收.md) · [三角色转台](build/art-source/hunyuan/review/混元三角色转台.mp4) · [六章实录节选](build/art-source/hunyuan/review/六章实录节选.mp4)

**0.4.2 · 过桥、骑战与无尽。** 各章按实际桥头和桥尾切换镜头，木栅首跳保留二维，后续木台跳跃进入三维。昼夜水门沿用同一组河阶和房屋地基，夜战骑将从后半场迎战到终击落马。六关均在起乐前预绘三维，Windows 1280×720 窗口按实际尺寸绘制。无尽采用六章十二段原曲，每轮重新排列章节并轮换乐段。[实录、逐关帧时间和安装包验收](build/评审/0.4.2_桥段骑战与无尽/验收.md)

**2026-11-28 五关重制试玩 0.4.0。** 桥头、木寨、夜城和昼夜两场水门战已经录至结算。主角收小了跑步前倾和溪战后仰，格挡、推敌、连斩沿用正在承重的脚。五关侧视使用四类敌人的动作原画，切入斜视时沿用同一落脚点。第五关先从桥栏开口踏上木台，再落到下层踏板，侧身握住船工伸出的手。第六关保留同一处水门，将追骑、第四拍落马和等孩子收在同一个镜头段落。[逐关同拍图、录像时间与发行包核验](build/评审/2026-11-28_五关发行/五关验收.md)

**2026-11-28 第一关溪战与落枝。** 已在 Windows 试玩中接入三次刀扇交锋的连续收势、主角起跳和落枝的承重动作，以及隐士的撤步和袍摆。65–70 秒隐士退行速度从 23–747 收至 357–413 逻辑像素/秒。按每秒 120 次采样复验了袍脚反折，另将月牙提示让开两人身形，竹叶仍飞向持刀手。25 秒连续实机包含三维溪战、切回侧视、上岸与首个树冠。[原速实录](build/previews/第一关-溪战到落枝-原速.mp4) · [同拍验收与发行包检查](build/评审/2026-11-28_第一关衣料与穿模/竹溪身法验收.md)

**执行分工更新（2026-11-27）：** 用户已明确取消子代理分工，改由主智能体直接继续全部任务。原人物与环境子代理已中止；已保存的候选继续使用，不再把后续建模委派给它们。最新腕部候选在 `astra/geometry/main_wrist/`：护腕内壁改为沿真实前臂截面贴合，删除完全遮住的皮肤；原 7 处近共面与 75 处背对贴面已在专项检查中消除。掌侧、侧面已复看，肩缝与整身动态仍待处理；不代表人物整体通过。

**2026-11-27 最新纠正：** 自然站姿不能塌肩。用户否决新灰模的肩峰支撑、球状握刀手和扁片状刀鞘；Astra 需按原画重建肩颈胸廓至袖窿的连续结构，做出掌背、拇指包握、四指节和腕骨，刀鞘具备匹配刀身的扁椭圆截面、鞘口、包边及腰侧悬挂。先交肩颈与手部近景、刀鞘正侧背面对照，不把全身远景当作这些问题已修复。

**2026-11-27 溪谷清晰度与细节：** 已去除第一关三维画面 1440 像素宽的放大限制，改为跟随实际渲染尺寸、4 倍多重采样和半尺寸倒影；减少近景叠雾并增强真实衣褶的明暗。1920×1080 同机位实录已检查，袖部形体和反冲时前袍大黑面仍不合格。溪岸新增岩层、根系、石缝植物和亭子榫架的首轮实机找茬发现叠片过整齐及疑似悬石，已退回环境 Astra 修接地关系，尚未艺术通过。独立 QA 的隐士接缝候选 19 项物理、188 项流程回归通过；这些不能代替模型和场景验收。

**本轮运行时修正（2026-11-27）：** 隐士新增静候背手托扇的腕点解算，并修正蓄力转出招中途错误回背手造成的跳动；187 项无头回归通过。拖地衣片已新增实际溪石/岸石三角网格碰撞，18 项布料验证通过，包含越过有限平台边缘后继续下垂。新灰模尚未完成艺术评审及整套动态验收，这些结果不能当作新模型通过。上岸已补齐 64–66 秒岸上行进、66–68 秒起跳与落枝，并提前岸地显现以免脚下半透明。

**最新形体否决（2026-11-27）：** 用户明确指出灰模肩袖像堆叠轮胎、整体体型气质不符，隐士侧面头部失去人的结构。先重建肩颈胸腰比例与自然人类头骨、下颌、颈项；肩袖禁止周期环状鼓包，发型必须服从颅骨而非碎块壳体。黑脸仅是水墨表现。Astra 先交头颈正侧面、肩腰局部与全身同姿灰模对照，再做衣褶、上色和动态接入；`geometry/clay-review.jpg` 首轮明确不通过。

**最新否决与当前必做项（2026-11-27）：** 用户对照衣装参考指出人物仍有巨大差距，明确要求褶皱来自真实建模。`astra/reference_cut/layered` 及此前衣装版全部仅作不合格对照。GPT-6.2 Astra 继续独占模型造型工作：先以无贴图中性灰模检查身形、落肩交襟、缠绕腰封、三级真实衣褶、束裤和及地长袍，再进入水墨上色；不能用贴图深浅冒充布料体积。用户另指出出溪后直接出现在树上不合理，必须补齐上岸落地、岸边行进、起跳与落枝连续过程，音乐拍点保持。

**布料事实与补做（2026-11-27）：** 旧版仅在 Blender 做 11 帧静态松弛并烘焙形状，游戏中的 HemLag/GravityFold 与关节甩摆不是真实动态布料。现已新接入 `CreekCloth.gd` 实时粒子约束、身体胶囊碰撞、肩肘腕多关节固定点及高模 UV2 位移映射。16 项物理行为验证通过，包含 30/60/120 Hz、停身续摆、暂停与跳转；当前代理版非录屏实测约 99.85 fps（1280×720 Forward+）。这些只证明物理机制已运行，衣片穿插、接缝和参考还原仍须随新几何逐轮实机验收。

**最新评审结论与分工（2026-11-27）：现版溪战人物被用户否决，原因是太丑、太粗糙，必须重新建模。后续所有建模任务指定由 GPT-6.2 Astra 子代理负责。** 先彻底重建第一关主角与隐士的形体、衣装和细节，三维不受二维比例限制，只保留衣着与身份。主代理负责游戏接入、动作驱动与严格实机评审；技术回归通过不能抵消艺术不合格。上一轮 `2026-11-27_身形重制` 仅作为被否决版本的对照证据，不能称为通过的美术成品。

**建模技能（2026-11-27）：** 用户要求直接从 GitHub 搜索，先停建模、安装后再继续。已按此顺序暂停并恢复 Astra。选装 `arjun988/blender-skills` 的角色/建模/布料/评审流程及 `EL4CTEO/blender-skills` 的核心/雕刻/服装/绑定/拓扑/三渲二/模拟/烘焙/导出/资产检查，共 14 项；源 revision、配套引用与验证见 `build/评审/2026-11-27_建模技能安装/`。Astra 已被要求先读技能再重做落肩斜裁、随肘腕变形的袖片、腰封与裙裾结构，保持独立后台 Blender 和现有刀扇关节接口。

**当前优先目标：先把第一关做成比赛展示版本，再继续后五关。** 保留第一关由二维跑关转入纵深溪谷、与隐士正面交锋的核心记忆点；三维转场用于 Boss 战的节奏升级。当前优先打磨入溪镜头、三次出招与反击、刀扇真实接触、命中顿挫与墨痕、人物衣装和回岸连续性。三维人物允许独立重新设计比例、剪裁和细节，只需保留斗笠、红巾、灰衣、黑脸和佩刀等身份线索；不再以逐像素贴合二维造型限制建模。第一关模型仍有橡皮泥感，肩袖、腰胯、衣摆、握刀和重心必须在近景连续画面中返工验收。后五关保留已完成修复，暂缓扩展。六关统一水墨三渲二仍是后续目标，不能把本轮局部进展称为全作完成。

**比赛版本逐步验收：** ①入溪前后构图与脚点连续，镜头转动揭示前景岩石、中景双方与远景溪谷；②三次交锋各有预备、接触、反冲、回势，按音乐时点响应真实输入；③短促顿挫只作用表现，音频时钟和判定不停；④近景检验衣料厚薄、袖口、手部、刀扇距离和落脚；⑤完整两分钟实际流程、输入失误与重试、连续有声视频、同条件前后帧。每轮对照原画和参考找茬，保留未通过项。

**2026-11-27 身形重制：** 按用户新要求，主角与隐士改为约 6.8 头身的修长比例；保持斗笠、红巾、灰衣、黑脸、佩刀，三维衣装独立裁剪。已重做收腰交襟、薄袖口、开衩分摆、贴腿裤与绑腿；腿骨从 0.43/0.40 米改为 0.49/0.455 米，落脚按模型实际骨长解算。修正命中时只转刀身、手腕不随动的问题。每次看三面图及交锋特写均对照主角原画，发现并继续修正袖顶直筒、腰线浮片和窄画幅第三击靠边；最终实机视频与验收记录归档至 `build/评审/2026-11-27_身形重制/`。本轮仍不代表第一关整体艺术验收完成，下一轮重点是三次不同刀势、连续肩胯发力与衣摆延迟。

**最新镜头要求：三维不能继续主要做成横向卷动。路线应实际弯入纵深，让桥、院落和屋顶在前进方向上展开；以斜后、斜前跟拍和交锋转镜呈现速度与空间。侧视只在必要的动作展示或过渡中使用，不能作为整关默认镜头。四向输入提示维持屏幕方向，运镜服从音乐与判读。**

**建模与贴图质量要求：几何要能交代瓦垄、木石倒角、衣料厚薄与受力褶皱；材质使用有方向的宽笔触、克制磨损和清楚的墨色明暗。不得用满屏细噪点替代细节，也不能用提高贴图分辨率掩盖造型不足。人物与建筑必须在实际游戏机位、连续动作和光影中对照参考验收。**

**2026-11-27 最新画风要求：形成《符拍》自有的“晴墨”视觉语言（工作名）。** 淡墨云层、浅金日光、冷墨阴影、远山留白与手绘交锋共用同一套明暗和笔触；太阳与实际投影、体积雾散射方向一致。不得用全屏灰雾代替纵深，也不得用大量后处理掩盖人物和建筑造型。桌面使用 Forward+，六关已有三维段落共用云光、局部体积雾和接触遮蔽，日夜使用各自色调；移动端仍为 Mobile，原生体积雾不适用，需要单独验收。

本轮第三关：整关山路与木栈台已接成弯曲三维空间；新建完整木屋、木栅、岗台、粮袋线索、山体及树根，保存独立 Blender 源文件。寨主重做黑袖、交襟、分摆、弯刀，增加延迟落刀的四向手部轨迹。当前正在执行实机视频与整关回归，不能以空间检查通过代替艺术通过。路线的 80 秒机位锚点突跳、寨门遮头、末端缺支撑和低角度阴影条纹已经定位修正。完整目标仍在进行中。

**2026-11-27 用户已批准组合路线：水墨淡彩场景 + 动画式人物明暗 + 有粗细变化的墨线 + 手绘战斗特效。** 保留真实三维纵深；场景笔触固定在物体上，人物和判定保持清楚轮廓。避免满屏颗粒、塑料高光、统一粗黑框和与音乐无关的常驻爆点。

2026-11-27 最新检查点：上述组合已接入桥头实机及共用人物、刀痕材质。新增深度轮廓与抗锯齿、两档人物墨色、真实透明毛笔刀痕；单击短收锋，连斩末击才扩展笔势。找茬发现山墙和瓦面朝内，修正 Blender 面朝向后重建；同帧山墙明暗断层消除。最终桥头 42 项、夜城共享材质 40 项检查通过，组合版六关回归 200 项通过；正式工程导入无错误。119.367 秒连续有声视频、21.35 秒摘录、前后图与范围说明见 [水墨动画组合验收](build/评审/2026-11-27_水墨动画组合/验收记录.md)。人物袖口硬块、近景衣料亮边、大片岸地的疏密组织和个别长帧仍需继续打磨；六关整体艺术目标未完成，未发行。

2026-11-27 桥头最新检查点：投手与长杆新增 8 组 Blender 衣料缓存，桥面接到粮栈，三维片段延至 39.9 秒。找茬定位并修复蹲姿大腿挤卷衣摆、头带自碰撞碎块、抬杆握点偏离，以及命中后投手与主角贴合。最新 6 项动作专项、13 个投手退场遭遇、24 项空间检查与六关 Vulkan 198 项通过；正式工程最终导入无错误。12 秒人物片、24.783 秒连续有声摘录和证据见 [桥头三渲二验收](build/评审/2026-11-27_桥头敌人三渲二/验收记录.md)。袖子和裤腿硬块感、村落层次、39.9 秒切回旧二维背景仍不合格。下一步优先统一完整桥头路线与背景，再推进寨主等角色；六关整体目标未完成，未发行。

2026-11-27 此前空间检查点：夜城改为保持人物大小的轻透视镜头，回廊可同时看见近柱、庭院与远处建筑；新增露天月庭、池岸、对岸亭和真实圆窗，缩小屏风。找茬修复了相机背后的山体遮住全屏、连续灰地板盖住瓦顶、近柱被斜裁成尖楔，以及收刀后敌人与主角重叠。夜景毛笔判定改用暖白与淡金，Hold 引导改淡。空间 40 项、撤步与击退 54 项、六关流程 198 项通过，正式工程导入无错误。整关 119 秒与约 18 秒有声摘录已归档于 [本轮验收记录](build/评审/2026-11-27_夜城透视与月庭/验收记录.md)。衣摆轮廓、交锋重心、树石形体和打击爆点仍不足，六关整体艺术验收未通过，未提交或发行新私库版本。

## 每轮怎样审画面

2026-11-27 人物最新检查点：主角保持水墨三渲二，地面交锋增加随实际路程采样的贴地进步、低重心承重及回跑过渡。找茬发现新分摆被腿挤到腰边，单独减摩擦无效，改前后开衩并重算全部九组布料后复查；连续帧另发现验收脚本漏掉第四刀并残留预备，已修复并重录。最终提供6秒同条件前后对比、13秒完整动作片、18.55秒夜城有声摘录。最终7项脚底专项和桌面Vulkan六关198项通过，正式导入无错误。具体证据及未通过项见 [交锋贴地步验收](build/评审/2026-11-27_交锋贴地步/验收记录.md)。上一轮衣装材料已补齐 [衣褶与墨色验收](build/评审/2026-11-27_人物衣褶与墨色/验收记录.md)。下一步转向桥头敌人、肩腰握持与完整美术镜头，六关整体返工继续，尚未发行。

从正常玩法入口取实机画面，把对应参考与实机按相近显示尺寸并排。对《曲中剑》截图看近景、中景、远景能否一眼分开，暖色天光里能否看清人；对手稿看路线、接敌位置、箭头与收笔；对纹样参考看能力槽缩小时的外轮廓，以及宝箱花瓣亮起的顺序。每轮都要挑最难读的一帧，包含墨色最深处、脚与树冠或石面的接触、多人交错和连击接续。发现问题记录场景或时间、可见的缺陷、修改和同帧复查结果。连续播放检查遮挡和漂移，桌面实拍与手机真机手感分别验收。

## 既有版本记录（不代表本轮艺术验收通过）

### 0.3.0　从溪上侧视到水乡归桥

| 场面 | 实现与复核位置 |
| --- | --- |
| 竹溪试锋 | 从三维侧视取亭脊、岸石、松身和倒影的位置重绘溪岸。实录前 25 秒从上石、刀扇相接一路走到松梢。对照约第 14 秒特写的刀尖与扇骨，再看第 17 至 19 秒回侧面时的亭、松和人物落点。 |
| 金圆重奏 | 金圆中央、爆发大字和能量印共用手绘「斩」。能量印以液面为界分别着墨和留白，金圆外侧的连点依照谱面亮起。短片约第 1.5 秒可看见银三角转金圆和第一击。 |
| 桥头行、木栅听风、灯下折锋 | 以同一组侧绘人物和场景原画进入透视镜头，分别沿木桥偏转、俯看木棚和从檐侧移入。桥面、梁架与屋瓦有实体纵深，退回侧面时仍落到原来的位置。栈台曾经发灰并透出背后的撑木，改用建筑画稿取色和实体深度遮挡。 |
| 渡口归舟、江上留一拍 | 保留同一座拱桥、水门和船，白日绕桥，夜间追骑后收近。桥洞露出远景水面，桥脚倒影以断开的短纹入水。最后一跨接入石砌码头，收镜时能看到落脚后的去路。 |

六章用独立存档通谱。五段后续关卡的镜头逐一检查入镜投影、斜视状态、退出投影与绘图层恢复。Windows 导出包从封面实际点击校准、继续和选关。Android 包单独核对版本、架构和签名。 [六章有声实录](build/previews/六章水墨转场实机.mp4) · [金圆狂斩实录](build/previews/金圆狂斩实机.mp4) · [斩字同拍对照](build/参考复核/金圆斩字对照.jpg) · [溪岸与过桥复核](build/参考复核/溪岸与过桥复核.jpg)

山道按音乐和路程换步。参考 CMU 09_01 的承重和后蹬，按侠客原画手调了 16 个快跑姿态，姿态之间连续插值。第一章的曲速为 120 BPM，原速两拍落三步，从髋部前倾，后脚蹬开后有腾空。半速练习为 60 BPM，每拍换脚两次，躯干直立，肘与手放低。前脚跟着地、后脚前掌推离，双脚在交接时短暂同时承重。支撑脚按实际路线里程锁住，三维入溪的岸上动作也采用同一落脚位置和节拍。[半速与原速六秒实机](build/previews/山道跑姿-半速与原速.mp4) · [CMU 跑步参考 09_01](https://mocap.cs.cmu.edu/search.php?subjectnumber=9)

半速第一版仍抬膝，同步看髋、膝和鞋底后缩小了摆动脚的离地量，调整髋部起伏，再将前脚落点稍向前移，让膝盖在脚跟触地时自然打开。以第一章开头的一个完整步态周期采样，摆动脚最高离地 9.5 个游戏像素。复核图按记录的左右脚相位取帧，分别检查落脚和经过支撑腿的瞬间。

原速按用户在 0.89 秒画出的姿势重调。飞步时头肩前压，后腿从髋向后伸，前膝带小腿折回来，手和膝之间留白。支撑相占一个左右脚循环的 22%。[跑姿四帧复看](build/参考复核/原速跑姿-四帧复看.jpg)

斩竹从入镜就扎在坡上。方向符在竹冠上方给出预告，命中时刀锋打向对应高度的竹节，竹梢顺刀势落开，错过则保持整株。预告时角色转肩引刀，输入时出锋，随后收刀，整段脚步继续按曲时取样。上挑、下劈、左回斩、右横斩分别有自己的肩肘、手腕和刀尖轨迹，横竖两套原画各有八格。[四向刀势与原画](build/参考复核/四向刀势与原画.jpg)

树梢段的第一遍录像里，第 10 秒的高竹被拉成长直线，箭头也出了画面。高竹改用带中下层侧枝的独立画稿，按实际切口分开绘制竹冠和竹身。山道镜头在跃枝时留出上沿，方向符随可见画面避开顶栏。[实机同段复核](build/参考复核/树梢高竹与判定.jpg)

电脑菜单用 WASD 或方向键移动，回车确认，退格返回上一级。村口用空格踏步。演奏时 W/A/S/D 分别向上、左、下、右出刀，也可用方向键。长线按住起始方向，尾端按收刀方向，金圆跟点连按。空格按住格挡，手动斩意蓄满后按 F 发动。退格或 Esc 暂停，再按一次继续。触屏使用滑动和按住。[四向出刀与格挡录像](build/previews/键盘四向出刀与格挡.mp4)

弓手的四箭预备、离弦和回手跟随弹列谱点，同一人留在枝头等近身反击。草人受推后绕底座倾斜，收刀时回弹。二维隐士的扇面、双手和脚共用连续姿态，跃枝时也能接刀。溪石上的隐士先屈膝再起跳，落到下一块石上时锁住支撑脚。最后一击后走完一步，站定再行礼。[第一章敌人动作同拍对照](build/previews/第一章敌人动作-改前改后.mp4)

出溪后，远亭、溪石和水面倒影继续由同一台三维相机侧拍，二维侠客和树梢接过前景，直到下一地形乐句再淡出溪岸。着色器在远岸保留青墨、暖纸和松根积墨。第一版镜头随人物沉到水面，第二版回正时地平线侧倾。现沿岸上轨迹移动，分别收回水平与俯仰角；第 64、64.5、65.4、67.5、76 秒复查了相机高度与水平。[出溪连续实机](build/previews/出溪同景-实机.mp4)

溪上三次交手沿用乐曲第 53、57、61 秒的右划。隐士先摊扇试探，第二次压低扫扇，最后举扇高封。主角在出刀前朝他转身，双方各踏一块石。第三次成功才推进刀扇近景，失手沿用落水重练。模型的袖口、袍摆、草帽边和发带重做了外形，水墨 shader 把笔触固定在衣片 UV 上。两人同框时方向符让开两顶头冠，镜头回收时下一个踏点已可见。

复看时先发现近景袖口像硬壳，再发现加深衣褶后亮斑像缎面。最终压低最亮色阶、把硬折发带改成连贯的尖笔，并关掉判定与刀光复看起手、接锋和撤步。在桌面 Vulkan 回归中，第一回合的偏晚「良」判让刀刃到扇沿的距离为 0.024 米。第三回合出手后 133 毫秒检查两人的脸与 32° 镜头，800 毫秒检查斜跟镜头与下一拍提示。[有声实机](build/previews/疾行与溪上试扇-60帧实机.mp4) · [三招去提示实机](build/previews/溪上三招-去提示实机.mp4) · [半速与原速、出溪和交锋对照](build/参考复核/疾行与试扇同拍对照.jpg) · [隐士模型](build/art-source/溪上试扇.blend)

The data used in this project was obtained from mocap.cs.cmu.edu. The database was created with funding from NSF EIA-0196217. [CMU Motion Capture Database](https://mocap.cs.cmu.edu/)

| 步骤 | 实现及验收 |
| --- | --- |
| 封面与校准 | 封面直接使用山水留白。首页「节拍校准」一击进入，木鱼以 120 BPM 连敲，每拍均可跟。鼠标、触屏或空格采集六次，以中位数保存偏移。检查首次打开有没有误计、同一拍连点、一次偏晚、返回取消及完成后入关。 |
| 村口入山 | 手动跟一、二、四拍或点「随长辈走」看一轮示范。随行模式在第三拍留空，走完失散过场后直接进第一章。 |
| 奔跑与击退 | 跑姿跟随路线距离，贴地蹬离时近景后移。冷启动回放曾把开播前约 1.6 秒的混音间隔计入新曲，人物冻结。现以本次起播或跳转后的有效插值修正音频时钟，复录时前五帧内路线与步态均已推进。射手站在树冠另一处落脚点，脱力后沿出刀方向退出。隐士接刀时进入刀程，收势后退开；方向符提到两人头顶，两处刀口沿实际受力点绘制。 |
| 水墨界面与开匣 | 「良」等书法判定水平居中，位于画面高度的 24%。斩意瓶改用飞白墨圈。暂停、结算纸页放大，难度与斩意分行。Blender 素材使用松烟墨身、暗朱口沿、旧铜提环、青绢内衬和竹叶符纸。匣盖绕后枢转动，24 帧每秒、36 帧透明渲染。点击匣体或「开匣」即在纸上放映，显印后自动返回成绩页。 |
| 验收材料 | [校准、随行与开匣有声实录](build/previews/封面校准与开匣.mp4) · [第一章奔跑与接敌](build/previews/奔袭与收刀.mp4) · [关键帧与参考](build/参考复核/本轮实机与参考.jpg) · [透明开匣动画](build/previews/竹叶符开匣-透明.webm) · [Blender 源场景](build/art-source/松烟符匣.blend) |

游戏内复验使用桌面 Vulkan 和独立存档。校准短片的偏移值来自受控输入，玩家需在自己的音频输出设备上跟拍。手机实机的持握、外放和蓝牙耳机延迟仍待体验。

## 制作顺序与验收

顺序沿用策划案的四个里程碑。六章已有可运行原型，第一章优先。每步列出依赖、可观察的验收条件和已核实的进度。

| 步骤与依赖 | 要交付的内容 | 怎样算通过 | 当前进度 |
| --- | --- | --- | --- |
| 1 · M1 手稿遭遇，最先做 | 赖总与策划一起在约 34 秒鼓谱上定位射手、坡顶、刀敌和精英。3 秒按住接弹，4.5 秒松手滑击射手，6.5 秒开始顺坡推敌，8 秒收刀，9.5 秒开始银三角追击，后段满能转金圆。美术画出三类敌人各自的出手前兆。 | 录一遍全中和一遍漏击。预按能接整串，断按会受伤，漏一刀仍能追下一拍，金圆连点有上限。角色在 Hold 头尾之间确实下坡，出手对象与落点始终可辨。 | 初版鼓谱已有独立地形，程序核对过 6.5～8 秒的下坡段。五类操作在正式关已跑通；本轮录制的是两分钟正式第一章的代表片段。 |
| 2 · M1 山林与人物动作，接步骤 1 的遭遇时刻 | 美术与程序统一青灰远山、山坡和树。主角有小步跑、压枝起跳、腾空收腿、探脚落枝、四向出刀、推敌换步、格挡、狂斩、受击和败退。用动作轮廓区别招式，命中帧跟输入走。 | 录一次爬坡到跃枝。每株树都能追到坡面，脚踩树冠或石面。停在接触帧能认出是推、挡还是斩；只看连续画面，下一枚箭头在上一刀收笔后仍然可见。 | 第一章已接入四种有根树形、三种溪石、地面招式与独立的 12 格腾跃动作、黑脸射手六姿和黑脸隐士九姿。树根与坡面、脚与树冠的坐标已核对。 |
| 3 · M1 手机手感，依赖 1、2 | 调试用横屏真机，新玩家先看一次示范，再独立打同一段。赖总校准音频，策划记录误读发生在哪一拍。 | 留下设备、音频输出方式、偏移、失败的键和玩家以为自己该做的动作。分别验证 Hold 尾部续滑、左右换向、双指狂斩、右下「斩」误触。浅天色与深墙前都能辨出五种键形。 | Windows 的脚本输入与实跑画面可复查。手机持握、外放／耳机音画偏移和小屏读谱待测。 |
| 4 · M2 村口序章，依赖 3 的听拍结果 | 策划、美术做长辈牵手教步与突袭失散。第一遍听，第二遍跟一、二、四拍，第三拍看见长辈回身等人；结束时收录宁村见闻。 | 新档从村口进入第一关。第三拍没有强制输入；合格与提前出手都有可辨反馈；玩家能复述长辈为什么停这一下。 | 新档进入村口，先听示范，再踏一、二、四拍。第三拍抢拍会重来；正确后亲人失散，宁村见闻写档，按钮进入竹溪。 |
| 5 · M2 第一关，依赖 2～4 | 前半关斩竹、推草人、逐石踏溪、跃枝接竹叶。后半关隐士第一次给银三角，第二次按同一音乐动机重奏并给足斩意，末尾隐士收招。联通设置、重试、练习、宝箱、继续。 | 每块石头落在隔拍低鼓上，落水后扣血回该句；银斩与金斩的目标句能在谱表中逐拍对应，玩家也能在器乐中认出；练习退出不发奖，首次通关后重开还能继续。 | 已接通八句 120 秒纯器乐。80～96 秒首次银斩，96～112 秒按相同器乐和谱句重奏，可转金圆。118.2 秒主角停步收刀，隐士合扇，末尾回到村口脚步。独立存档检查覆盖真实谱尾结算、开匣、重试与练习。 |
| 6 · M3 第二、三关，依赖第一关通过 | 第二关依次接投物、击投手、推开横杆，桥头重新通行。第三关沿同一批粮袋追进木寨，先教弱拍，再做寨主扬刀、停顿、接触；Hold 结束后另留半拍收刀。 | 二关 Boss 战能认出投物、头领和横杆三个目标。三关以 120 BPM 对照回放，半拍为 250 ms；早出手有反馈，重现同句时能靠接触姿势出手。 | 桥、寨台、谱与奖励已有原型，专属角色姿势、延迟收刀及过桥人群待逐句制作。 |
| 7 · M3 第四关，依赖 6 形成的敌人动作 | 夜街入厅、绕柱折返。短刀客先露手和刀尖，再出第一句 ↑←→，重遇改为 ↑→←。按屏幕方向读箭头。 | 在两处转向时分别录出全中与反向失误；前景柱从箭头外经过；同一套输入在镜头折返后仍有效。 | 夜景、廊道和换向谱已有原型，入厅机位与专属短刀客待做。 |
| 8 · M3 第五、六关，依赖 5 的叙事和 7 的交锋 | 五关先建立石桥、水门、停船点和船家，活到谱尾领奖，再败退返舟。六关重走同一地标，堡外远火、完整堡墙、船接乡民；同一将领重现旧招，前两拍交锋、第三拍等、第四拍收招。结尾换成年主角等孩子。 | 叠放昼夜同机位，桥、水门和船头位置吻合。五关通关存档先于败退过场。六关最后一击与输入同拍。试玩者能指出白天船从哪里走、夜里主角在守谁。 | 五、六共用路线和背景底图。谱尾结算已接通，人物接应、敌将落马与村口尾声仍需画和演。 |
| 9 · M3 成长、见闻，随对应章节交付 | 策划给每条见闻绑定场景事件，美术用能靠轮廓区分的团花画三个能力，领奖时逐笔点亮。程序保存首通并去重。 | 开场教步后收录汤和信俗，五关过堡门与过桥水门分别收录两项；回放与重复通关不会重复领奖。史实、虚构和未定年代道具在图鉴可区分。 | 命中后拍点退场，溪战的刀扇交锋与水纹反馈落拍。右下符纸随斩意蓄积显出本章符纹。首通开匣时同一枚符随纸翻起，在成绩页和见闻录中可看清纹样与来历或能力。村口教步收录宁村见闻，后续章节的场景见闻触发仍属后续工作。[六章开匣符印](build/previews/六章开匣符印.jpg) · [桥头六拍与护心符开匣](build/previews/桥头六拍与护心符开匣.mp4) |
| 10 · M4 无尽和发布，依赖 3、8、9 | 赖总按成对的曲段和谱面拼无尽，调试检查接缝、暂停、设备中断和连续游戏。记录每位试玩者的首次通关时间、重试次数和高频失败乐句，按记录调难度。 | 六章前锁定无尽，通关后能进入；跨段与回绕保留 HP 和分数，死亡保存成绩。Windows 成品能从菜单进关，目标移动平台分别完成安装、触控、音画校准；整理使用的乐曲、美术和字体来源。 | 六章十二段原曲已核对双声道与时间位置，连续运行 112 秒跨入第二轮，七次换段保留状态。Windows 成品已验证暂停与恢复。手机触控延迟、iOS 真机和九十分钟体验待测。 |

## 第一关的路线与读谱

| 乐曲时间 | 玩家看到什么、做什么 |
| --- | --- |
| 0～16 秒 | 岩坡起步，前 7 秒抬升，随后压枝跃入林间。小步跑时斗笠稳定；镜头给坡顶和下一落点留空间。 |
| 16～32 秒 | 树梢斩竹。树冠有高低宽窄，间插矮树和露岩。落脚树与远景树用墨色层次区分。 |
| 32～48 秒 | 下坡推草人。长线沿坡铺开，滑入后保持，尾端给收刀方向。 |
| 48～64 秒 | 镜头转至侠客的三分之四斜后方，沿三维溪谷踏过 16 个隔拍落点，靠岸时转回侧面。箭头按屏幕方向读，踩空回到本句并保留扣血。 |
| 64～80 秒 | 远亭与水面延续到侧视背景，主角跃上对岸树梢，预按接隐士竹叶，弹列结束能松手换向。 |
| 80～120 秒 | 银斩试招、金圆重奏、收招作揖。谱面同时核对起手、接触、留白与收势；策划和音乐以 80～96 秒的器乐与谱面作为重奏原句。 |

树梢跳跃随音乐自动发生。玩家在屏幕空白处滑、按或连点。墨笔按音频时间逐渐写出，箭头在合圈前可读。深色中景突出人物，近景竹叶、屋檐和击中墨点为下一拍留出位置。团花与连续纹样留给宝箱、衣饰和能力图案。

## 踏石过溪的三维场景

48～64 秒使用 Blender 山谷与侠客模型。近岸松、竹、岩台、十七块踏石、远亭及峡壁都有三维位置。入溪前侧镜先向水面探出，随后围绕人物从侧面转向斜后方，第一块石逐渐落到脚下。退到远岸时镜头转回侧面，接上下一跃。手绘人物和模型共用脚下的屏幕坐标，水中倒影同步转镜和变焦。53 秒的镜头与前进方向夹角为 35.9°，后方的踏石仍向画面右上方延伸。

侠客按二维原画重做了宽斗笠、黑脸侧影、交领短衣、黑裤软鞋和两条朱巾。岸上按步幅摆臂；跳石时交替用左右脚承重，先屈膝蹬地，再折腿越过水面、探足落石。出刀由腰肩带动手腕，袍摆和巾尾稍后跟上。模型的可编辑源文件为 [踏溪侠客.blend](build/art-source/踏溪侠客.blend)。

第一轮实录在 47.8 秒穿过松枝，63.7 秒让岸岩占满镜头。将侧镜移回溪道内后，在相同乐曲时刻复查了入溪和出溪。出溪前的竹叶格挡提示曾与斗笠相叠，现按转镜后的侠客位置让到身前。随后对照 53.47 秒的旧版和二维腾空原画，调整了俯冲时头部的角度和朱巾的飘向，使帽檐下仍看得到头部。桌面 Vulkan 实跑检查了 8 个转场时刻的脚点对位和 15 处承重脚的滑移，16 个着石点的鞋底高度误差按毫米取整均为零。[含音乐的连续实录](build/previews/踏石过溪-三渲二实机.mp4) · [原画与同拍对照](build/参考复核/入溪转镜与侠客身法.jpg)

1. 先核对承重和动作。逐个落点测鞋底高度，连续查看支撑脚、腾空时两膝的轮廓和落地压身。近岸竹丛要避开末拍的读谱区域。
2. 用同一台相机投影墨迹和判定锚点。判定圈留在侠客肩侧，谱面仍以音频时钟判定。对照正拍、晚滑、踩空、暂停与乐句重练。
3. 从正式器乐录音每 250 毫秒提取起音强弱与局部主音。将同一个力度用于伴奏、溪面涟漪和刀锋宽窄。完整溪段回放同时收录音乐、命中声和机位过渡。

可编辑总景在 `build/art-source/踏石过溪.blend`，运行入口在 `scenes/gameplay/CreekSet.tscn`。实机对照重点是转镜前后有无第二个主角、箭头是否遮住斗笠、石纹在前后景是否连贯，以及墨色随距离变淡后还能否分清两岸。首页题字移至宣纸留白处，判定使用同套书法字形，补入「良」。

### 松崖与溪泉的复查

同机位对照中，第一版岸石像多面体，坡上的松树轮廓重复，衣摆会盖住腾空收腿。重建近岸六处岩台，弯松的主枝和根趾分别造型，群松根尖按岩面实测高度落下。泉水沿右岸两层石肩流入溪中，对岸亭子有台阶、翘角和实体台基。岩壁皴笔按每块石的比例取色，远岭减少纹理密度；溪面由水色原画、三维倒影与谱点涟漪组成。衣摆在跃起时分开，近岸竹子向外退，让出斗笠和判定区。

用于三维表面的生图素材为 `creek_cliff_ink.png`（焦墨斧劈皴）、`creek_pine_bough.png`（透明破墨松枝）和 `creek_water_pigment.png`（青绿水色与留白）。它们分别映射到岩石、枝冠和水面。角色、山谷及石径的透视、遮挡和运动由三维相机决定。

## 第一章实机找茬记录

| 参考与取帧 | 找到的问题 | 游戏内修改与复查位置 |
| --- | --- | --- |
| 《曲中剑》截图、7～9 秒树梢 | 射手接近整株树的高度，深色远松压过主角斗笠 | 四类承重树实际根冠高度 665～780 个世界单位。用同景人物站姿核对，最矮一株约 4.77 个主角高。树梢段镜头留出树干，第一段远景让出跃起区域。 |
| 用户手稿、空中接弹与踏石 | 空中格挡、攻击会切回地面姿势，溪石只有悬空的圆顶 | 主角新增蹬枝、抱膝、探足、压落、四向空斩、空中格挡、推手和受击。石身插入水线，入溪和出溪处水层在岸边收尖。 |
| 小白工作室国区 App Store 预告 22.45～25.20 秒 | 挥刀只有一个短弧，远处隐士与出手缺少联系 | 观察到前导弧线汇向受击点，亮芯在重击时向外展开。银斩按箭头换向，金斩按点击交叉留痕，达到连点上限时第一次重击扩环。命中层在箭头下方。 |
| 村口、深色松冠与近景边缘 | 长辈脚下像水面，细字与背景混在一起 | 村口加实体堤岸与脚下墨影。提示用窄纸底承托，判定飘字移出主角腾空范围。 |
| 用户的山脚裁图、《曲中剑》的三层构图、第一章 3.73 秒 | 早期的三丛细草像重复贴图；改为连片金穗后又让山脚看起来像麦田。 | 林缘用阔叶蕨、矮竹与苔石，踏溪时才换入莎草和卵石。跃上高枝时前景向画外退。远林沿山脊聚散，近坡的岩肩承托低灌，峭壁露岩。[山道与溪岸同机位对照](<build/参考复核/第一章山道与溪岸对照.jpg>) |

[《忍者必须死3》国区 App Store 官方预告](https://apps.apple.com/cn/app/id1020071295) · [官方预告逐帧](<build/参考复核/忍者必须死3-官方预告22.45秒起.jpg>) · [第一章实机与参考对照](<build/参考复核/第一章动作与特效对照.jpg>)

## 第一章的伴奏谱

以实际出包的 YuE2 器乐为底，玩家补奏一条打击声部。先从 Ogg 提取低、中、高三个频带的起音，按八分音符数出问答，再用村口母题、动作时长和手势切换决定哪些音交给玩家。16～96 秒保留 94 个可操作的接触点，落在八分反拍的点从 10 个改为 36 个。溪石保留隔拍的稳定落点，村口和结尾留出第三拍。

| 乐句 | 玩家演奏的声部 |
| --- | --- |
| 松梢斩竹 | 16.00、16.75、17.50 秒用竹梆起句，18.00、18.75 秒作答。第二组从 20.25 秒接入，让伴奏跟随器乐的反拍。 |
| 稻草推手 | 32.25 秒低鼓起手，33.50 秒鼓边收刀，34.00 与 34.75 秒两下作答。下一次推手缩短，留出扇叶和刀口的呼吸。 |
| 踏石、放叶 | 踏石给较轻的双音石响，四枚叶片用短铜音。首句叶片的相对时刻是 0、500、750、1000 毫秒，整串完成只收势，第四枚叶片只响一次。 |
| 隐士银斩、金斩重奏 | 80 秒的三刀在 0、750、1500 毫秒，84 秒换成 0、250、1000 毫秒。96 秒起原器乐和原重音回归，金圈用八个亮点提示加花。踩中原三刀位置奏出鼓边或低鼓，额外连点较轻，原有连点计分与上限继续生效。 |

同一句试听依次为单独器乐、银斩伴奏、金斩伴奏，每段 3.45 秒，均从该句第一拍截起。三段均从游戏录音取出，使用相同的背景音乐音量。[同句伴奏对照](<build/previews/同句伴奏对照.m4a>)

首章版本在 Godot 4.7 桌面实跑取得 65 项自动检查通过。Windows 导出成品已用独立存档从继续游戏、章节选择进入演奏并加载正式 Ogg。Android 调试包通过签名、资源与谱面一致性检查。手机外放、耳机、触控延迟及真人初次读谱仍待真机试听和试玩。

## 需要用试玩定下来的规则

| 事项 | 当前工程采用的做法 | 在哪一步决定 |
| --- | --- | --- |
| 提前显形 | 总案按沿路线剩余距离显形。工程遵循技术稿的音频时窗，侠士提前 900 ms 淡入、450 ms 显清，另两档按预警倍率缩放。 | 步骤 3 对比高速下坡与低速树梢的读谱录像，再定显形规则。 |
| 正式关速度与练习 | 正式关三档原速。总案提出凡骨临时保音高降速；现有练习用播放速率，0.50、0.75、1.00 倍会相应改变音高。技术稿给的慢练档是 0.75、0.85。 | 步骤 3 用同一段器乐记录哪组倍率能听清接触拍；需要保音高时另验变速后的拍点。 |
| 斩意（Fever） | 默认满能自启，可手动。当前普通方向键和未起手的 Hold 可自动代击半分，手动有升判及倍率；弹列自动接，银三角转金圆。总案写有自动半分，技术稿侧重手动高分。 | 步骤 5 将同一句分别手动打、放手打，对照成绩和反馈再定。 |
| 三项能力 | 二至四关现在分别给首伤护盾、极判定放宽 10 ms、断连保留一半连击加成。总案的 HP 上限与回蓝是未定候选，技术稿给了当前三项示例。 | 步骤 6～9 用同一乐句比有无能力时的结果，检查新玩家能否理解奖励。 |

## 责任与取材

赖总负责主程序、音乐和制谱。策划负责剧情、敌人行为、关卡和试错曲线。美术负责角色动作、场景、HUD 与打击反馈。调试参与小屏读谱、音画校准、实机测试及策划美术复查。动作素材交接时标注脚底锚点、接触帧、循环段与收势；调试按乐句报问题，同时附画面和输入时刻。

宁村所的汤和信俗是长辈讲的地方记忆，永昌堡是嘉靖年间乡民筹资兴建的返乡地点。主角、舞步和两场交锋属于原创。第四关先用普通海图，剧情年代确立在 1562 年以后再启用《浙江沿海山沙图》题签。史料线索和原图见总案第七、八、十、十一节，发行文案定稿前由策划核对所引原文。[整体游戏策划案](<C:/Users/21293/Downloads/符拍整体游戏策划案 (1).html>) · [工程技术稿](C:/Users/21293/Desktop/tishici.md)

## 试玩与复核入口

Godot 4.7 打开 `project.godot` 后按 F5。手稿样段从设置进入「初版四拍鼓谱」，六首新曲的正式关从「新游戏」入卷。桌面鼠标左键可模拟手指。Windows 可执行文件与 Android 调试包位于 `build/`。预览为桌面实跑自动输入录像。流程检查在独立测试存档中运行，覆盖六章、五种键、首次奖励、练习、落水回退及无尽回绕。

<details>
<summary>音乐、美术来源与生成提示词</summary>

## 音乐来源

水门无尽专曲《渡口留灯·舟行》由本机 YuE2 Studio 根据江南夜航与拨弦合奏的文字提示创作，歌词留空。游戏从同一条原速立体声演奏剪出 8 秒引子和四段各 32 秒的船曲，换船时交叠半秒原曲。运行 `python music_source/render_endless.py G:/YuE2-Studio/data/media --previews build/previews` 可重建游戏音频、试听和首尾相接的 128 秒循环版。[原始提示词与录音记录](music_source/recordings.json) · [循环版](build/previews/渡口留灯·舟行-无缝循环.flac)

目前主线使用[六首 MP3 和各自的节拍图](music_source/主线录音.md)，主页和待机共用独立录音。以下保留上一版的制作记录。

早期六首纯器乐写成 120 BPM、四四拍、60 小节，通过本机 YuE2 Studio 的 MCP 按完整 ABC 乐谱演奏。混音采用鼓、贝斯、拨弦、键盘和其他器乐分轨，依照游戏谱面安排落脚、格挡、长按收刀和连斩。每首在最后一次操作后留出终止和弦，到 120 秒结算。

《溪石答竹》在第 53、57、61 秒用石磬和皮鼓回应刀扇相接，第 80～96 秒的连斩节奏在下一句换音区重奏。《回廊双影》让拨弦随短刀换向，《为归人留灯》把村口“咚、咚、空、咚”的四拍带回水门。在本机 YuE2 的「符拍 · 六章纯器乐（关卡定稿）」歌单可按剧情顺序听完六首游戏用曲。[六章一分钟试听](build/previews/六章纯器乐-60秒试听.mp3)

`music_source/` 保存六份 ABC 乐谱。曲名、YuE2 乐库 ID、生成种子和录音起拍偏移见[演奏记录](music_source/recordings.json)。安装 NumPy 和 FFmpeg 后，可用 `python music_source/render_performance.py valley G:/YuE2-Studio/data/media` 从器乐分轨重建该关 Ogg 及 16 秒乐段。当前 MP3 谱重编后，可用 `python music_source/extract_valley_accents.py`（需要 SciPy）从成品更新石磬音高与力度。

## 美术来源

本章采用内置 ImageGen 制作的山林、人物、道具与纹样，以及 Godot 按音乐时间绘制的墨笔。主角和敌对角色使用纯黑无五官剪影。村口家人保留表情，使用 valley_cast 图集底排。字体 Ma Shan Zheng 的授权文件在 assets/fonts/brush-OFL.txt。下列为本版采用的图集与生成提示词。

应用图标提示词

> A single square 1:1 application icon for a minimalist Chinese ink rhythm game. On warm pale rice paper, a single bold vermilion almost-closed enso circle, slightly uneven painterly pressure and subtle white dry-brush breaks. At the lower center of the circle a tiny charcoal silhouette of a Ming Chinese traveler wearing a wide conical straw hat and a short red scarf, upright, two compact steps, very simple graphic. The ring and the hat shape should read perfectly at 48 pixels. Deliberately restrained, 3 colors only, no writing, no words, no outer frame, opaque edge-to-edge ivory paper, minimal empty margin about 12 percent.

判定笔圈提示词

> Transparent PNG game brush asset. A single roughly circular open ensō brush stroke in pure rich black Chinese ink, a dry, elegant ink master’s small wrist gesture on invisible paper. Full almost-closed loop, small gap at 12 o'clock. Strong pressure at 2 o'clock, taper to a sharp dry tail at 11 o'clock. Richly irregular feathered outer edges, bristle streaks and dry-brush negative spaces through the ink, smooth sweeping silhouette. Center completely empty and TRANSPARENT, outside completely transparent, no background, no paper, no text, no objects, no splatters, no border, no shadow. Perfectly centered square composition. Circle occupies about 82% of canvas diameter, stroke about one ninth of diameter. The ink itself is the only content.


**valley_ink.png**

> A professional original background atlas for Chinese martial arts rhythm game, STRICTLY expressive Chinese 大写意 ink painting. An artist using a loaded broad calligraphy brush on PURE SMOOTH WHITE SIZE-TREATED SILK; daring, gestural, almost abstract, ancient Southern Song one-corner asymmetry with modern graphic staging. Entire geography described in just 5-9 LARGE interlocking brush gestures per view. Each dark stroke has a deep carbon core and a soft broad wet edge, decisive thick-to-thin tapered bristle shapes; flowing pale grey wash bleeds into empty ivory. Bold knife-like rock ledges and wildly bent pines, clean pools of ink, silent luminous negative space. Use mostly soot black, cool grey/teal and warm ivory, one faint apricot wash or a quiet small ochre sun. Ink power comes from large irregular silhouettes. NO paper texture, no dots or spray, no scratches, stipple, noisy grain, fine branches, outlines around filled objects, digital vector gradients or glossy cel-shading. Preserve large untouched plain blank areas. NO text, inscriptions, seals, HUD or people.
Layout: exactly 2 columns, 2 rows, four equal full-bleed 16:9 cinematic paintings meeting at center, overall 16:9 atlas. TOP LEFT: steep climbing mountain pass at daybreak, a black windswept pine rises from a massive angular cliff in far left lower corner, three horizontal gray-blue misty ridge brushstrokes in distance and warm blank sky. TOP RIGHT: mountain stream, broad S-shaped reserved unpainted water ribbon and three black stepping stones, bamboo leaf gestures confined to far upper right, white mist. BOTTOM LEFT: summit duel clearing, giant distant dark peak breaks cloud near rightmost edge, masses of pale gray peaks dropping beneath a vast warm white sky; a few fingertips of ochre light and one solitary pine. BOTTOM RIGHT: village festival by river, distant Ming silhouettes of a roof, bridge and pennant represented by a few loaded ink strokes, quiet morning sky and reflection; no foreground bodies. All four maintain a pale clear middle zone for dark moving actors. Painted scenes, NOT decorative pattern samples.

**valley_cast.png**

> A sprite atlas for a strongly stylized Chinese martial-arts game, a contemporary 大写意 figurative ink master draws figures with just 4–7 tapering solid calligraphic shapes and 1 light gray wash per body. Broad loaded brush, forceful irregular silhouettes with tiny intentional negative-space cuts, angular expressive folds. One restrained ochre, celadon or red accent. Faces and fingers only suggested with brush, NO individual strands, NO paper or ink speckle, no outlines/cel-shading, no realistic anatomy rendering. True transparent alpha, exact 3 columns x 3 rows on square canvas with very substantial clear padding, each complete composition entirely inside its own equal cell and a common foot baseline within each row. TOP row same white-bearded sage with topknot, willow-green single-stroke robe and a leaf fan facing LEFT. Frames: fan raised and weight drawn back; arm stretches left releasing a bamboo leaf; fan lowered against chest, completed upright saluting bow. MIDDLE row same compact russet-cloaked mountain archer, distinctive tied hair and clean curved bow facing LEFT at all times. Frames: drawing left; releasing left; leaning back after a hit. BOTTOM row comprises THREE vignettes of the same pair: the elder of the village in ochre and small child in black with a vermilion scarf. Left image pair step forward together to right, middle elder turns back and holds out a hand to wait for lagging child, right both turn in alarm and reach toward each other as they separate. Keep figures readable at the size of a Chinese chess piece. Transparent alpha ONLY: NO background, floor, shadows, flecks, mist, text, frames or labels.

**valley_grove.png**

> Strongly stylized Chinese 大写意 ink animation game asset, true transparent alpha, EXACT 2 columns 2 rows, four full independent mountain trees, one entire tree in each equal square cell separated with generous transparent margins. EACH rooted tree has a clear broad landing surface on its canopy, a visible trunk leading to a low root flare, consistent nominal height. Chinese brushmaster uses only FIVE large ink gestures per TREE, loaded juicy black and muted pine-gray canopy masses, ink bleeds softly only INSIDE the silhouettes, trunks like bold calligraphy falling from wrist and suddenly turning. Big shapes, strategic white cuts, smooth clean area between branches. No tiny leaves, no dot texturing, no paper grain, no rock, no dirt, ground, sky or other objects. Top left wind-bent flat-crowned mountain pine with elbowed trunk. Top right round broad-crown tallow tree with two trunks splitting halfway up. Bottom left tall wind-trained cypress leaning right in one clear gesture. Bottom right a broad low twisting oak with twin unequal crowns. Full trees side profile, feet at corresponding baselines, hard silhouette tips, velvety gradient wet ink within large masses. Not clipart, not photorealistic, not vector outline.

**traveler_ink.png**

> Repaint the EXISTING SPRITE SHEET keeping the exact number, order, scale and baseline of poses, orientation, weapon and compact running amplitude. Only change art direction: genuinely bold Chinese 大写意 figurative ink painting, with three broad calligraphic brush masses and a single smoky gray wash making the short robe. Adult wandering swordsman with a sharply sloped wide bamboo hat, black silhouette, short russet-red scarf, subtly tapered limbs and sleeve shapes. Seamlessly matches expressive ink illustration of a fan-bearing sage. Confident wet-black edges and a tiny deliberate gap of white at robe fold, lots of smooth clear alpha; no surface noise, no paper background, speckles, fine linework, enclosing outlines, painted ground or decorative splash. Keep the entire figure apart in each cell, same anatomical proportions across all poses, facing RIGHT, no text. Retain the EXACT 4 column by 2 row layout. First row four small jogging frames; second row forward sword cut, pushing with palms extended, guard, kneeling in defeat.

**traveler_ink_actions.png**

> Repaint the EXISTING SPRITE SHEET keeping the exact number, order, scale and baseline of poses, orientation, weapon and compact running amplitude. Only change art direction: genuinely bold Chinese 大写意 figurative ink painting, with three broad calligraphic brush masses and a single smoky gray wash making the short robe. Adult wandering swordsman with a sharply sloped wide bamboo hat, black silhouette, short russet-red scarf, subtly tapered limbs and sleeve shapes. Seamlessly matches expressive ink illustration of a fan-bearing sage. Confident wet-black edges and a tiny deliberate gap of white at robe fold, lots of smooth clear alpha; no surface noise, no paper background, speckles, fine linework, enclosing outlines, painted ground or decorative splash. Keep the entire figure apart in each cell, same anatomical proportions across all poses, facing RIGHT, no text. EXACTLY FOUR columns THREE rows equal square cells. Row 1 crouch, push off, tuck airborne, reach for landing. Row 2 upcut, downcut, leftward backcut, sheathing. Row 3 pushing on left leg, pushing on right leg, deflect, recoil.

**valley_opponents.png**

> Production keyframe atlas for the first chapter of a boldly stylized Chinese ink-painting action game. Reference is the hero model: match his COMPLETELY FACELESS JET-BLACK INK HEAD and solid BLACK HANDS, short simple silhouette proportions. BOTH opponents have a perfectly flat opaque soot-black face, every single frame, NO eyes, nose lines, lips, facial highlights, beard over face, skin or masks with visible details. Use the detail budget in dense silhouettes of layered sleeves, belt knots, bowstring tension, leaf fan ribs, cloth folds and trailing hems, like expressive broad Chinese xieyi brush gestures. Small deliberate flying-white cuts INSIDE garments; smooth clear transparent outside, no random speckles or paper.
Exact GRID of THREE columns and FOUR rows on a portrait 3:4 atlas, 12 full-body same-scale distinct poses. Each pose fully isolated within its equal square cell with large empty margins. All face LEFT. The first SIX cells (rows 1 and 2) are ONE mountain sage, high round topknot, blank solid black head visible under hair, light celadon wide sleeves, dark sash, folded bamboo fan. Row 1: (1) quiet alert stance holding fan at waist; (2) twists weight to rear foot, lifting closed fan; (3) unfurls fan above shoulder with sleeve curved. Row 2: (1) snaps wrist releasing a leaf left, torso and arm extended, complete gesture; (2) struck in the shoulder, recoils with sleeve displaced; (3) respectful bow in profile, both hands close folded fan in front, head clearly bowed. The remaining SIX cells (rows 3 and 4) are ONE russet mountain marksman, black face without features, black head wrap with small tail, short ochre/russet jacket, quiver and curved bow. Row 3: (1) ready with bow lowered; (2) reaches back for a shaft; (3) lifts bow aimed left and draws string fully. Row 4: (1) releases string with open arm; (2) recoils after being struck; (3) loses footing and retreats, rear foot stretched back, bow dips. Strong silhouettes as distinct as theatrical cut-paper. Foot baselines consistent within rows. No figures sharing a cell. No labels, decoration, ground, shadows, HUD or border.

**training_props.png**

> Production sprite sheet for first level of a side-scrolling martial arts game, true transparent alpha. EXACTLY 3 independent full objects side by side in three equal columns. LEFT: one small cluster of 3 elegant slim green bamboo trunks with a few angular leaf clumps, growing together from a common grounded root. CENTER: same bamboo with clean diagonal cut, top stems and leaves starting to swing away from rooted stumps. RIGHT: full human-size recognizable Chinese straw training dummy on a wooden stake, conical woven straw shoulders and head with no face, outstretched wrapped crossbar arms, two broad straw clumps and a red rope sash at waist, short weighted wooden foot/base. Whole objects, matching foot baselines, readable at 100 pixels, under 5 colors per object, celadon/ochre/warm charcoal ink. Graceful shape design like classic modern Chinese cut-paper animation, smooth pigment with a select few broad strokes, NO noisy detail or tiny strands, no cast shadows, no background, no lettering, no border, generous transparent clearance in each cell.

**river_reeds.png · 初版独立草丛，已退出第一章实景**

> A clean studio sprite sheet, real transparent alpha. EXACTLY three separate independent side-view tussocks of Chinese marsh reeds and wild grass in three equal columns on a wide 3:1 canvas. Left: long curved golden miscanthus leaves and five cream plume heads leaning right. Center: an airy asymmetric clump of dark muted teal sword-shaped leaves with two tawny heads and a few taller stems. Right: a very low broad clump of faded ochre bent reeds with only three heads. All stems meet the bottom of their clump, separated by generous fully transparent padding. Broad clean tapering brush silhouettes, only 3 colors per clump, like minimal original Chinese 2D ink animation cels. No scattering of dots or fine bristles, no stippling, no grain, no shadows, no background, soil or paper, no labels, people or borders. Should read as a graceful single gesture at phone size.

**ability_flowers.png**

> An original 3:1 horizontal sprite sheet of THREE distinct Chinese floral TALISMAN EMBLEMS for a martial arts game HUD, three evenly spaced isolated objects with equal visual weight on REAL transparent alpha. They must be distinguishable by their outer silhouette alone at 32 pixels (no common bounding circle). Each has a distinct center, a single tier of large petals, and a simplified closing rim following its own outline. Beautiful quietly luminous lacquer inlay and pale mineral pigment: bold flat filled shapes, dark ink outline, thin warm gold piping, no blurred glows, speckles, grain or textured surface. LEFT protective heart emblem: soft rounded FOUR-lobed plum/caltrop window frame like a quatrefoil shield, rounded celadon green petals surround a warm heart seed. MIDDLE hearing-wind emblem: unmistakable slender FOUR-POINT DIAMOND star of long acute blue-and-ivory wind leaves, square gold center and open cuts between leaves. RIGHT continuing momentum emblem: spinning SIX curved vermilion and amber petals, asymmetric clockwise swept outer tips like a compact flower pinwheel, deep red center. Center each inside its own equal square cell. Deep intentional empty cuts between petals, simple geometry, crisp broad rim; intricate only around the three central seeds. No generic circular backing, no text, characters, numerals, ground, diagram or shadows.

**festival_cloth.png**

> One original ceremonial fabric wall hanging for a historical Chinese music game, vertical pennant on a REAL transparent background. Clean simple silhouette, front-facing flat textile hanging from a short dark wood rod with muted gold caps, slight asymmetry at its swallowtail bottom, muted cinnabar-red silk with a border in warm antique ochre. A repeating sparse line of simplified flowering vines on the cloth: centers, four plain outline flower petals, pointed leaves, each drawn with one quiet ivory brushstroke. A narrow traditional rectilinear meander at the top and bottom hem. Main fabric field flat vermilion with just two broad shadow planes; NO threads, speckles, paper, grain, tiny patterns or fine texture. Very spare, calm and readable at 110 pixels. No writing, numbers, backdrop or other objects. Generous transparent margins.

**valley_rock_wash.png**

> Stylized-concept, production seamless terrain texture for a Chinese xieyi ink side-scrolling game. A full-bleed horizontal swatch of the exposed sloping side of a pale limestone ledge. Viewed side-on, as if a Chinese landscape master painted one broad stratum with a wet, loaded flat brush. No horizon, sky, ground line, objects, writing, vegetation, cracks grid or silhouettes. Whole canvas occupied by rock pigment. Across the top 40%: five or six wide overlapping soft-edged angular planes of subdued slate blue-grey, warm greige and ink grey on ivory. Long, broad, mostly horizontal watermarks and decisive diagonal axe-cut strokes, with far more unmarked space than marks. Paler lower half dissolves gently into almost uniform warm ivory. Very low detail, quiet large shapes, graceful irregular wash, NO noise, grain, speckles, hatching, detail texture or black. Left and right edges continuous in tone and density. Pale globally, subtle enough to sit behind foreground reed silhouettes. This is facial geology texture on a solid cliff, NOT a landscape painting. Very wide landscape aspect ratio 3:1. Opaque.

**valley_stones.png**

> Original strongly stylized Chinese 大写意 ink art game sprite sheet. EXACT 3 columns by 1 row on real transparent background, each cell one isolated side-view low broad river stepping stone emerging from water, WITHOUT the water. Three different asymmetrical rocks: rounded flat pale slab left, darker squat angular boulder center, tapered wedge at right. All stones have a generous mostly flat light grey-green upper contact plane with its highest center at same baseline 37% down each cell. All have dark mossy grey ink shadow faces, lowest edge at 70% of cell, broad base, natural asymmetric silhouette, about 2.2 times as wide as tall. Sparse Ming Chinese landscape calligraphic brushwork, brush pressure visible, one bold side wash and one pale top wash plus a few wet black accents. Gentle ochre rim in warm dusk. At most 4 broad pigment shapes per rock. Clean silhouette, no paper grain, no noise, no hatching, no text, no numbers, no floor shadows, no grass/moss tufts, no ground, no water, no ripples. All three fully inside own cell with generous transparent spacing. Horizontal 3:1 atlas. Gameplay art readable at 38 pixels.

**valley_sage_leap.png**

> Use only the top two rows of this model sheet as the exact model of a single martial arts sage. Produce a NEW THREE COLUMN ONE ROW sprite sheet of this same sage's retreating leap. Three same scale full body poses, side view, LEFT-facing towards his student; movement to the RIGHT as a backwards jump. Each cell square. Left: poised to spring, a deep low knee compression, torso forward, fan closed pointing forward, trailing sleeve dips. Middle: visibly AIRBORNE, BOTH KNEES TUCKED to the right, body angled left, robes and legs clear of the ground, left arm and fan stretched out horizontal as counterweight, hair ribbons curl high. Right: landing, left foot reaching downward in a long diagonal with right knee still high, torso trails and both sleeves fan to the left. Consistent black circular featureless face under small round black topknot, all skin BLACK, black hands, long celadon-gray robe, black belt and traditional short folding fan. Use same bold sparse brush planes and the same proportions, only 2 robe values plus black. Real transparent background, centered within each of three identical square cells, generous space between sprites and at each edge, no stamps, no text, no illustrations other than 3 sage poses. No floor or shadows or effects. Wide 3:1 atlas.

透明修订

> Deliver a production transparent PNG CUTOUT. Retain exactly these three isolated sage sprites, their pose, layout and ink colors. ERASE the entire white/grey textured sheet, all cast shadows and all glows from every part outside the silhouettes and between each sleeve, fan, and figure. Fully transparent alpha of exactly zero outside the three figures. Entirely opaque interior on garments, hands and completely solid ink-black faces. Matte crisp cut-paper edges. No extra content and no shadow anywhere. Preserve the wide 3:1 frame.

**traveler_air.png**

> Stylized-concept, production KEYFRAME SPRITE ATLAS, exactly 4 columns x 3 rows, transparent background, no lettering, no effects. Use attached sheet ONLY as character model (same faceless jet-black head, broad black triangular straw hat, grey short tunic, short red neckerchief and short dao, same stylized brush silhouette). Create visibly different wuxia aerial poses facing RIGHT. A vigorous wuxia leap with body tilted diagonally or practically horizontal; pointed toes, folded knees, trailing leg high behind hips; NO WALKING, no upright mid-stride figures, no two feet pointing down in air, no contact shadows. 12 independent isolated full body figures scale and hat width consistent; center each fully inside equal grid cell, broad padding. Row one from left to right: (1) very deep branch crouch, fingertips at ankle, hips almost at heel; (2) explosive stretched flight launch, low forward torso, rear leg stretched behind to the left with toe pointed, forward knee HIGH; (3) apex: torso nearly horizontal, both knees tightly tucked to chest, heels pulled back high, hat tipped and sleeves trailing, no hanging foot; (4) descent: lead foot clearly reaching down toward a perch, rear leg still tucked UP behind, both arms wide for balance. Row two, ALL with feet LIFTED, four strongly different sword poses: (1) airborne horizontal forward thrust RIGHT, rear leg kicked straight back high, (2) airborne uppercut UP with both knees curled, (3) overhead somersault diving blade straight DOWN and hips raised, (4) mid-air twist backward sword to LEFT, knees folded. Row three: (1) mid-air parry with diagonal blade across chest, BOTH knees curled behind, (2) mid-air bracing push with hands forward and legs folded behind, (3) airborne struck recoil with torso turned back and both feet swept UP, (4) landing in deep low squat on one foot with one hand touching ground, hat nearly horizontal. Retain the asset model's black figure proportion, bold simple Chinese xieyi ink washes. Shoulder, elbow, waist, hips and knees really articulate, airborne shape differs greatly from the supplied jog. Fully transparent, exactly 12 sprites, no marks or lines between cells.

**valley_dawn.png · 初版构图**

> Production environment background plate, wide panoramic 16:9 for an original strongly stylized Chinese 大写意 martial arts platform game. This is ONLY the distant layer. Palette warm ivory silk, pale apricot dawn, smoke-grey diluted ink and muted slate. A low luminous amber sun on far RIGHT third, two ridges in one wide loaded stroke and a very tiny cluster of distant Ming town roofs on the right horizon, blunt rising mountains at the right edge. Very wide clear valley with a barely visible creek fading out at left distance. LEFT TWO THIRDS FROM TOP DOWN TO 65% HEIGHT MUST BE ALMOST EMPTY PALE MIST, because small black characters jump through that exact part of the image. Small light distant mountains grouped far right or bottom quarter only. Original evocative bold gestural brush shapes, tonal breadth and uneven pooling on smooth paper, NO outlines, NO flecks, NO dense paper grain. NO foreground tree, no pine branch, no trees in upper left, no reeds, no close objects, no actors, no text or seal. Background must read with just three large horizontal ink washes. Warm sky behind clear action silhouettes — restrained dawn, poetic light, early mist outdoors. Image straight to all edges, no frames, no panel divisions.

**valley_dawn.png · 山脊林相修订**

> Edit this precise Chinese ink dawn landscape for a widescreen side-scrolling rhythm game. The grassless bare ridges need to become graceful mountain woodland. Preserve exact composition and approximate original heights of the mountain ridges, tiny town in the far right, amber disk, shallow winding creek and pale left action space. Along the central ridge and descending on the right-facing flanks, paint several connected groves of real, varied Chinese mountain pines / deciduous trees in pale grey-green ink, with two or three darker brush gestures for nearer woodland shoulders. Distinct umbrella shapes emerging from soft groups; distant crowns small and soft. Break treeline with exposed rocks, notches and generous light mist. The slopes should feel genuinely wooded in three depths even at mobile game scale; do not just stipple dots. Forested groups occupy a meaningful fraction of lower half of plate. Preserve the upper left TWO THIRDS empty calm apricot sky. Smooth, very low-noise broad 大写意 ink washes. A side-view low pale mist bank below the near ridges flows gently to the bottom edge, the lowest band near uniform pale sandmist (layer will continue down). No individual foreground trees, graphic foreground leaves or reeds, people, lettering, seals, UI. Same widescreen aspect ratio. Strong negative space behind hero; preserve luminous warm sunrise.

**valley_reedbed.png · 已弃用的金穗草带草稿**

> Create a polished production parallax FOREGROUND CUTOUT, wide 3.5:1 panoramic strip. Side view, waist-height cross-section into a windblown field of Chinese silvergrass, feathery ivory reed plumes and long ribbon-shaped leaves on a mountain in warm evening light. Heroic Chinese xieyi ink painting for an action game. This is a continuous FIELD extending out of both left and right edges, with fully transparent air above and between the upper stems, NOT a few isolated decorative plant icons. The whole lower 25% of the canvas is a continuous interwoven dark mass of broad leaves, watercolor shapes and grounded stalks cropped by the bottom edge. Moving across: a medium sweeping patch, an open low swale, dense lit cream-and-ochre plumes tilting right at several angles, a hollow, and a dramatic dark clump reaching diagonally over pale rear grasses. Coherent wind, visibly different silhouettes; a dozen to two dozen foreground stems of different lengths and depth, their lower portions merge into thick shadow, shorter leaves fill the spaces. Warm lit middle rank in buff, honey and flax, closest leaves in olive ink and deep sepia brushed silhouettes. Large calm blocks of wash, only a few detailed plumes, layered overlaps and beautiful rhythm, low noise, clean alpha. Whole rooted band painted as ONE composition. No sky, mountains, path, lettering, actors, pots, boxes, white sheet or borders. Compatible left/right edges of approximately the same height and mass for joining. Extra-wide, true transparent background.

**valley_understory.png · 林下植被**

> Production prop sheet, 3 equal columns x 2 equal rows, six independent Chinese xieyi ink-and-wash landscape vignettes on TRUE transparent alpha. Each is a very wide LOW cluster of vegetation and rocks side-viewed on an unseen mountain slope, all six entirely isolated from each other with generous padding. Stylized painterly foliage in warm sage green, umber, blue grey and pale flax on detached craggy mossy bed, two or three broad ink values, some irregular negative spaces, no grain, no uniform tiny speckles. Upper row left: mossy slate outcrop with a windblown low pine spreading LEFT from a crevice; center: low arching bamboo thicket with long expressive leaves; right: group of uneven dark evergreen saplings with broad flattened needle masses, one exposed ochre rock. Lower row left: a bank of golden fern fronds, creepers and gray rounded stones; center: a low sprawling sage-green shrub and several rust-colored broad leaves rooting into irregular slate; right: stream-bank low rushes, water grass and two mossed stones. Paint as connected miniature landscapes, some rich masses and some gaps, NOT pots or plant specimens. View at foot level, no aerial isometric perspective, every cluster's bottom should blend irregularly into the terrain rather than float on a heavy oval base. No soil cutaway or floating islands, absolutely no sky, floor, white sheet, text, numbers or panels. Wide 3:1 canvas with six evenly arranged cells. An artist's confident large brush shapes should read at 100 px, avoid etching or fine grass noise.

**valley_moss_ledge.png · 苔岸与岩隙**

> Production game environment TRANSPARENT CUTOUT, panoramic 3:1 continuous side elevation ribbon for the lip of a Chinese mountain trail. A long, uninterrupted handpainted band of moss-covered slate, low native summer grass, rooted tufts of fern and rounded low shrubs growing out of the ROCK FACE. Sichuan mountain brush painting: bold clean Chinese 大写意 pigment shapes, horizontal broad drybrush and large wet celadon / olive-grey washes over pale broken stone, rusty tan grass and a few confident dark cool ink shadows under ledge. Paint a winding horizontal rhythm of thicker mats, exposed stratified rock, small rock pockets full of plants and open gaps where the grey shale shows. Naturalistic shape design, organic irregular silhouettes; no repeated icons. Side elevation: top edge (ranging 23%-36% canvas height) is the grassy WALKING SURFACE with ONLY small irregular wisps and low shrub tips over it, seen against fully TRANSPARENT AIR. Most visual weight is BELOW the walking surface on the near vertical face of the ledge, dark earth clefts near the lip, broader flat mossy rock planes lower down. Pigment and opacity dissolve organically to complete transparency by bottom edge of the image. Continuous left to right to both canvas edges, match both edges. All marks belong to the continuous hillside. NOT isolated rocks or plant pots, no trees sticking up, no reeds, no people, no sky or distant view or floor or text. Real alpha top and bottom. Paint visually broad shapes; deliberate quiet spaces, no stipple, no paper texture, no random flecks or tiny dense details. Wide landscape output, palette subdued grey moss, dusty sage, soft olive, warm limestone. Understated landscape behind a black silhouette. No framing.

**valley_fern_bank.png · 山脚林缘**

> A production foreground CUTOUT for a Chinese xieyi ink-wash 2D side-scrolling action game, very wide panoramic 3:1 strip on REAL TRANSPARENT ALPHA. Side-on eye-level view into the undergrowth of a MOIST SHADED WOODED MOUNTAIN in Zhejiang. The vegetation must unmistakably read as FOREST FERNS AND DWARF BAMBOO. No grain field, no wheat, no pampas, NO SILVERGRASS NO REEDS NO FLOWERS OR SEEDHEADS whatsoever, no thin plumes or lit beige grasses. Big iconic silhouettes, assertive sweeping xieyi ink brush: one low bank of broad arching fern fronds with FEW big triangular paired leaflets, a hollow with mossy stones, large pointed lance-shaped bamboo leaves hanging diagonally from a short angled green cane still attached to its root, a low cluster of broad wild leaves, more open space, a bolder near fern and root. Natural irregular spacing, different heights, plants intergrown into low rocks/roots, never separate specimen charts. Largely OPEN upper two thirds. Lowest vegetation only at some stretches, peak around one third from top in 2 places. Connected but irregular bottom edge of grounded deep muted ink-teal shadow leaves and rock cropped by bottom edge. Restrained grey celadon, damp olive, smoky deep ink; very little pale yellow-green backlight on rim. Wet, loaded brush strokes, quiet pigments in wide flat masses, clean transparent air, no detailed linework, grain or white outlines. Strongly stylized ancient Chinese landscape, clear rooted shapes even at 100px height; keep left and right edge roughly same low height to enable joining. No sky, ribbons, landscape behind, lettering, paper ground, scene border, people. Do not fill with blade grass, ears or feathers. Real transparent asset.

**valley_sedge_bank.png · 溪岸**

> A very wide low horizontal fringe of a rocky freshwater BROOK in the subtropical hills of Zhejiang. Side view, TRANSPARENT game foreground CUTOUT, panorama 3:1. A few wet rounded irregular slate and river pebbles nearly buried along the bottom rim, a flat exposed mud pocket in between, low tawny grey-green moss, a small swath of short emerald water sedge leaves beside one stone, some dark heart-shaped damp leaves springing from a crack, bare pebbles again, a tuft of jointed seedless green rush blades, two flat low rocks with soft reflections in a small area. Absolutely NO seedheads, grass flowers, wheat, beige stalks, golden tufts, pampas plumes, grain fields or trunks. Crucially there should be very little rendered mass; transparent air across most of the image. Uneven, asymmetrical bank: bare stony breaks between rooted plants; strong different grouped silhouettes on either side, both outer edges low in value and height for blending. Bold strong Chinese freehand 大写意 ink, black-green marks and pale blue-grey stone with controlled soft wet pigment inside the silhouettes. Land forms apart from the river-edge trim should be transparent; no scene, backdrop, sky or horizon; NO backdrop of water or mountains. Broad low rock and leaf shapes in three values, NO tiny speckles or evenly spaced individual plants. Landscape quiet enough for extended side scrolling at mobile scale. No text or decorative borders.

</details>
