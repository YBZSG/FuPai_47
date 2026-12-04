class_name StoryArt
extends RefCounted

const MARKET := preload("res://assets/art/story/ningcun_market.png")
const BAMBOO := preload("res://assets/art/story/bamboo_path.png")
const FOOTPRINTS := preload("res://data/story/PortraitFootprints.gd")
const STILL_FOR_ACTION := {"porter_thanks": "porter", "traveler_depart": "traveler_stride"}
# Each drawing has its own transparent border. Anchors mark the body's horizontal axis and the visible sole.
const SHEETS := [
	[preload("res://assets/art/story/travelers.png"),
		["traveler", "grandfather", "boy", "hermit", "boatman", "child"],
		[Vector2(.500,.940), Vector2(.627,.974), Vector2(.438,.962), Vector2(.514,.983), Vector2(.520,.989), Vector2(.478,.974)]],
	[preload("res://assets/art/story/townsfolk.png"),
		["porter", "pole", "chief", "shop", "steward", "driver"],
		[Vector2(.549,.977), Vector2(.527,.977), Vector2(.475,.983), Vector2(.572,.991), Vector2(.493,.993), Vector2(.500,.995)]],
	[preload("res://assets/art/story/harbour_folk.png"),
		["deckhand", "shore_neighbor", "night_shopkeeper"],
		[Vector2(.552,.988), Vector2(.576,.988), Vector2(.522,.988)]],
	[preload("res://assets/art/story/traveler_gestures.png"),
		["traveler_grain", "traveler_leaf", "traveler_guard", "traveler_stride", "traveler_map", "traveler_ask"],
		[Vector2(.517,.940), Vector2(.485,.940), Vector2(.521,.940), Vector2(.558,.940), Vector2(.518,.940), Vector2(.466,.940)]],
	[preload("res://assets/art/story/village_gestures.png"),
		["boy_point", "grandfather_wait", "hermit_fan", "porter_point", "steward_dispatch", "boatman_guide"],
		[Vector2(.511,.962), Vector2(.600,.974), Vector2(.693,.981), Vector2(.514,.977), Vector2(.578,.987), Vector2(.517,.987)]],
	[preload("res://assets/art/story/road_gestures.png"),
		["pole_bar", "chief_beckon", "night_shopkeeper_whisper", "driver_rope", "shop_cake", "shore_neighbor_call"],
		[Vector2(.542,.976), Vector2(.538,.981), Vector2(.532,.987), Vector2(.444,.987), Vector2(.576,.989), Vector2(.583,.983)]],
]
static func portrait(id: String, pose: String = "") -> AtlasTexture:
	var key := id if pose.is_empty() else id + "_" + pose
	key = STILL_FOR_ACTION.get(key, key)
	for sheet: Array in SHEETS:
		var names: Array = sheet[1]
		var frame := names.find(key)
		if frame < 0: continue
		var image := AtlasTexture.new()
		image.atlas = sheet[0]
		var cell := image.atlas.get_size() / Vector2(3, names.size() / 3.0)
		image.region = Rect2(Vector2(frame % 3, floori(frame / 3.0)) * cell + Vector2.ONE, cell - Vector2(2, 2))
		image.filter_clip = true
		image.set_meta(&"standing_anchor", sheet[2][frame])
		image.set_meta(&"foot_x", FOOTPRINTS.STILL_FOOT_X[key])
		return image
	assert(false, "未配置的剧情立绘 " + key)
	return null

static func frames_for(id: String, pose: String) -> SpriteFrames:
	if not pose.is_empty():
		return load("res://assets/art/story/portrait_animations/%s_%s.tres" % [id, pose]) as SpriteFrames
	var frames := SpriteFrames.new()
	frames.add_frame(&"default", portrait(id))
	return frames
