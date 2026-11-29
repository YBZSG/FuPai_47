class_name Campaign
extends RefCounted

const IDS := ["valley", "bridge", "stockade", "lantern", "watergate", "beacons"]
const TITLES := ["竹溪试锋", "桥头行", "木栅听风", "灯下折锋", "渡口归舟", "江上留一拍"]
const PLACES := ["白日山野", "桥头村落", "山间木寨", "夜城回廊", "白日水乡", "战火水乡"]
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
	["乡人为何记得汤和", "明初汤和奉命沿海设防，温州宁村所也在其中。当地乡人后来以祭祀记念守海之功与倭难中的亡者。\n\n村口长辈教的四拍，是故事里这户人家自己的步子：第一步，第二步，留一拍，再等人跟上。\n\n资料：中国非物质文化遗产网《汤和信俗》。"],
	["桥头的粮担", "桥上的横杆抬起，挑担人重新排好队。被夺走的粮袋上沾着山泥，脚印一直朝木寨去。"],
	["木栅后的空拍", "寨主扬刀很早，刀风却迟了半拍。少年记住木板的回响，等那一声落下再收刀。"],
	["灯下的纸卷", "廊柱后闪过一道短影。案上摊着一卷海图，灯芯晃了两下，脚步声已经穿过厅门。"],
	["一座由乡人合建的堡", "嘉靖年间，王叔果、王叔杲倡建永昌堡，乡人筹资合力筑成。故乡的门里有人备舟，桥下伸来的那只手，少年一直记得。"],
	["堡里的水门", "永昌堡的街与河相间，水门让船只穿行。夜里仍有人守在渡口，把邻人一个个接上船。最后那一拍，留给身后的人。"]
]
const INTROS := [
	"小的时候，长辈教你踏步。咚、咚，第三拍停一下，第四拍再落脚。\n今日再到竹溪，隐士折下一枝青竹，等你跟上。",
	"桥头的粮担被横杆拦住。接住投来的石子，朝桥上那人出招。",
	"粮袋旁的泥印通向山寨。木栅上有人扬刀，刀尖碰到你的那一拍才出手。",
	"短刀客绕过廊柱。看清他换手的方向，跟着灯影穿过厅堂。",
	"白日归乡，桥下停着一叶船。过水门后，敌将已经等在河街尽头。",
	"夜里再过同一座桥。船在接人，远岸起火。前两拍交锋，留出第三拍，第四拍收招。"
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
