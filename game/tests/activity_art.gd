extends SceneTree

const Art := preload("res://scripts/world/inmate_art.gd")


func _initialize() -> void:
	var checked := 0
	for kind in ["Navigator", "Smuggler"]:
		for action in Art.ACTIONS:
			var first := Art.action_pose(kind, action, 0, 0).get_image()
			var last := Art.action_pose(kind, action, 11, 0).get_image()
			if first.get_used_rect().size.y < 100:
				push_error("Missing %s %s" % [kind, action])
				quit(1)
				return
			if action not in ["carry", "library"] and first.get_data() == last.get_data():
				push_error("Static action %s %s" % [kind, action])
				quit(1)
				return
			checked += 1
		for facing in ["front", "side", "back"]:
			for frame in Art.WALK_FRAMES + 1:
				var picture := Art.action_pose(kind, "carry", 0, frame, facing).get_image()
				if picture.get_used_rect().size.y < 100:
					push_error("Incomplete cargo frame %d" % frame)
					quit(1)
					return
				checked += 1
	print("PASS activity and carrying poses ", checked)
	quit(0)
