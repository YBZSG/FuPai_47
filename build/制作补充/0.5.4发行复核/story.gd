extends SceneTree
var errors:=0

func _initialize() -> void:
	run.call_deferred()

func run() -> void:
	var args:=OS.get_cmdline_user_args()
	var out_dir:String=args[0]
	var source_voice_dir:String=args[1]
	DirAccess.make_dir_recursive_absolute(out_dir)
	var manager=root.get_node("GameManager")
	var save=root.get_node("SaveManager")
	change_scene_to_file("res://scenes/loading/Boot.tscn")
	await scene_changed
	save.has_story=true
	save.village_learned=true
	var results:=[]
	var verified_lines:=0
	for entry in [[3,"ch3_lantern_intro","night_shopkeeper",[1,3]],[4,"ch4_watergate_intro","shop",[0]],[5,"ch5_beacons_intro","shore_neighbor",[2]]]:
		var expected:String=entry[1]
		print("Loading story stage ", expected)
		manager.chapter=entry[0]
		manager.current_chart_path="res://data/charts/"+["","","","lantern","watergate","beacons"][entry[0]]+".json"
		manager.replay_story_once=true
		var scene_file=load("res://scenes/gameplay/GameStage.tscn")
		print("Loaded ", scene_file)
		change_scene_to_packed(scene_file)
		await scene_changed
		var story
		for tick in 4500:
			await process_frame
			if not current_scene or current_scene.scene_file_path!="res://scenes/gameplay/GameStage.tscn":continue
			story=current_scene.story
			if is_instance_valid(story) and story.cutscene_id==expected:break
		if not is_instance_valid(story) or story.cutscene_id!=expected:
			push_error("Failed to load "+expected)
			quit(1);return
		for line_index in entry[3]:
			while story.line_index<line_index:
				story.advance()
				await process_frame
			var slot=story.right
			var take=story.voice.stream
			var voice_name="%s_%02d.ogg"%[expected,line_index+1]
			var ref=AudioStreamOggVorbis.load_from_file(source_voice_dir.path_join(voice_name))
			var matches:bool=take.packet_sequence.packet_data==ref.packet_sequence.packet_data
			if not matches or not story.voice.playing or slot.get_meta("portrait")!=entry[2] or not slot.visible:
				push_error("Wrong voice or portrait on "+voice_name)
				errors+=1
			verified_lines+=1
			var cels:={}
			for i in 145:
				await RenderingServer.frame_post_draw
				if cels.has(slot.frame):continue
				cels[slot.frame]=true
				var name2="%s-%d-cel%d"%[entry[2],line_index+1,slot.frame]
				root.get_texture().get_image().save_png(out_dir+"/"+name2+".png")
				var cel=slot.sprite_frames.get_frame_texture(slot.animation,slot.frame)
				var item={"scene":expected,"speaker":story.speaker.text,"line":line_index+1,"role":slot.get_meta("portrait"),"pose":slot.get_meta("pose"),"cel":slot.frame,"atlas":cel.atlas.resource_path,"voice":take.resource_path,"exact_voice":matches,"seconds":take.get_length(),"image":name2}
				results.append(item)
				print("PORTRAIT ",JSON.stringify(item))
	if verified_lines!=4:errors+=1
	var f:=FileAccess.open(out_dir+"/story.json",FileAccess.WRITE)
	f.store_string(JSON.stringify(results,"\t"));f.close()
	print("STORY_DONE ",results.size()," errors=",errors)
	quit(1 if errors else 0)
