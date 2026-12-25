extends "res://scripts/world/map_part.gd"

const Gates := preload("res://scripts/world/doors.gd")


func _build_layout_props(doors_data: Dictionary, gates: Gates) -> void:
	for z in world.map_h:
		var line: String = str(world.layout[z])
		for x in line.length():
			var mark := line[x]
			var center := Vector2(float(x) + 0.5, float(z) + 0.5) * TILE
			var cell := (z + 1) * (world.map_w + 2) + x + 1
			world.sight_grid[cell] = int(
				mark in "#XFU " or (doors_data.has(mark) and doors_data[mark].access != "passage")
			)
			match mark:
				"=", "|":
					var fence := gates._make_door_node(center, mark == "|", "fixed", TILE)
					world.entities_layer.add_child(fence)
					if mark == "=":
						world.inmate_grilles.append(fence)
				"X":
					if world.furnishings.has(Vector2i(x, z)):
						world._place_fixture(center, world.furnishings[Vector2i(x, z)])
					else:
						world._add_sprite(
							world.assets.props["crate"],
							center,
							Vector2(TILE * 0.96, TILE * 0.96),
							12
						)
				"P":
					world.panel_sprite = world._add_sprite(
						world.assets.props["panel_idle"],
						center,
						Vector2(TILE * 0.92, TILE * 0.92),
						14
					)
				"Q":
					if (
						(x == 0 or line[x - 1] != "Q")
						and (z == 0 or str(world.layout[z - 1])[x] != "Q")
					):
						world.boat_sprite = world._add_sprite(
							world.assets.props["boat"],
							Vector2(float(x) + 2.0, float(z) + 1.0) * TILE,
							Vector2(TILE * 4.0, TILE * 2.0),
							12
						)
				"T", "K", "L", "F", "U", "O":
					if x == 0 or line[x - 1] != mark:
						var end := x + 1
						while end < line.length() and line[end] == mark:
							end += 1
						_build_furniture_run(x, z, end - x, mark)

			if doors_data.has(mark):
				var def: Dictionary = doors_data[mark]
				var door_id := str(def.id)
				world.door_cells[door_id].append(cell)
				var access := str(def.access)
				var vertical: bool = (
					(z > 0 and str(world.layout[z - 1])[x] == mark)
					or (z + 1 < world.map_h and str(world.layout[z + 1])[x] == mark)
				)
				var above: String = str(world.layout[z - 1]) if z > 0 else ""
				if (
					(vertical and x < above.length() and above[x] == mark)
					or (not vertical and x > 0 and line[x - 1] == mark)
				):
					continue
				var length := 1
				if vertical:
					while z + length < world.map_h:
						var row: String = world.layout[z + length]
						if x >= row.length() or row[x] != mark:
							break
						length += 1
				else:
					while x + length < line.length() and line[x + length] == mark:
						length += 1
				var axis := Vector2.DOWN if vertical else Vector2.RIGHT
				var gate_center := center + axis * TILE * (length - 1) * 0.5
				var door := gates._make_door_node(gate_center, vertical, access, TILE * length)
				world.entities_layer.add_child(door)
				world.door_nodes[door_id].append(door)


func _build_furniture_run(x: int, z: int, width: int, mark: String) -> void:
	var pos := Vector2(float(x) + float(width) * 0.5, float(z) + 0.5) * TILE
	var w := float(width) * TILE
	match mark:
		"O":
			world._add_sprite(world.assets.props["bed"], pos, Vector2(w * 0.95, TILE * 1.84), 11)
		"T":
			var study_table := x > 0 and str(world.layout[z])[x - 1] == "b"
			var table: Texture2D = world.assets.props[
				"office_desk" if study_table else "canteen_table"
			]
			world._add_sprite(
				table, pos, Vector2(w * 0.98, TILE if study_table else TILE * 1.38), 11
			)
		"K":
			world._add_sprite(
				world.assets.props["canteen_counter"], pos, Vector2(w * 0.98, TILE * 1.12), 11
			)
		"L":
			world._add_sprite(
				world.assets.props["office_desk"], pos, Vector2(w * 0.96, TILE * 0.98), 11
			)
		"F":
			world._add_sprite(
				world.assets.props["bookshelf"], pos, Vector2(w * 0.96, TILE * 0.88), 11
			)
		"U":
			for i in width:
				var at := Vector2(x + i + 0.5, z + 0.27) * TILE
				world._add_sprite(
					world.assets.props["locker"], at, Vector2(TILE * 1.27, TILE * 1.55), 11
				)


