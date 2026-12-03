class_name FigureOutline
extends RefCounted

static func attach(paint: ShaderMaterial, width := 1.65) -> void:
	var stroke := ShaderMaterial.new()
	match paint.shader.resource_path.get_file():
		"CreekTravelerInk.gdshader":
			stroke.shader = preload("res://scenes/gameplay/CreekFigureOutline.gdshader")
		"CampaignTailoredFigure.gdshader":
			stroke.shader = preload("res://scenes/gameplay/CampaignTailoredOutline.gdshader")
		"CampaignMountedFigure.gdshader":
			stroke.shader = preload("res://scenes/gameplay/CampaignMountedOutline.gdshader")
		"CampaignFigure.gdshader", "BridgeFigureInk.gdshader":
			stroke.shader = preload("res://scenes/gameplay/CampaignFigureOutline.gdshader")
		_:
			assert(false, "No matching outline for %s" % paint.shader.resource_path)
	if paint.shader.resource_path.get_file() != "CreekTravelerInk.gdshader":
		stroke.set_shader_parameter(&"wash",paint.get_shader_parameter(&"wash"))
		stroke.set_shader_parameter(&"face_mask",paint.get_shader_parameter(&"face_mask"))
	stroke.set_shader_parameter(&"outline_width",width)
	paint.next_pass = stroke

static func set_parameter(paint: ShaderMaterial, key: StringName, value: Variant) -> void:
	paint.set_shader_parameter(key,value)
	var stroke := paint.next_pass as ShaderMaterial
	if stroke:
		stroke.set_shader_parameter(key,value)
