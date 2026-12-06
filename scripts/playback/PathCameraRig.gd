class_name PathCameraRig
extends Node

## Camera framing depends on a sampled trajectory, independent of stage and terrain classes.
@export_range(0,3000,50) var lookahead_ms := 1000.0
@export_range(0.5,30,0.5) var follow_response := 9.0
@export_range(-0.4,0.4,0.01) var headroom_ratio := 0.15
var position_sampler: Callable
var stable_anchor := false
var center := Vector2.ZERO
var _framing := Vector2.ZERO
var _initialized := false
var _last_ms := -1.0

func configure(sampler: Callable) -> void:
	position_sampler = sampler
	_initialized = false
	_last_ms = -1

func target_at(ms: float, viewport_size: Vector2, anchor: float, vertical_offset: float = 0.0) -> Vector2:
	var current: Vector2 = position_sampler.call(ms)
	var ahead: Vector2 = position_sampler.call(ms+lookahead_ms)
	var offset := ahead-current
	if stable_anchor:
		var facing := -1. if offset.x < -.01 else 1.
		return current+Vector2(facing*viewport_size.x*(.5-anchor),clampf(offset.y*.25,-viewport_size.y*.08,viewport_size.y*.08)-viewport_size.y*headroom_ratio+vertical_offset)
	var room := viewport_size*clampf(0.5-anchor,0,0.4)
	# Bound anticipation so fast or sharp turns keep the player in view.
	var factor := maxf(absf(offset.x)/maxf(1,room.x),absf(offset.y)/maxf(1,room.y))
	if room == Vector2.ZERO: offset = Vector2.ZERO
	elif factor > 1: offset /= factor
	return current+offset+Vector2(0,-viewport_size.y*headroom_ratio+vertical_offset)

func follow(ms: float, viewport_size: Vector2, anchor: float, delta: float, vertical_offset: float = 0.0, extra_offset: Vector2 = Vector2.ZERO) -> Vector2:
	var target := target_at(ms,viewport_size,anchor,vertical_offset)+extra_offset
	var player_position: Vector2 = position_sampler.call(ms)
	if not _initialized or ms < _last_ms or absf(ms-_last_ms) > 1500:
		_framing = target-player_position
	else:
		var weight := 1.0-exp(-follow_response*maxf(0,delta))
		_framing = _framing.lerp(target-player_position,weight)
	# Base translation has no pursuit lag. Only composition is smoothed.
	center = player_position+_framing
	var margin := viewport_size*0.4
	center = center.clamp(player_position-margin,player_position+margin)
	_initialized = true
	_last_ms = ms
	return center

func seek(ms: float, viewport_size: Vector2, anchor: float, vertical_offset: float = 0.0) -> Vector2:
	_initialized = false
	return follow(ms,viewport_size,anchor,0,vertical_offset)

static func anchor_at(ms: float, segments: Array, chapter: int, bias := 0.) -> float:
	var anchor := 0.25
	for segment: Dictionary in segments:
		var start := float(segment["start_ms"])
		if ms < start: break
		var target := float(segment["camera_anchor_x"])
		anchor = lerpf(anchor, target, smoothstep(start, start+800., ms)) if chapter == 2 and start > 0. else target
	return clampf(anchor + bias, 0.14, 0.42)