func _draw_annex(c: Node2D) -> void:
	# Baked strata, shoring and survey paint around the excavated galleries.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1923
	for z in range(50, 65):
		for x in range(39, 60):
			var at := Vector2(x, z) * TILE
			if world.layout[z][x] == "#":
				c.draw_rect(Rect2(at, Vector2.ONE * TILE), Color("211e1a"))
				for k in 6:
					var v := at + Vector2(rng.randf_range(6, 42), rng.randf_range(6, 42))
					var rad := rng.randf_range(6, 15)
					c.draw_circle(v, rad, Color("171513"))
					c.draw_circle(
						v - Vector2(1, 2),
						rad - 1,
						Color("42372e").darkened(rng.randf_range(.0, .48))
					)
			elif world.layout[z][x] == "_":
				for k in 12:
					c.draw_circle(
						at + Vector2(rng.randf_range(0, 48), rng.randf_range(0, 48)),
						rng.randf_range(1, 3),
						Color("bea47b70")
					)
				if x % 4 == 0 and z in [53, 60]:
					c.draw_texture_rect(
						world.assets.props.support,
						Rect2(at - Vector2(3, 14), Vector2(54, 58)),
						false
					)
					for i in 12:
						c.draw_circle(at + Vector2(24, 7), 64 - i * 5, Color("ffac4210"))
					c.draw_circle(at + Vector2(24, 7), 5, Color("ffe6af"))
	Details.pier(c, world.pier_origin - Vector2(TILE * 2, 0), TILE * 4, TILE * 7)
	for entry: Array in world.flow.signs:
		Details.sign(c, Vector2(entry[0], entry[1]) * TILE, entry)
	# Quarry tramway with sleepers and worn rail edges.
	c.draw_rect(Rect2(49 * TILE, 30 * TILE, 11 * TILE, 16 * TILE), Color("281b18a8"))
	for i in 32:
		var at := world.world_position(world.flow.rails) + Vector2(0, 0.25 + i * 0.5) * TILE
		c.draw_rect(Rect2(at - Vector2(35, 6), Vector2(70, 13)), INK)
		c.draw_rect(Rect2(at - Vector2(34, 5), Vector2(68, 9)), Color("724a30"))
	for sign_x in [-1, 1]:
		var start := world.world_position(world.flow.rails) + Vector2(sign_x * 22, 0)
		c.draw_line(start, start + Vector2.DOWN * TILE * 16, INK, 8)
		c.draw_line(start, start + Vector2.DOWN * TILE * 16, Color("97846a"), 4)
	# Ore follows the excavated wall, leaving the western passage clear.
	for i in 16:
		var y := (30.4 + i) * TILE
		var size := 68 + 13 * sin(i * 5.3)
		if i not in [5, 6, 7, 8]:
			c.draw_texture_rect(
				world.assets.props.ore, Rect2(49 * TILE - 16, y - size / 2, size, size), false
			)
		c.draw_texture_rect(
			world.assets.props.ore, Rect2(60 * TILE - size + 8, y - size / 2, -size, size), false
		)
	for i in 340:
		var pt := Vector2(49.5 + fposmod(i * 0.413, 10.0), 30.25 + fposmod(i * 3.747, 15.5)) * TILE
		c.draw_circle(pt, 1 + i % 4, Color("2a1e18a0"))
		c.draw_line(pt, pt + Vector2(2, -2), Color("bd865883"), 2)
	var ring := Rect2(
		world.world_position(world.flow.ring) - Vector2.ONE * TILE * 3.5, Vector2.ONE * TILE * 7
	)
	c.draw_rect(ring, Color("432e27"))
	c.draw_rect(ring.grow(-7), Color("805244"))
	c.draw_rect(ring.grow(-19), Color("dbab7a"), false, 4)
	c.draw_arc(ring.get_center(), 92, 0, TAU, 64, Color("c69462"), 3, true)
	for inset in [5.0, 12.0]:
		var rope := ring.grow(-inset)
		c.draw_rect(rope, INK, false, 5)
		c.draw_rect(rope, Color("cc9c79"), false, 2)
	for x in [ring.position.x / TILE, ring.end.x / TILE]:
		for z in [ring.position.y / TILE, ring.end.y / TILE]:
			c.draw_circle(Vector2(x, z) * TILE, 12, INK)
			c.draw_circle(Vector2(x, z) * TILE, 9, Color("a63820") if x == 39 else Color("4a7582"))
	for bed in world.flow.beds:
		c.draw_texture_rect(
			world.assets.items.harvest,
			Rect2(world.world_position(bed) - Vector2(0, 14), Vector2(100, 84)),
			false
		)
	for x in range(37, 55):
		c.draw_line(Vector2(x, 47.15) * TILE, Vector2(x + 0.62, 47.15) * TILE, Color("ce8b3c"), 4)
		c.draw_line(Vector2(x, 48.85) * TILE, Vector2(x + 0.62, 48.85) * TILE, Color("ce8b3c"), 4)
	for point in world.flow.queue.values():
		c.draw_arc(world.world_position(point), 17, 0, TAU, 28, Color("e6cd97"), 2, true)


