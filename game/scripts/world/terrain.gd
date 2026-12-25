extends "res://scripts/world/map_part.gd"


func _floor_tex_for(mark: String, sector_name: String, tile: Vector2i) -> Texture2D:
	var material: String = (
		{
			"underground": "maintenance",
			"clinic": "security",
			"visits": "wood",
			"reception": "security",
			"laundry": "canteen",
			"changing": "storage",
			"loading": "perimeter",
			"dorm": "cell",
			"exchange": "wood",
			"garden": "yard",
			"ring": "wood",
			"quarry": "maintenance",
			"coast": "sand",
			"library": "wood",
			"director": "wood",
			"mess_hall": "canteen",
			"security": "security",
			"maintenance": "maintenance",
			"storage": "storage",
			"perimeter": "perimeter",
			"corridor": "corridor",
		}
		. get(sector_name, "gallery")
	)
	match mark:
		"w":
			material = "dock"
		"c":
			material = "yard"
		"y", "h":
			material = "path"
		".", "n", "s", "=":
			material = "cell"
	var slabs: Array = world.assets.floors.get(material + "_slabs", [])
	if not slabs.is_empty():
		return slabs[posmod(hash(tile), slabs.size())]
	return world.assets.floors[material]


func _draw_floors_and_exterior(canvas: Node2D) -> void:
	var grass_tex: Texture2D = world.assets.floors["yard"]
	var path_tex: Texture2D = world.assets.floors["path"]

	# 1. Island grassy landmass outside North, West, and East prison walls (ocean shader sits behind at z=1).
	var island_rect := Rect2(
		-10.0 * TILE, -10.0 * TILE, float(world.map_w + 20) * TILE, 68.0 * TILE
	)
	# Soft coastal surf foam + rocky shoreline rim
	canvas.draw_rect(island_rect.grow(22.0), Color("9dac9954"))
	canvas.draw_rect(island_rect.grow(11.0), Color("555549"))
	for tz in range(-10, 58, 2):
		for tx in range(-10, world.map_w + 10, 2):
			if tx >= 0 and tx < world.map_w and tz >= 0 and tz < world.map_h:
				continue
			canvas.draw_texture_rect(
				grass_tex, Rect2(float(tx) * TILE, float(tz) * TILE, TILE * 2.0, TILE * 2.0), false
			)

	# 3. Concrete exterior service road / apron hugging the prison walls.
	for tz in range(-3, 58):
		for tx in range(-3, world.map_w + 3):
			if tx >= 0 and tx < world.map_w and tz >= 0 and tz < world.map_h:
				continue
			canvas.draw_texture_rect(
				path_tex, Rect2(float(tx) * TILE, float(tz) * TILE, TILE, TILE), false
			)

	var fence_rect := Rect2(
		-3.2 * TILE, -3.2 * TILE, (float(world.map_w) + 6.4) * TILE, 61.2 * TILE
	)
	canvas.draw_rect(fence_rect, Color("3c474d"), false, 4.0)
	for ix in range(-3, world.map_w + 4, 2):
		canvas.draw_circle(Vector2(float(ix) * TILE, -3.2 * TILE), 4.0, INK)
	for iz in range(-3, 59, 2):
		canvas.draw_circle(Vector2(-3.2 * TILE, float(iz) * TILE), 4.0, INK)
		canvas.draw_circle(Vector2((float(world.map_w) + 3.2) * TILE, float(iz) * TILE), 4.0, INK)

	_draw_court(canvas)


# Godot culls each static chunk by its own bounds as the camera moves.
func add_chunks(parent: Node2D, paint: Callable) -> void:
	const SIDE := 8
	for z in range(0, world.map_h, SIDE):
		for x in range(0, world.map_w, SIDE):
			var chunk := _DrawLayer.new()
			chunk.draw_cb = paint.bind(x, z, SIDE)
			parent.add_child(chunk)


