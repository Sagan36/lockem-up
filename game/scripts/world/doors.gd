extends "res://scripts/world/map_part.gd"


func _make_door_node(center: Vector2, vertical: bool, access: String, span: float) -> Node2D:
	var root := _DrawLayer.new()
	root.position = center if vertical else center + Vector2(0, 17)
	var axis := Vector2.DOWN if vertical else Vector2.RIGHT
	var lift := Vector2(-13, -11) if vertical else Vector2(0, -38)
	root.set_meta("slide", axis * span)
	var from := -axis * span * 0.5
	var to := -from
	var fixed := access == "fixed"
	var passage := access == "passage"
	root.draw_cb = func(c: Node2D) -> void:
		c.draw_line(from, to, Color("241b16"), 9.0)
		c.draw_line(from - Vector2(0, 2), to - Vector2(0, 2), Color("8a755b"), 2.0)
		if not fixed:
			_draw_iron(c, from, from + lift, 7.0)
			_draw_iron(c, to, to + lift, 7.0)
			for i in range(5, int(span) - 5, 10):
				var at := from + axis * i
				c.draw_line(at + Vector2(-3, 3), at + Vector2(3, -3), Color("b8864780"), 2.0)

	var leaf := _DrawLayer.new()
	leaf.name = "Leaf"
	leaf.visible = not passage
	leaf.draw_cb = func(c: Node2D) -> void:
		var left := from + axis * (0.0 if fixed else 4.0)
		var right := to - axis * (0.0 if fixed else 4.0)
		c.draw_colored_polygon(
			PackedVector2Array([left, right, right + lift, left + lift]), Color("1f17144f")
		)
		for i in range(4, int(left.distance_to(right)), 8):
			var base := left + axis * i
			_draw_iron(c, base, base + lift, 4.2)
		for height in [0.12, 0.54, 0.96]:
			_draw_iron(c, left + lift * height, right + lift * height, 4.0)
		if not fixed:
			var latch := axis * (span * 0.30) + lift * 0.5
			var plate := Rect2(latch - Vector2(4, 6), Vector2(8, 12))
			c.draw_rect(plate, Color("61574b"))
			c.draw_rect(plate, INK, false, 1.3)
			var status := Color("bd6044") if access == "restricted" else Color("daab67")
			c.draw_circle(latch, 1.8, status)
	root.add_child(leaf)
	return root


func _draw_iron(canvas: Node2D, a: Vector2, b: Vector2, width: float) -> void:
	canvas.draw_line(a, b, INK, width, true)
	canvas.draw_line(a - Vector2(1, 0), b - Vector2(1, 0), Color("746657"), 1.0, true)


func update_props(open_doors: Array, panel: String) -> void:
	if open_doors != world.previous_doors:
		for id_var in world.door_nodes:
			var door_id: String = str(id_var)
			var is_open := door_id in open_doors
			for cell in world.door_cells[door_id]:
				world.sight_grid[cell] = int(not is_open)
			for node_var in world.door_nodes[door_id]:
				var node: Node2D = node_var
				var leaf: Node2D = node.get_node("Leaf")
				if leaf.visible == is_open:
					leaf.visible = not is_open
					# Slide a separate visual copy so collision and visibility update immediately.
					if is_open:
						var slide := _DrawLayer.new()
						slide.draw_cb = leaf.draw_cb
						node.add_child(slide)
						slide.show()
						var tween := slide.create_tween().set_parallel()
						(
							tween
							. tween_property(slide, "position", node.get_meta("slide"), 0.26)
							. set_trans(Tween.TRANS_QUAD)
							. set_ease(Tween.EASE_OUT)
						)
						tween.tween_property(slide, "modulate:a", 0.0, 0.26)
						tween.chain().tween_callback(slide.queue_free)
		world.previous_doors = open_doors.duplicate()
		world.light_cache_dirty = true
		world.cone_layer.queue_redraw()
	if panel != world.previous_panel and world.panel_sprite:
		var key := "panel_" + panel
		if world.assets.props.has(key):
			world.panel_sprite.texture = world.assets.props[key]
		world.previous_panel = panel
