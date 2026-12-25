extends SceneTree

const SCENE := preload("res://scenes/cell_block.tscn")


func _initialize() -> void:
	run.call_deferred()


func run() -> void:
	var scene := SCENE.instantiate()
	root.add_child(scene)
	scene.sfx.muted = true
	var frames: Array = JSON.parse_string(
		FileAccess.get_file_as_string(OS.get_cmdline_user_args()[0])
	)
	scene.room_code = "DEMO48"
	for i in 300:
		if i % 2 == 0:
			var view: Dictionary = JSON.parse_string(frames[i % frames.size()])
			view.type = "ready" if i == 0 else "view"
			scene.apply_view(view)
		await process_frame
		if i in [120, 240, 299]:
			print(
				"FPS ",
				Engine.get_frames_per_second(),
				" static MiB ",
				OS.get_static_memory_usage() / 1048576.0,
				" draws ",
				Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME)
			)
	quit()