func _draw_tiles(canvas: Node2D, x0: int, z0: int, side_len: int) -> void:
	var ao_dark := Color(0.0, 0.0, 0.0, 0.24)
	var ao_soft := Color(0.0, 0.0, 0.0, 0.13)
	for z in range(z0, mini(z0 + side_len, world.map_h)):
		var line: String = str(world.layout[z])
		for x in range(x0, mini(x0 + side_len, line.length())):
			var mark := line[x]
			if mark in " ~Q#":
				continue
			var rect := Rect2(float(x) * TILE, float(z) * TILE, TILE, TILE)
			var sector_name: String = world.floor_sectors.get(mark, "")
			canvas.draw_texture_rect(_floor_tex_for(mark, sector_name, Vector2i(x, z)), rect, false)

			if mark not in "|=":
				# Soft dark AO strip hugging adjacent walls (iconic PA 1 room depth!)
				if world._is_wall(x, z - 1):
					canvas.draw_rect(Rect2(rect.position.x, rect.position.y, TILE, 12.0), ao_dark)
					canvas.draw_rect(
						Rect2(rect.position.x, rect.position.y + 12.0, TILE, 8.0), ao_soft
					)
				if world._is_wall(x - 1, z):
					canvas.draw_rect(Rect2(rect.position.x, rect.position.y, 10.0, TILE), ao_dark)
					canvas.draw_rect(
						Rect2(rect.position.x + 10.0, rect.position.y, 7.0, TILE), ao_soft
					)
				if world._is_wall(x + 1, z):
					canvas.draw_rect(Rect2(rect.end.x - 7.0, rect.position.y, 7.0, TILE), ao_soft)
				if world._is_wall(x, z + 1):
					canvas.draw_rect(Rect2(rect.position.x, rect.end.y - 7.0, TILE, 7.0), ao_soft)

			if mark == ":" and z == 8:
				var lane := Rect2(rect.position + Vector2(0, 29), Vector2(TILE, 5))
				canvas.draw_rect(lane, Color("a47238b0"))
				for chip in 7:
					var scratch := posmod(hash(Vector3i(x, z, chip)), 46)
					canvas.draw_rect(
						Rect2(lane.position + Vector2(scratch, chip % 4), Vector2(2, 1)),
						Color("483729a0")
					)
			if mark == "+":
				var side := 1 if x + 1 < line.length() and line[x + 1] == "|" else -1
				for i in 2:
					var v := rect.get_center() + Vector2(side * (i * 10 - 5), 0)
					canvas.draw_polyline(
						PackedVector2Array(
							[
								v + Vector2(-side * 6, -8),
								v + Vector2(side * 2, 0),
								v + Vector2(-side * 6, 8)
							]
						),
						Color("dea455bb"),
						3,
						true
					)


func _draw_court(canvas: Node2D) -> void:
	# Courtyard chalk court lines
	var court := Rect2(13.5 * TILE, 20.5 * TILE, 10.0 * TILE, 7.0 * TILE)
	canvas.draw_rect(court, Color(0.95, 0.96, 0.90, 0.42), false, 3.0)


func _draw_wall_chunk(canvas: Node2D, x0: int, z0: int, side_len: int) -> void:
	for z in range(z0, mini(z0 + side_len, world.map_h)):
		var line: String = world.layout[z]
		for x in range(x0, mini(x0 + side_len, line.length())):
			if line[x] != "#" or (x >= 39 and x < 60 and z >= 50 and z < 65):
				continue
			var rect := Rect2(Vector2(x, z) * TILE, Vector2(TILE, TILE))
			var variant := posmod(hash(Vector2i(x, z)), 4)
			var exposed := not world._is_wall(x, z + 1)
			var ledge := 15.0 if exposed else TILE
			canvas.draw_texture_rect(
				world.assets.walls["cap"][variant],
				Rect2(rect.position, Vector2(TILE, ledge)),
				false
			)
			if exposed:
				canvas.draw_texture_rect(
					world.assets.walls["face"][variant],
					Rect2(rect.position + Vector2(0, ledge), Vector2(TILE, 25)),
					false
				)
				canvas.draw_texture_rect(
					world.assets.walls["foot"][variant],
					Rect2(rect.position + Vector2(0, 40), Vector2(TILE, 8)),
					false
				)
				canvas.draw_line(
					rect.position + Vector2(0, ledge),
					rect.position + Vector2(TILE, ledge),
					INK,
					2.0
				)
				canvas.draw_line(Vector2(rect.position.x, rect.end.y), rect.end, INK, 2.5)
			if not world._is_wall(x - 1, z):
				canvas.draw_rect(Rect2(rect.position, Vector2(3, TILE)), Color("241b1680"))
			if not world._is_wall(x + 1, z):
				canvas.draw_rect(
					Rect2(rect.position + Vector2(TILE - 5, 0), Vector2(5, TILE)), Color("241b16a0")
				)
			# Surface conduit along the cell row and the main service walls.
			if exposed and z in [0, 14, 17, 29] and x > 0 and x < world.map_w - 1:
				var a := rect.position + Vector2(0, 22)
				var b := a + Vector2(TILE, 0)
				canvas.draw_line(a, b, INK, 7.0)
				canvas.draw_line(a, b, Color("6b452f"), 4.5)
				canvas.draw_line(a - Vector2(0, 1), b - Vector2(0, 1), Color("9b6946"), 1.0)
				if x % 3 == 1:
					canvas.draw_rect(Rect2(a + Vector2(17, -4), Vector2(5, 8)), Color("463626"))
					canvas.draw_circle(a + Vector2(19, -2), 1.0, Color("a48a6b"))


