class_name StoryScript
extends RefCounted

# Pose times mark the eight key drawings against the line's recording, in seconds.
const SCENES := {
	"prologue_village_intro": {
		"title": "宁村集市", "transition_caption": "", "camera_cue": "market", "ambient": "river",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "", "sfx": "market", "text": "嘉靖三十七年，十岁的男孩随阿公去过汤公庙，回程路过宁村集市。他买了两块热糕，一块自己吃，一块攥在手里留给阿公。"},
			{"speaker": "男孩", "side": "left", "portrait": "boy", "pose": "point", "pose_times": [0, 0.38, 0.69, 0.84, 0.98, 1.14, 2.91, 3.27], "cg": "", "sfx": "", "text": "阿公，快看！河边那条船要开了！"},
			{"speaker": "阿公", "side": "right", "portrait": "grandfather", "pose": "wait", "pose_times": [0, 0.56, 6.1, 7.2, 7.68, 8.6, 9.59, 10.42], "cg": "", "sfx": "steps", "text": "慢点儿，我这一步还没迈完呢。来，跟着阿公走。一、二……第三拍停一下，等等我。"},
			{"speaker": "男孩", "side": "left", "portrait": "boy", "cg": "", "sfx": "", "text": "咦？我还以为要一直往前走呢。"},
			{"speaker": "阿公", "side": "right", "portrait": "grandfather", "cg": "", "sfx": "", "text": "对喽，现在可以了。第四步，咱俩一块儿走。"},
		],
	},
	"prologue_village_lamp": {
		"title": "渡口点灯", "transition_caption": "", "camera_cue": "quay", "ambient": "river",
		"lines": [
			{"speaker": "男孩", "side": "left", "portrait": "boy", "pose": "point", "pose_times": [0, 0.38, 2.15, 2.6, 2.95, 3.44, 3.92, 4.34], "cg": "", "sfx": "board", "text": "阿公，街上糕铺都收摊了，桥下怎么才点灯呀？"},
			{"speaker": "阿公", "side": "right", "portrait": "grandfather", "cg": "", "sfx": "oar", "text": "河上还有晚归的人。船家看见这盏灯，就晓得岸上有人在等。"},
		],
	},
	"prologue_village_raid": {
		"title": "宁村失散", "transition_caption": "", "camera_cue": "alarm", "ambient": "river",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "cg_village_lamp_lost_lead", "sfx": "alarm", "text": "话音刚落，所城方向骤然响起警鼓，街上有人高喊倭寇到了城外！人潮涌上石桥，男孩手里的糕掉在桥板上，一抬头，阿公已被人群冲散。"},
			{"speaker": "乡邻", "side": "off", "portrait": "boatman", "cg": "cg_village_lamp_lost_lead", "sfx": "", "text": "娃，别愣着！快跟叔上船，往上游撤！"},
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "cg_village_lamp_lost", "sfx": "oar", "text": "小船离岸时，男孩死死盯着桥头。渡口那盏灯，还在夜色里亮着。"},
		],
	},
	"prologue_bamboo_intro": {
		"title": "山径练拍", "transition_caption": "", "camera_cue": "bamboo", "ambient": "wind",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "", "sfx": "", "text": "倭警稍缓后，他随乡亲回宁村找过一趟。旧屋还在，阿公却再也没找到。"},
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "", "sfx": "leaves", "text": "后来他跟着收留他的乡亲在上游落脚，白天干活，空下来便练刀，起手总从阿公教的那四拍练起。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "guard", "cg": "", "sfx": "fan", "text": "一、二、稳住……第四步，落刀。"},
		],
	},
	"prologue_bamboo_outro": {
		"title": "竹溪在望", "transition_caption": "第一章 · 竹溪试锋", "camera_cue": "unfold", "ambient": "wind",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "", "sfx": "fan", "text": "一晃五六年过去。这天他在竹溪边赶路，遇见了一位持扇的隐士。"},
		],
	},
	"ch0_valley_intro": {
		"title": "竹溪试锋", "transition_caption": "", "camera_cue": "creek", "ambient": "stream",
		"lines": [
			{"speaker": "隐士", "side": "right", "portrait": "hermit", "pose": "fan", "pose_times": [0, 0.35, 0.7, 2.68, 3.25, 4.4, 9.74, 10.4], "cg": "", "sfx": "fan", "text": "慢着！水底那块溪石是斜的，你再抢前半步，就得下水捞刀了。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "cg": "", "sfx": "", "text": "多谢前辈提醒。刚才是我脚比眼睛快。"},
			{"speaker": "隐士", "side": "right", "portrait": "hermit", "cg": "", "sfx": "", "text": "那就收住急气，站稳了再来。我在这块石头上等你过招。"},
		],
	},
	"ch0_valley_outro": {
		"title": "下山", "transition_caption": "下一程　官道桥头 · 桥头行", "camera_cue": "trail", "ambient": "stream",
		"lines": [
			{"speaker": "隐士", "side": "right", "portrait": "hermit", "cg": "", "sfx": "fan", "text": "你方才出刀前，第三拍总要停稳半瞬。这步子，谁教你的？"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "leaf", "pose_times": [0, 1.24, 1.42, 1.62, 1.83, 2.08, 3.38, 4.75], "cg": "", "sfx": "", "text": "我阿公。小时候我性子急，他总叫我第三拍停下来等等他。"},
			{"speaker": "隐士", "side": "right", "portrait": "hermit", "cg": "", "sfx": "", "text": "好步子。不过山下官道那帮挑粮的乡亲，平时这会儿早过桥了，今儿却连一声扁担响也没听见。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "depart", "pose_times": [0, 1.94, 4.03, 4.30, 4.57, 4.84, 5.20, 5.53], "cg": "", "sfx": "steps", "text": "山下怕是出事了。晚辈告辞，这就去桥头看看。"},
		],
	},
	"ch1_bridge_intro": {
		"title": "桥头行", "transition_caption": "", "camera_cue": "bridge", "ambient": "river",
		"lines": [
			{"speaker": "挑担人", "side": "left", "portrait": "porter", "cg": "", "sfx": "stone", "text": "行行好吧！附近好几户人家遭了倭乱揭不开锅，这米是救命的，不能抢啊！"},
			{"speaker": "拦桥恶徒", "side": "right", "portrait": "pole", "pose": "bar", "cg": "", "sfx": "board", "text": "少废话！想过桥可以，粮袋全给我留下！"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "guard", "cg": "", "sfx": "", "text": "大叔往后站，这桥我来开。"},
		],
	},
	"ch1_bridge_outro": {
		"title": "桥上的粮担", "transition_caption": "下一程　西山木寨 · 木栅听风", "camera_cue": "porters", "ambient": "river", "line_film": "bridge_film",
		"lines": [
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "grain", "pose_times": [0, 1.6, 2.15, 2.82, 4.73, 5.74, 7.04, 7.49], "cg": "", "sfx": "cloth", "text": "大叔，散落的袋子我帮您扶正了。咦，袋口这枚仓印，我在这边没见过。"},
			{"speaker": "挑担人", "side": "right", "portrait": "porter", "pose": "thanks", "pose_times": [0, 0.23, 0.47, 0.79, 1.14, 1.62, 4.18, 6.19], "cg": "", "sfx": "", "text": "多亏小哥搭手！这是外县官仓特拨过来救急的，一半留给附近遭灾的乡亲，剩下的还要赶送永昌堡。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "ask", "pose_times": [0, 0.28, 0.6, 0.89, 1.4, 1.76, 1.99, 2.34], "cg": "", "sfx": "", "text": "方才趁乱被他们抢走多少？"},
			{"speaker": "挑担人", "side": "right", "portrait": "porter", "pose": "point", "pose_times": [0, 0.32, 0.54, 0.78, 1.02, 1.22, 1.44, 1.64], "cg": "", "sfx": "", "text": "前头四五袋给拖进西山了。过了木栅就是流寇窝，山路难走得很。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "depart", "pose_times": [0, 1.05, 9.98, 10.26, 10.51, 10.75, 11.03, 11.27], "cg": "", "sfx": "steps", "text": "地上还挂着片沾泥的碎袋布，脚印一直朝山上去了。大叔你先领乡亲过桥，山上那几袋，我去追回来。"},
		],
	},
	"ch2_stockade_intro": {
		"title": "木栅听风", "transition_caption": "", "camera_cue": "stockade", "ambient": "wind",
		"lines": [
			{"speaker": "流寇寨主", "side": "right", "portrait": "chief", "cg": "", "sfx": "board", "text": "呵，顺着几片碎袋布就敢单枪匹马翻进我的木寨？胆子倒不小。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "guard", "cg": "", "sfx": "", "text": "那是救灾的口粮，把抢来的全还回去。"},
			{"speaker": "流寇寨主", "side": "right", "portrait": "chief", "pose": "beckon", "cg": "", "sfx": "blade", "text": "想要粮？先接得住我这迟半拍的弯刀再说！"},
		],
	},
	"ch2_stockade_outro": {
		"title": "木栅后的粮车", "transition_caption": "下一程　县城夜街 · 灯下折锋", "camera_cue": "drivers", "ambient": "wind",
		"lines": [
			{"speaker": "赶车人", "side": "right", "portrait": "driver", "pose": "rope", "cg": "", "sfx": "rope", "text": "多谢小哥割绳松绑！我从上游赶粮车走了两天，半路给他们扣在棚屋里……桥上那些挑担的乡亲没事吧？"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "ask", "pose_times": [0, 0.64, 3.96, 4.45, 5.38, 6.18, 6.59, 6.96], "cg": "", "sfx": "", "text": "桥已经通了，乡亲都平安。寨里剩下的这些粮，你们能抬下山吗？"},
			{"speaker": "赶车人", "side": "right", "portrait": "driver", "cg": "", "sfx": "", "text": "能！帮我把里屋那两个伙计也解开，他们熟近路。只是天黑前，已有几车粮给拖去县城夜街了，说是经后门进去，有个短刀客专门在那儿接应！"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "depart", "pose_times": [0, 2.36, 7.87, 8.13, 8.39, 8.64, 8.93, 9.17], "cg": "", "sfx": "cloth", "text": "好，你们带粮回桥头，顺道托人往下一站报个平安。夜城那几车，我接着追。"},
		],
	},
	"ch3_lantern_intro": {
		"title": "灯下折锋", "transition_caption": "", "camera_cue": "lantern", "ambient": "night",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "", "sfx": "watch", "text": "入夜，县城街巷已点起灯。铺门旁贴着府里告示：沿海多处报了倭警，朝廷已令督抚调兵转饷，各卫所与渡口正接力递信。"},
			{"speaker": "店主", "side": "right", "portrait": "night_shopkeeper", "pose": "whisper", "cg": "", "sfx": "", "text": "小哥，你是找刚才那几辆粮车？从后门拉进宅子了。方才还有个腰挂短刀的人出来探街，神色不对。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "ask", "pose_times": [0, 0.42, 0.78, 1.72, 1.98, 2.22, 2.48, 2.74], "cg": "", "sfx": "", "text": "可听见他们要把粮运去哪儿？"},
			{"speaker": "店主", "side": "right", "portrait": "night_shopkeeper", "cg": "", "sfx": "", "text": "隐约听见说，过了今夜还要运到水边，有船在那儿接应。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "guard", "cg": "", "sfx": "door", "text": "水边有船接应……多谢掌柜！我这就去后门拦住他！"},
		],
	},
	"ch3_lantern_outro": {
		"title": "无题海图", "transition_caption": "下一程　永昌堡渡口 · 渡口归舟", "camera_cue": "map", "ambient": "night",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "cg_lantern_map_lead", "sfx": "door", "text": "刀锋交错，灯影骤晃。短刀客被逼从侧门仓促脱身，案上遗落了一幅没来得及卷走的无题海图。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "cg": "cg_lantern_map", "sfx": "paper", "text": "图上标着几处转运粮记……这道新添的墨线绕进内河，尽头圈着永昌堡水门，旁边写着‘明夜’！"},
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "cg_lantern_map", "sfx": "", "text": "他一眼认出了水门外那处河湾。小时候阿公曾带他坐船经过这里，指着岸边告诉他，这一带叫英桥里。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "cg": "cg_lantern_map", "sfx": "", "text": "倭寇盯上了永昌堡水门！我得赶在天亮前把消息送到！"},
		],
	},
	"ch4_watergate_intro": {
		"title": "渡口归舟", "transition_caption": "", "camera_cue": "watergate", "ambient": "river",
		"lines": [
			{"speaker": "糕铺摊主", "side": "right", "portrait": "shop", "pose": "cake", "cg": "", "sfx": "market", "text": "小哥赶了一夜路吧？满鞋都是泥。来，先吃半块热糕垫垫，旁边这娃也正眼巴巴等蒸笼呢。你找谁，我给你指路。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "ask", "pose_times": [0, 0.35, 1.67, 2.14, 2.47, 3.08, 3.93, 4.59], "cg": "", "sfx": "", "text": "多谢掌柜。我找管水门的管事，今晚水门恐怕要出事！"},
			{"speaker": "守门管事", "side": "right", "portrait": "steward", "pose": "dispatch", "reaction": "map", "cg": "", "sfx": "paper", "text": "你就是糕铺指过来报信的小哥？我看了你画的水门弯道。府里此前已传令各处策应，如今有了准信和时辰，我立刻派人急报宁村所和永兴堡！"},
			{"speaker": "守门管事", "side": "right", "portrait": "steward", "cg": "", "sfx": "", "text": "堡里的船已开始往外接人。上游还有两条外县粮船，我叫人去问问，卸完粮能不能折回来一起渡人。"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "ask", "pose_times": [0, 0.46, 0.77, 1.1, 2.05, 2.34, 2.64, 2.94], "cg": "", "sfx": "", "text": "外县的船工，认得这边的水路吗？"},
			{"speaker": "守门管事", "side": "right", "portrait": "steward", "cg": "", "sfx": "", "text": "本地船家认得。等他们到了，认准本地船的灯跟着走便是！"},
		],
	},
	"ch4_watergate_outro": {
		"title": "跟我这盏灯", "transition_caption": "终章　永昌堡外桥头 · 江上留一拍", "camera_cue": "boat", "ambient": "river",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "cg_bridge_hand_lamp_lead", "sfx": "oar", "text": "午后，少年沿河街巡查，撞上给倭寇探路的骑马头目。他退到桥下踏板踩得一滑，幸亏渡口船家及时靠岸，一把将他拉上船。"},
			{"speaker": "外地船工", "side": "off", "portrait": "deckhand", "cg": "cg_bridge_hand_lamp_lead", "sfx": "oar", "text": "前头船家！我们是上游外县来的粮船，卸完粮还能折回来载人，夜里该认哪条船走？"},
			{"speaker": "船家", "side": "right", "portrait": "boatman", "cg": "cg_bridge_hand_lamp", "sfx": "board", "text": "认准我船头这盏灯！我先把这一船乡亲送过去，天黑再来接！"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "cg": "cg_bridge_hand_lamp", "sfx": "", "text": "夜里我跟你回来。岸上还有糕铺掌柜、那个等糕的孩子和几户乡亲没撤完，桥上那段路，我守着。"},
		],
	},
	"ch5_beacons_intro": {
		"title": "江上留一拍", "transition_caption": "", "camera_cue": "night_bridge", "ambient": "night",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "", "sfx": "oar", "text": "夜色压下，堡外远岸起火。奉调赶来的官军与本地乡勇在外围接防，堡内腾屋安置乡亲，上游粮船也循着灯火靠了岸。"},
			{"speaker": "外地船工", "side": "left", "portrait": "deckhand", "cg": "", "sfx": "oar", "text": "我这条船还能坐五六个人！刚才在桥边等的那户人家到了吗？"},
			{"speaker": "岸上乡亲", "side": "right", "portrait": "shore_neighbor", "pose": "call", "cg": "", "sfx": "", "text": "他家老人坐前一条船走了，还有两个人，我这就去喊！"},
			{"speaker": "船家", "side": "right", "portrait": "boatman", "pose": "guide", "pose_times": [0, 0.32, 0.78, 1.07, 1.51, 1.78, 3.11, 3.76], "cg": "", "sfx": "", "text": "去吧，灯就搁在船头。你们回来，照着亮处走！"},
			{"speaker": "少年", "side": "left", "portrait": "traveler", "pose": "guard", "cg": "", "sfx": "hooves", "text": "马蹄声又近了。船归你们接，桥头，我来守。"},
		],
	},
	"ch5_beacons_outro": {
		"title": "两条船都在", "transition_caption": "守 · 望", "camera_cue": "two_lights", "ambient": "river",
		"lines": [
			{"speaker": "旁白", "side": "center", "portrait": "", "cg": "cg_epilogue_two_boats_lead", "sfx": "steps", "text": "头目落马，桥头渐静。身后传来急促踉跄的脚步声，正是白天在糕铺前见过的那个孩子。"},
			{"speaker": "孩子", "side": "left", "portrait": "child", "cg": "cg_epilogue_two_boats_lead", "sfx": "", "text": "桥下在喊我上船呢，我得跑快点！"},
			{"speaker": "少年", "side": "right", "portrait": "traveler", "cg": "cg_epilogue_two_boats_lead", "sfx": "", "text": "别急，我听见了。看着脚下，拉紧我的手。一、二……"},
			{"speaker": "孩子", "side": "left", "portrait": "child", "cg": "cg_epilogue_two_boats_lead", "sfx": "", "text": "咦？怎么停下来了？"},
			{"speaker": "少年", "side": "right", "portrait": "traveler", "cg": "cg_epilogue_two_boats", "sfx": "four_steps", "text": "第三拍，等你跟上。来，第四步，咱俩一块儿走。"},
			{"speaker": "船家", "side": "off", "portrait": "boatman", "cg": "cg_epilogue_two_boats", "sfx": "oar", "text": "慢慢走，不着急。两条船都在这儿等着呢。"},
		],
	},
}

const CHAPTERS := ["ch0_valley", "ch1_bridge", "ch2_stockade", "ch3_lantern", "ch4_watergate", "ch5_beacons"]

static func get_intro_id(chapter: int) -> String:
	return CHAPTERS[chapter] + "_intro"

static func get_outro_id(chapter: int) -> String:
	return CHAPTERS[chapter] + "_outro"

static func get_scene(id: String) -> Dictionary:
	return SCENES[id]