func _build_room_decor() -> void:
	var annex := _DrawLayer.new()
	annex.draw_cb = _draw_annex
	annex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for y in [31.9, 44.3]:
		world._add_sprite(
			world.assets.props.support, Vector2(world.flow.rails[0], y) * TILE, Vector2(105, 94), 11
		)
	for at in [Vector2(50.7, 34.0), Vector2(57, 42.8), Vector2(29.8, 40.3)]:
		world._add_sprite(world.assets.props.drums, at * TILE, Vector2(80, 72), 11)
	annex.z_index = 3
	world.add_child(annex)
	# The cell identifiers and fixtures follow the actual gate locations.
	var cell_number := 0
	for z in world.map_h:
		var row: String = world.layout[z]
		for x in row.length():
			if row[x] not in "n=s":
				continue
			cell_number += 1
			var gate := Vector2(x + 0.5, z + 0.5)
			var bay := _DrawLayer.new()
			bay.position = (gate - Vector2(0, 5.5)) * TILE
			bay.z_index = 16
			bay.draw_cb = Details.cell.bind(cell_number)
			world.add_child(bay)
			world._add_sprite(
				world.assets.props["toilet_sink"],
				(gate + Vector2(1.65, -4.85)) * TILE,
				Vector2(40, 50),
				10
			)
			world._add_sprite(
				world.assets.props["drain_grate"],
				(gate + Vector2(1.58, -1.05)) * TILE,
				Vector2(28, 27),
				8
			)
			var id_plate := Label.new()
			id_plate.text = "A-%02d" % cell_number
			id_plate.position = gate * TILE - Vector2(23, 41)
			id_plate.size = Vector2(46, 19)
			id_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			id_plate.add_theme_stylebox_override(
				"normal",
				preload("res://scripts/ui/industrial_ui.gd").panel(
					Color("33261b"), Color("aa794b"), 1
				)
			)
			id_plate.add_theme_font_size_override("font_size", 13)
			id_plate.add_theme_color_override("font_color", Color("e1c49b"))
			id_plate.add_theme_color_override("font_outline_color", INK)
			id_plate.add_theme_constant_override("outline_size", 4)
			id_plate.z_index = 18
			world.add_child(id_plate)
			world._register_cage_lamp((gate + Vector2(-1.00, 0.15)) * TILE)
			(
				world
				. light_sources
				. append(
					{
						"pos": (gate + Vector2(-1.00, 0.86)) * TILE,
						"radius": 174.0,
						"col": Color("ffac51"),
						"power": 0.56,
						"emergency": false,
						"seed": float(cell_number),
						"poly": PackedVector2Array(),
					}
				)
			)
			world._register_cage_lamp((gate + Vector2(0, -5.76)) * TILE)

	for gp in [
		Vector2(5.5, 11.6),
		Vector2(11.5, 11.6),
		Vector2(25.5, 11.6),
		Vector2(31.5, 11.6),
		Vector2(5.5, 15.5),
		Vector2(31.5, 15.5),
	]:
		world._add_sprite(
			world.assets.props["drain_grate"], gp * TILE, Vector2(TILE * 0.76, TILE * 0.76), 8
		)

	# 3. Recreation & Common Room props (Yard Gym, Pool table, Ping-Pong, Foosball, Vending, Water Cooler, Plants!)
	world._add_sprite(
		world.assets.props["gym_bench"],
		Vector2(9.6, 20.6) * TILE,
		Vector2(TILE * 1.75, TILE * 1.15),
		10
	)
	world._add_sprite(
		world.assets.props["gym_bench"],
		Vector2(12.2, 20.6) * TILE,
		Vector2(TILE * 1.75, TILE * 1.15),
		10
	)
	world._add_sprite(
		world.assets.props["gym_rack"],
		Vector2(11.0, 19.3) * TILE,
		Vector2(TILE * 1.65, TILE * 0.80),
		10
	)
	world._add_sprite(
		world.assets.props["pool_table"],
		Vector2(2.5, 25.5) * TILE,
		Vector2(TILE * 1.65, TILE * 2.55),
		11
	)
	world._add_sprite(
		world.assets.props["ping_pong"],
		Vector2(34.4, 24.0) * TILE,
		Vector2(TILE * 1.65, TILE * 2.55),
		11
	)
	world._add_sprite(
		world.assets.props["foosball"],
		Vector2(32.4, 24.0) * TILE,
		Vector2(TILE * 1.35, TILE * 2.1),
		11
	)
	world._add_sprite(
		world.assets.props["water_cooler"],
		Vector2(25.4, 34.5) * TILE,
		Vector2(TILE * 0.78, TILE * 0.78),
		11
	)
	world._add_sprite(
		world.assets.props["vending"],
		Vector2(11.5, 36.5) * TILE,
		Vector2(TILE * 0.86, TILE * 1.05),
		11
	)

	world._add_sprite(
		world.assets.props["rug_red"],
		Vector2(6.7, 45.1) * TILE,
		Vector2(TILE * 3.5, TILE * 2.25),
		8
	)

	world._add_sprite(
		world.assets.props["power_gen"],
		world.world_position(world.power_pos),
		Vector2(TILE * 1.45, TILE * 1.45),
		10
	)

	# Potted plants across Courtyard, Canteen, Library, Director, and Security
	for pp in [
		Vector2(1.5, 18.6),
		Vector2(35.5, 18.6),
		Vector2(1.5, 28.4),
		Vector2(35.5, 28.4),
		Vector2(11.5, 30.6),
		Vector2(25.4, 30.6),
		Vector2(1.6, 30.6),
		Vector2(9.4, 42.6),
		Vector2(35.4, 30.6),
		Vector2(35.4, 37.4),
	]:
		world._add_sprite(
			world.assets.props["plant"], pp * TILE, Vector2(TILE * 0.84, TILE * 0.84), 11
		)


func _build_points() -> void:
	for point_var in world.points.values():
		var point: Dictionary = point_var
		var at := world.world_position(point.at)
		match str(point.kind):
			"inspect":
				world._add_sprite(world.assets.items["note"], at, Vector2(34.0, 34.0), 19)