func _build_floor_stencils() -> void:
	var stencils := [
		{"text": "VISITAS", "pos": Vector2(2.5, 21.6), "size": 16},
		{"text": "SAÚDE", "pos": Vector2(6.5, 21.6), "size": 16},
		{"text": "RECEÇÃO", "pos": Vector2(31.5, 31.4), "size": 20},
		{"text": "LAVANDARIA", "pos": Vector2(22.8, 42.6), "size": 17},
		{"text": "VESTIÁRIO", "pos": Vector2(56.5, 27.8), "size": 18},
		{"text": "EXPEDIÇÃO   ‹   ARMAZÉM", "pos": Vector2(45.5, 48.0), "size": 23},
		{"text": "DORM   B", "pos": Vector2(48.5, 15.0), "size": 28},
		{"text": "LOJA  >", "pos": Vector2(33.5, 23.0), "size": 28},
		{"text": "LOJA", "pos": Vector2(42.5, 25.0), "size": 30},
		{"text": "ESTUFA", "pos": Vector2(54.5, 21.0), "size": 29},
		{"text": "BOXE", "pos": Vector2(42.5, 39.0), "size": 30},
		{"text": "PEDREIRA  04", "pos": Vector2(55.8, 39.0), "size": 27},
		{"text": "ALA OESTE", "pos": Vector2(9.5, 10.5), "size": 36},
		{"text": "ALA LESTE", "pos": Vector2(27.5, 10.5), "size": 36},
		{"text": "GINÁSIO", "pos": Vector2(11.0, 21.5), "size": 28},
		{"text": "PRAÇA", "pos": Vector2(18.5, 24.5), "size": 52},
		{"text": "BIBLIOTECA", "pos": Vector2(5.5, 34.5), "size": 34},
		{"text": "REFEITÓRIO", "pos": Vector2(18.5, 34.5), "size": 46},
		{"text": "SEGURANÇA", "pos": Vector2(31.5, 34.5), "size": 34},
		{"text": "DIREÇÃO", "pos": Vector2(5.5, 46.5), "size": 32},
		{"text": "OFICINA", "pos": Vector2(18.5, 46.5), "size": 38},
		{"text": "ARMAZÉM", "pos": Vector2(31.5, 46.5), "size": 36},
		{"text": "PERÍMETRO", "pos": Vector2(18.5, 52.5), "size": 40},
		{"text": "CAIS", "pos": Vector2(23.0, 64.5), "size": 32},
	]
	for st in stencils:
		var lbl := Label.new()
		lbl.text = st["text"]
		lbl.add_theme_font_size_override("font_size", int(st["size"]))
		lbl.modulate = Color("d4ad744d")
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var center: Vector2 = st["pos"] * TILE
		lbl.size = Vector2(360.0, 70.0)
		lbl.position = center - lbl.size * 0.5
		lbl.z_index = 6
		world.add_child(lbl)

	var warnings := [
		{"text": "DO NOT CROSS", "pos": Vector2(18.5, 17.5), "col": Color(0.95, 0.78, 0.28, 0.56)},
		{"text": "GUARDS ONLY", "pos": Vector2(31.5, 29.5), "col": Color(0.95, 0.36, 0.30, 0.58)},
		{"text": "RESTRICTED", "pos": Vector2(17.5, 38.5), "col": Color(0.95, 0.72, 0.28, 0.54)},
		{"text": "RESTRICTED", "pos": Vector2(31.5, 38.5), "col": Color(0.95, 0.72, 0.28, 0.54)},
		{"text": "STUDY DESK", "pos": Vector2(7.5, 38.5), "col": Color(0.42, 0.90, 0.80, 0.52)},
		{"text": "NO ENTRY", "pos": Vector2(16.5, 49.5), "col": Color(0.95, 0.36, 0.30, 0.54)},
	]
	for w in warnings:
		var wlbl := Label.new()
		wlbl.text = w["text"]
		wlbl.add_theme_font_size_override("font_size", 11)
		wlbl.modulate = w["col"]
		wlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		wlbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		wlbl.size = Vector2(140.0, 22.0)
		wlbl.position = (w["pos"] as Vector2) * TILE - wlbl.size * 0.5
		wlbl.z_index = 6
		world.add_child(wlbl)


func _build_exterior_props() -> void:
	# Corner Watchtowers outside the prison perimeter
	for t in [
		Vector2(-5.2, -5.2),
		Vector2(float(world.map_w) + 5.2, -5.2),
		Vector2(-5.2, 29.0),
		Vector2(float(world.map_w) + 5.2, 29.0),
		Vector2(-5.2, 56.0),
		Vector2(float(world.map_w) + 5.2, 56.0),
	]:
		world._add_sprite(
			world.assets.props["watchtower"], t * TILE, Vector2(TILE * 2.5, TILE * 2.5), 14
		)

	# Coastal pine trees on the surrounding grassy island cliffs
	for t in [
		Vector2(-7.5, -7.2),
		Vector2(-1.5, -7.8),
		Vector2(6.5, -7.2),
		Vector2(15.5, -7.8),
		Vector2(24.5, -7.2),
		Vector2(33.5, -7.8),
		Vector2(42.5, -7.2),
		Vector2(-7.2, 4.0),
		Vector2(-7.8, 14.0),
		Vector2(-6.8, 22.0),
		Vector2(-7.6, 38.0),
		Vector2(-7.2, 48.0),
		Vector2(float(world.map_w) + 7.2, 4.0),
		Vector2(float(world.map_w) + 7.8, 14.0),
		Vector2(float(world.map_w) + 6.8, 22.0),
		Vector2(float(world.map_w) + 7.6, 38.0),
		Vector2(float(world.map_w) + 7.2, 48.0),
	]:
		world._add_sprite(
			world.assets.props["pine_tree"], t * TILE, Vector2(TILE * 2.1, TILE * 2.1), 13
		)
