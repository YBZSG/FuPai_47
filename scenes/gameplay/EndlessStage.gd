class_name EndlessStage
extends Node

const STAGE := preload("res://scenes/gameplay/GameStage.tscn")
var score := EndlessScore.new()
var chapters: Array[GameStage] = []
var active: GameStage

func _ready() -> void:
	score.prepare()
	for chapter in Campaign.IDS.size():
		var stage := STAGE.instantiate() as GameStage
		stage.chapter_index=chapter
		GameManager.chapter=chapter
		var start := score.start_at(chapter,0)
		stage.endless_range=Vector2(start,start+EndlessScore.LENGTH_MS)
		add_child(stage)
		stage.set_endless_active(false)
		chapters.append(stage)
	Conductor.section_changed.connect(_enter_section)
	Conductor.beat_changed.connect(_on_beat)
	Conductor.play_endless(score,GameManager.audio_offset_ms)

func _enter_section(index: int,chapter: int) -> void:
	var previous := active
	active=chapters[chapter]
	GameManager.chapter=chapter
	if previous:
		previous.set_endless_active(false)
		active.judge_engine.continue_performance(previous.judge_engine,previous.endless_range.y,active.endless_range.x)
		active.player.is_fever=active.judge_engine.is_fever_active
		# The chapter will play its other excerpt on the next lap. Prepare it off screen.
		var next_start := score.start_at(previous.chapter_index,previous._laps+1)
		previous.endless_range=Vector2(next_start,next_start+EndlessScore.LENGTH_MS)
		previous._reset_notes.call_deferred(next_start)
	active._laps=index/Campaign.IDS.size()
	active.set_endless_active(true)

func _on_beat(_index: int,beat: int) -> void:
	active.hud.on_beat(beat)
