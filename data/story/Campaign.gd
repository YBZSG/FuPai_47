class_name Campaign
extends RefCounted

const IDS := ["valley", "bridge", "stockade", "lantern", "watergate", "beacons"]
const TITLES := ["竹溪试锋", "桥头行", "木栅听风", "灯下折锋", "渡口归舟", "江上留一拍"]
const PLACES := ["竹溪山径", "官道桥头", "西山木寨", "夜城回廊", "永昌堡渡口", "永昌堡外桥头"]
const PLATES := [0, 1, 2, 3, 4, 4]
const REWARDS := ["竹叶符", "护心符", "听风符", "续势符", "归舟符", "守望符"]
const REWARD_DETAILS := [
	"隐士折下的那枝竹，记着你在溪边学会的第一拍。",
	"每次挑战，护心符替你挡下第一次伤害。",
	"听风符让「极」的判定窗口向前、向后各放宽 10 毫秒。",
	"断连后，保留原有连击加成的一半。",
	"桥下的船家伸手一拉，归人上了船。",
	"渡口的灯一直亮着。最后一拍，留给身后的人。"
]
static var seal_prints: Array[Texture2D] = [
	preload("res://assets/art/seals/bamboo.svg"), _ability_print(0), _ability_print(1),
	_ability_print(2), preload("res://assets/art/seals/homeward_boat.svg"), preload("res://assets/art/seals/watchfire.svg")
]
const ENTRIES := [
	["宁村的灯", "嘉靖三十七年（1558），宁村所遭倭寇围攻，所城失守。宁村汤公庙在嘉靖七年已有记载。\n\n祖孙在集市失散、乡邻以船接走男孩和阿公教的四拍步子，都是本作创作。\n\n据《明世宗实录》卷四百七十四、中国非物质文化遗产网《温州宁村汤和信仰》。"],
	["桥头的粮担", "外县仓拨来的粮，一半留给受灾的人家，一半要送往永昌堡。三名挑担人重新上桥，几只破袋留下的泥印却朝西山去了。"],
	["木栅后的粮车", "赶车人惦记下一站等车的乡亲。少年帮他解开同伴，约他们回桥头报平安，自己沿着粮车的去向追到夜城后门。"],
	["灯下的无题海图", "短刀客从侧门脱身，案上留下无题海图。转运粮记旁，新添的墨线绕进内河，圈住永昌堡水门。圈旁两个字——明夜。少年小时候随阿公坐船经过英桥里，认得那道弯。"],
	["英桥里的永昌堡", "永昌堡由当地乡人筹资合建，1558 年开建，次年建成，与宁村所、永兴堡互为策应。\n\n本作借这段联防历史，写守门管事递急报、外县粮船卸粮后折回接人的故事。\n\n据温州博物馆《永昌堡》。"],
	["两盏船灯", "抗倭期间永昌堡未被攻破。故事中的交锋发生在堡外桥头，火起在远岸，水门与堡墙安然。\n\n本地船在桥下等，外县粮船也折回了。少年停在第三拍，等那个在糕铺前见过的孩子一起走。"]
]
const INTROS := [
	"离开宁村五六年，阿公教的步子已练进刀里。少年踏上溪石，一柄折扇在前头拦住了他。",
	"山下的官道静得出奇。外县送粮的挑担人都挤在桥头，对面一根横杆拦住了去路。",
	"从破粮袋上撕下的布沾着山泥。过了西山木栅，棚下果然压着几袋粮。",
	"府里转来的倭警告示已贴上夜街。赶车人说，粮车从后门进去，那里有个短刀客接应。",
	"天刚亮，少年赶到英桥里的永昌堡。无题海图上的墨线圈住水门，旁边写着「明夜」。给倭寇探路的骑马头目已到了堡外。",
	"宁村所、永兴堡接到急报，官军和乡勇在外围接防。堡墙与水门完好，远岸火起。粮船循灯靠近，给倭寇探路的骑马头目追到了堡外桥头。"
]

static func _ability_print(index: int) -> AtlasTexture:
	var print_texture := AtlasTexture.new()
	print_texture.atlas = ValleyArt.FLOWERS
	print_texture.region = ValleyArt.strip_region(ValleyArt.FLOWERS,index)
	print_texture.filter_clip = true
	return print_texture

static func chart(path: String) -> Dictionary:
	var json := JSON.new()
	var error := json.parse(FileAccess.get_file_as_string(path))
	assert(error == OK, "%s 第 %d 行：%s" % [path, json.get_error_line(), json.get_error_message()])
	return json.data as Dictionary

static func path_for(chapter: int) -> String:
	return "res://data/charts/%s.json" % IDS[chapter]

static func arranged_path_for(chapter: int) -> String:
	return "user://chapter_charts/%s.json" % IDS[chapter]

static func playable_path_for(chapter: int) -> String:
	var path := arranged_path_for(chapter)
	if FileAccess.file_exists(path):
		var result := ChartReader.read(path)
		if result["errors"].is_empty() and accepts_arrangement(result["document"].data, chapter):
			return path
		push_warning("第 %d 关的本机谱面不可用，已载入内置谱面。" % (chapter + 1))
	return path_for(chapter)

static func accepts_arrangement(data: Dictionary, chapter: int) -> bool:
	return data.get("song_id") == IDS[chapter] and data.get("stage_profile", IDS[chapter]) == IDS[chapter] and not data.has("runner_motion")

static func landscape_path(chapter: int) -> String:
	if chapter == 0:
		return "res://assets/art/story/bamboo_path.png"
	return "res://assets/art/campaign/%s_paper.png" % IDS[chapter]
