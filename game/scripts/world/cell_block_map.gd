extends Node2D

# Pure 2D Prison Architect 1-inspired renderer for the Cell Block prison.
# Preserves all server mechanics, doors, guards, items, stashes, pass-throughs,
# distractors, acoustics, patrol read, and routine lighting while matching the
# crisp top-down vector-ink visual style of Prison Architect 1.

const PAAssets := preload("res://scripts/world/pa_assets.gd")
const MAP_PATH := "res://maps/cell_block.json"
const TILE := 48.0
const INK := Color("181c22")

var assets := PAAssets.new()
var map_version: int
var layout: Array
var sectors: Dictionary
var points: Dictionary
var door_defs := {}
var door_nodes := {}
var door_cells := {}
var sight_grid := PackedByteArray()
var panel_sprite: Sprite2D
var previous_doors: Array = []
var previous_panel := ""

var map_w := 0
var map_h := 0
var floor_sectors := {}
var world_tint: CanvasModulate
var floor_layer: Node2D
var wall_layer: Node2D
var cone_layer: Node2D
var entities_layer: Node2D
var overlay_layer: Node2D
var speech_layer: Node2D
var unshaded := CanvasItemMaterial.new()
var dynamic_state := {}

var player_nodes := {}
var guard_nodes := {}
var npc_nodes := {}
var speech_bubbles := {}
var camera_nodes := {}
var ceiling_lights: Array[CanvasItem] = []
var item_nodes := {}
var distractor_nodes := {}
var activity_labels := {}
var power_label: Label
var tunnel_entry_node: Node2D
var tunnel_exit_node: Node2D
var boat_sprite: Sprite2D
var boat_hull_label: Label
var boat_test_node: Node2D
var anim_time := 0.0
var target_phase := "free_time"
var blackout_active := false
var local_talking := false


class _DrawLayer extends Node2D:
	var draw_cb: Callable

	func _draw() -> void:
		if draw_cb.is_valid():
			draw_cb.call(self)


func build() -> bool:
	var data: Variant = JSON.parse_string(FileAccess.get_file_as_string(MAP_PATH))
	if (not data is Dictionary or not data.get("layout") is Array or not data.has("version")
			or not data.get("sectors") is Dictionary or not data.get("doors") is Dictionary
			or not data.get("points") is Dictionary):
		push_error("Cell Block map is missing or incompatible.")
		return false

	map_version = int(data.version)
	layout = data.layout
	sectors = data.sectors
	points = data.points
	map_h = layout.size()
	map_w = 0
	for line_var in layout:
		map_w = maxi(map_w, str(line_var).length())

	assets.build_all()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED

	floor_sectors.clear()
	for sector_var in sectors:
		var sector_name: String = str(sector_var)
		var tiles_str: String = str(sectors[sector_name].tiles)
		for i in tiles_str.length():
			floor_sectors[tiles_str[i]] = sector_name

	door_defs.clear()
	door_nodes.clear()
	door_cells.clear()
	# Keep a solid border (and solid padding for short rows) for grid traversal.
	sight_grid.resize((map_w + 2) * (map_h + 2))
	sight_grid.fill(1)
	for mark_var in data.doors:
		var definition: Dictionary = data.doors[mark_var]
		door_defs[str(definition.id)] = definition
		door_nodes[str(definition.id)] = []
		door_cells[str(definition.id)] = []

	# Routine mood tinting
	world_tint = CanvasModulate.new()
	world_tint.color = Color.WHITE
	add_child(world_tint)

	# 1. Floor, ocean, island exterior, and wall AO layer (z = 2)
	floor_layer = _DrawLayer.new()
	floor_layer.z_index = 2
	floor_layer.draw_cb = _draw_floors_and_exterior
	add_child(floor_layer)

	# 2. Stenciled Prison Architect floor sector labels (z = 6)
	_build_floor_stencils()

	# 3. Furniture, cell details, room props, and exterior trees/watchtowers (z = 10..12)
	_build_exterior_props()
	_build_layout_props(data.doors)
	_build_room_decor()

	# 4. Crisp Prison Architect walls + brick front facades + iron bars (z = 15)
	wall_layer = _DrawLayer.new()
	wall_layer.z_index = 15
	wall_layer.draw_cb = _draw_walls_and_bars
	add_child(wall_layer)

	# 5. Floor lighting sits under masonry. Sort whole characters by their feet.
	cone_layer = _DrawLayer.new()
	cone_layer.z_index = 14
	cone_layer.material = unshaded
	cone_layer.draw_cb = _draw_vision
	add_child(cone_layer)

	entities_layer = Node2D.new()
	entities_layer.z_index = 20
	entities_layer.y_sort_enabled = true
	add_child(entities_layer)

	overlay_layer = _DrawLayer.new()
	overlay_layer.z_index = 26
	overlay_layer.material = unshaded
	overlay_layer.draw_cb = _draw_dynamic_overlay
	add_child(overlay_layer)

	speech_layer = Node2D.new()
	speech_layer.z_index = 28
	speech_layer.material = unshaded
	add_child(speech_layer)

	# 6. Points of interest (inspect notes & room signs) (z = 22)
	_build_points()

	# 7. Warm Prison Architect overhead ceiling light pools (z = 26)
	_build_ceiling_lights()

	floor_layer.queue_redraw()
	wall_layer.queue_redraw()
	return true


func _process(delta: float) -> void:
	anim_time += delta
	if world_tint:
		var target_col := Color("ffffff")
		if blackout_active:
			target_col = Color("3b4963")
		elif target_phase == "meal_time":
			target_col = Color("ffe6c4")
		elif target_phase == "lockdown":
			target_col = Color("8aa7d1")
		world_tint.color = world_tint.color.lerp(target_col, clampf(delta * 4.0 if blackout_active else delta * 2.5, 0.0, 1.0))

	# Smoothly animate visible guards and all 18 NPCs every frame.
	for guard_var in guard_nodes.values():
		var gnode: Node2D = guard_var
		if gnode.visible and gnode.has_meta("target_pos"):
			var tpos: Vector2 = gnode.get_meta("target_pos")
			var tdir: Vector2 = gnode.get_meta("target_dir", Vector2(0.0, 1.0))
			animate_character(gnode, tpos, delta, false, false, tdir)

	for nid in npc_nodes:
		var nnode: Node2D = npc_nodes[nid]
		if nnode.visible and nnode.has_meta("target_pos"):
			var npos: Vector2 = nnode.get_meta("target_pos")
			var ndir: Vector2 = nnode.get_meta("target_dir", Vector2(0.0, 1.0))
			animate_character(nnode, npos, delta, false, false, ndir)
			if speech_bubbles.has(nid):
				_position_speech(speech_bubbles[nid], nnode.position, delta)

	# Smoothly redraw tactical overlay animations (voice rings, radio waves, brawl pulse)
	if overlay_layer and not dynamic_state.is_empty():
		cone_layer.queue_redraw()
		overlay_layer.queue_redraw()

	# Subtle gentle float for collectible world items.
	for item_var in item_nodes.values():
		var inode: Node2D = item_var
		if inode.visible and inode.has_meta("base_y"):
			inode.position.y = float(inode.get_meta("base_y")) + sin(anim_time * 3.6 + inode.position.x * 0.04) * 2.5


func _is_wall(x: int, z: int) -> bool:
	if z < 0 or z >= map_h:
		return false
	var line: String = str(layout[z])
	if x < 0 or x >= line.length():
		return false
	return line[x] == "#"


func _floor_tex_for(mark: String, sector_name: String) -> Texture2D:
	if mark == "w":
		return assets.floors["dock"]
	if mark == "c":
		return assets.floors["yard"]
	if mark in ["y", "h"]:
		return assets.floors["path"]
	if sector_name == "coast":
		return assets.floors["sand"]
	if sector_name in ["library", "director"]:
		return assets.floors["wood"]
	if sector_name == "mess_hall":
		return assets.floors["canteen"]
	if sector_name == "security":
		return assets.floors["security"]
	if sector_name == "maintenance":
		return assets.floors["maintenance"]
	if sector_name == "storage":
		return assets.floors["storage"]
	if sector_name == "perimeter":
		return assets.floors["perimeter"]
	if sector_name == "corridor":
		return assets.floors["corridor"]
	if mark == ".":
		return assets.floors["cell"]
	return assets.floors["gallery"]


func _draw_floors_and_exterior(canvas: Node2D) -> void:
	var pad_tiles := 20
	var water_tex: Texture2D = assets.floors["water"]
	var grass_tex: Texture2D = assets.floors["yard"]
	var path_tex: Texture2D = assets.floors["path"]

	# 1. Vast surrounding ocean tiles so the player never sees black void.
	for tz in range(-pad_tiles, map_h + pad_tiles, 2):
		for tx in range(-pad_tiles, map_w + pad_tiles, 2):
			canvas.draw_texture_rect(water_tex, Rect2(float(tx) * TILE, float(tz) * TILE, TILE * 2.0, TILE * 2.0), false)

	# 2. Island grassy landmass outside North, West, and East prison walls.
	var island_rect := Rect2(-10.0 * TILE, -10.0 * TILE, float(map_w + 20) * TILE, 68.0 * TILE)
	canvas.draw_rect(island_rect.grow(10.0), Color("4f5959"))  # rocky coastal rim
	for tz in range(-10, 58, 2):
		for tx in range(-10, map_w + 10, 2):
			if tx >= 0 and tx < map_w and tz >= 0 and tz < map_h:
				continue
			canvas.draw_texture_rect(grass_tex, Rect2(float(tx) * TILE, float(tz) * TILE, TILE * 2.0, TILE * 2.0), false)

	# 3. Concrete exterior service road / apron hugging the prison walls.
	for tz in range(-3, 58):
		for tx in range(-3, map_w + 3):
			if tx >= 0 and tx < map_w and tz >= 0 and tz < map_h:
				continue
			canvas.draw_texture_rect(path_tex, Rect2(float(tx) * TILE, float(tz) * TILE, TILE, TILE), false)

	# Outer perimeter fence line around the apron (Prison Architect dashed steel fence).
	var fence_rect := Rect2(-3.2 * TILE, -3.2 * TILE, (float(map_w) + 6.4) * TILE, 61.2 * TILE)
	canvas.draw_rect(fence_rect, Color("3c474d"), false, 4.0)
	for ix in range(-3, map_w + 4, 2):
		canvas.draw_circle(Vector2(float(ix) * TILE, -3.2 * TILE), 4.0, INK)
	for iz in range(-3, 59, 2):
		canvas.draw_circle(Vector2(-3.2 * TILE, float(iz) * TILE), 4.0, INK)
		canvas.draw_circle(Vector2((float(map_w) + 3.2) * TILE, float(iz) * TILE), 4.0, INK)

	# 4. Prison interior floor tiles + authentic Prison Architect wall Ambient Occlusion shading.
	var ao_dark := Color(0.0, 0.0, 0.0, 0.24)
	var ao_soft := Color(0.0, 0.0, 0.0, 0.13)
	for z in map_h:
		var line: String = str(layout[z])
		for x in line.length():
			var mark := line[x]
			if mark == " " or mark == "~" or mark == "Q":
				continue
			var rect := Rect2(float(x) * TILE, float(z) * TILE, TILE, TILE)
			var sector_name: String = floor_sectors.get(mark, "")
			canvas.draw_texture_rect(_floor_tex_for(mark, sector_name), rect, false)

			if mark != "#":
				# Soft dark AO strip hugging adjacent walls (iconic PA 1 room depth!)
				if _is_wall(x, z - 1):
					canvas.draw_rect(Rect2(rect.position.x, rect.position.y, TILE, 12.0), ao_dark)
					canvas.draw_rect(Rect2(rect.position.x, rect.position.y + 12.0, TILE, 8.0), ao_soft)
				if _is_wall(x - 1, z):
					canvas.draw_rect(Rect2(rect.position.x, rect.position.y, 10.0, TILE), ao_dark)
					canvas.draw_rect(Rect2(rect.position.x + 10.0, rect.position.y, 7.0, TILE), ao_soft)
				if _is_wall(x + 1, z):
					canvas.draw_rect(Rect2(rect.end.x - 7.0, rect.position.y, 7.0, TILE), ao_soft)
				if _is_wall(x, z + 1):
					canvas.draw_rect(Rect2(rect.position.x, rect.end.y - 7.0, TILE, 7.0), ao_soft)

			if mark == "+":
				# Contact/signal regroup floor tile marker
				canvas.draw_rect(rect.grow(-6.0), Color(0.28, 0.78, 0.66, 0.28))
				canvas.draw_rect(rect.grow(-6.0), Color("2b8a74"), false, 2.5)

	# Courtyard chalk court lines
	var court := Rect2(13.5 * TILE, 20.5 * TILE, 10.0 * TILE, 7.0 * TILE)
	canvas.draw_rect(court, Color(0.95, 0.96, 0.90, 0.42), false, 3.0)


func _draw_walls_and_bars(canvas: Node2D) -> void:
	var top_tex: Texture2D = assets.walls["top"]
	var front_tex: Texture2D = assets.walls["front"]

	for z in map_h:
		var line: String = str(layout[z])
		for x in line.length():
			var mark := line[x]
			var rect := Rect2(float(x) * TILE, float(z) * TILE, TILE, TILE)
			if mark == "#":
				var south_open := not _is_wall(x, z + 1)
				canvas.draw_texture_rect(front_tex if south_open else top_tex, rect, false)
				# Continuous bold ink outline only on exposed wall borders (seamless PA masonry!)
				if not _is_wall(x, z - 1):
					canvas.draw_line(rect.position, Vector2(rect.end.x, rect.position.y), INK, 3.0)
				if not _is_wall(x, z + 1):
					canvas.draw_line(Vector2(rect.position.x, rect.end.y), rect.end, INK, 3.0)
				if not _is_wall(x - 1, z):
					canvas.draw_line(rect.position, Vector2(rect.position.x, rect.end.y), INK, 3.0)
				if not _is_wall(x + 1, z):
					canvas.draw_line(Vector2(rect.end.x, rect.position.y), rect.end, INK, 3.0)
			elif mark == "|":
				# Vertical prison bars partition
				canvas.draw_rect(Rect2(rect.position.x + TILE * 0.36, rect.position.y, TILE * 0.28, TILE), Color(0, 0, 0, 0.16))
				canvas.draw_line(Vector2(rect.position.x + TILE * 0.5, rect.position.y), Vector2(rect.position.x + TILE * 0.5, rect.end.y), Color("36424a"), 5.0)
				for i in 4:
					var by := rect.position.y + (float(i) + 0.5) * (TILE / 4.0)
					canvas.draw_circle(Vector2(rect.position.x + TILE * 0.5, by), 5.0, Color("7e919c"))
					canvas.draw_arc(Vector2(rect.position.x + TILE * 0.5, by), 5.0, 0.0, TAU, 12, INK, 2.0)
			elif mark == "=":
				# Horizontal prison bars front
				canvas.draw_rect(Rect2(rect.position.x, rect.position.y + TILE * 0.38, TILE, TILE * 0.28), Color(0, 0, 0, 0.16))
				canvas.draw_line(Vector2(rect.position.x, rect.position.y + TILE * 0.5), Vector2(rect.end.x, rect.position.y + TILE * 0.5), Color("36424a"), 5.0)
				for i in 4:
					var bx := rect.position.x + (float(i) + 0.5) * (TILE / 4.0)
					canvas.draw_circle(Vector2(bx, rect.position.y + TILE * 0.5), 5.0, Color("7e919c"))
					canvas.draw_arc(Vector2(bx, rect.position.y + TILE * 0.5), 5.0, 0.0, TAU, 12, INK, 2.0)


func _add_sprite(tex: Texture2D, pos: Vector2, target_size: Vector2, z_idx: int, rot := 0.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.position = pos
	sp.rotation = rot
	sp.z_index = z_idx
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	if tex and tex.get_width() > 0 and tex.get_height() > 0:
		sp.scale = Vector2(target_size.x / float(tex.get_width()), target_size.y / float(tex.get_height()))
	add_child(sp)
	return sp


func _build_floor_stencils() -> void:
	# Authentic Prison Architect 1 big faded uppercase floor room labels!
	var stencils := [
		{"text": "CELL", "pos": Vector2(3.5, 4.9), "size": 30},
		{"text": "CELL", "pos": Vector2(9.5, 4.9), "size": 30},
		{"text": "CELL", "pos": Vector2(15.5, 4.9), "size": 30},
		{"text": "CELL", "pos": Vector2(21.5, 4.9), "size": 30},
		{"text": "CELL", "pos": Vector2(27.5, 4.9), "size": 30},
		{"text": "CELL", "pos": Vector2(33.5, 4.9), "size": 30},
		{"text": "WEST WING", "pos": Vector2(9.5, 10.5), "size": 36},
		{"text": "EAST WING", "pos": Vector2(27.5, 10.5), "size": 36},
		{"text": "YARD GYM", "pos": Vector2(11.0, 21.5), "size": 28},
		{"text": "COURTYARD", "pos": Vector2(18.5, 24.5), "size": 52},
		{"text": "LIBRARY", "pos": Vector2(5.5, 34.5), "size": 34},
		{"text": "CANTEEN", "pos": Vector2(18.5, 34.5), "size": 46},
		{"text": "SECURITY", "pos": Vector2(31.5, 34.5), "size": 34},
		{"text": "DIRECTOR", "pos": Vector2(5.5, 46.5), "size": 32},
		{"text": "UTILITIES", "pos": Vector2(18.5, 46.5), "size": 38},
		{"text": "STORAGE", "pos": Vector2(31.5, 46.5), "size": 36},
		{"text": "PERIMETER", "pos": Vector2(18.5, 52.5), "size": 40},
		{"text": "DOCK", "pos": Vector2(23.0, 64.5), "size": 32},
	]
	for st in stencils:
		var lbl := Label.new()
		lbl.text = st["text"]
		lbl.add_theme_font_size_override("font_size", int(st["size"]))
		lbl.modulate = Color(0.14, 0.16, 0.18, 0.34)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		var center: Vector2 = st["pos"] * TILE
		lbl.size = Vector2(360.0, 70.0)
		lbl.position = center - lbl.size * 0.5
		lbl.z_index = 6
		add_child(lbl)


func _build_exterior_props() -> void:
	# Corner Watchtowers outside the prison perimeter
	for t in [
		Vector2(-5.2, -5.2), Vector2(float(map_w) + 5.2, -5.2),
		Vector2(-5.2, 29.0), Vector2(float(map_w) + 5.2, 29.0),
		Vector2(-5.2, 56.0), Vector2(float(map_w) + 5.2, 56.0),
	]:
		_add_sprite(assets.props["watchtower"], t * TILE, Vector2(TILE * 2.5, TILE * 2.5), 14)

	# Coastal pine trees on the surrounding grassy island cliffs
	for t in [
		Vector2(-7.5, -7.2), Vector2(-1.5, -7.8), Vector2(6.5, -7.2), Vector2(15.5, -7.8),
		Vector2(24.5, -7.2), Vector2(33.5, -7.8), Vector2(42.5, -7.2),
		Vector2(-7.2, 4.0), Vector2(-7.8, 14.0), Vector2(-6.8, 22.0), Vector2(-7.6, 38.0), Vector2(-7.2, 48.0),
		Vector2(float(map_w) + 7.2, 4.0), Vector2(float(map_w) + 7.8, 14.0),
		Vector2(float(map_w) + 6.8, 22.0), Vector2(float(map_w) + 7.6, 38.0), Vector2(float(map_w) + 7.2, 48.0),
	]:
		_add_sprite(assets.props["pine_tree"], t * TILE, Vector2(TILE * 2.1, TILE * 2.1), 13)


func _build_layout_props(doors_data: Dictionary) -> void:
	for z in map_h:
		var line: String = str(layout[z])
		for x in line.length():
			var mark := line[x]
			var center := Vector2(float(x) + 0.5, float(z) + 0.5) * TILE
			var cell := (z + 1) * (map_w + 2) + x + 1
			sight_grid[cell] = int(mark in "#XFU " or doors_data.has(mark))
			match mark:
				"X":
					_add_sprite(assets.props["crate"], center, Vector2(TILE * 0.96, TILE * 0.96), 12)
				"P":
					panel_sprite = _add_sprite(assets.props["panel_idle"], center, Vector2(TILE * 0.92, TILE * 0.92), 14)
				"Q":
					if (x == 0 or line[x - 1] != "Q") and (z == 0 or str(layout[z - 1])[x] != "Q"):
						boat_sprite = _add_sprite(assets.props["boat"], Vector2(float(x) + 2.0, float(z) + 1.0) * TILE, Vector2(TILE * 4.0, TILE * 2.0), 12)
				"T", "K", "L", "F", "U", "O":
					if x == 0 or line[x - 1] != mark:
						var end := x + 1
						while end < line.length() and line[end] == mark:
							end += 1
						_build_furniture_run(x, z, end - x, mark)

			if doors_data.has(mark):
				var def: Dictionary = doors_data[mark]
				var door_id := str(def.id)
				door_cells[door_id].append(cell)
				var access := str(def.access)
				if access != "passage":
					var is_vertical: bool = (z > 0 and str(layout[z - 1])[x] == mark) or (z + 1 < map_h and str(layout[z + 1])[x] == mark)
					var dnode := _make_door_node(center, is_vertical, access)
					add_child(dnode)
					door_nodes[door_id].append(dnode)


func _build_furniture_run(x: int, z: int, width: int, mark: String) -> void:
	var pos := Vector2(float(x) + float(width) * 0.5, float(z) + 0.5) * TILE
	var w := float(width) * TILE
	match mark:
		"O":
			_add_sprite(assets.props["bed"], pos, Vector2(w * 0.96, TILE * 0.92), 11)
		"T":
			_add_sprite(assets.props["canteen_table"], pos, Vector2(w * 0.98, TILE * 1.12), 11)
		"K":
			_add_sprite(assets.props["canteen_counter"], pos, Vector2(w * 0.98, TILE * 0.96), 11)
		"L":
			_add_sprite(assets.props["office_desk"], pos, Vector2(w * 0.96, TILE * 0.98), 11)
		"F":
			_add_sprite(assets.props["bookshelf"], pos, Vector2(w * 0.96, TILE * 0.88), 11)
		"U":
			_add_sprite(assets.props["locker"], pos, Vector2(w * 0.96, TILE * 0.90), 11)


func _make_door_node(center: Vector2, is_vertical: bool, access: String) -> Node2D:
	var root := Node2D.new()
	root.position = center
	root.z_index = 16
	var sz := Vector2(14.0, TILE * 0.98) if is_vertical else Vector2(TILE * 0.98, 14.0)
	var col := Color("c7973c") if access == "manual" else (Color("b8443b") if access == "restricted" else Color("5c6b73"))

	var leaf := ColorRect.new()
	leaf.size = sz
	leaf.position = -sz * 0.5
	leaf.color = col
	root.add_child(leaf)

	# Crisp dark ink border around the door leaf
	var border := _DrawLayer.new()
	border.draw_cb = func(c: Node2D) -> void:
		var r := Rect2(-sz * 0.5, sz)
		c.draw_rect(r, INK, false, 2.5)
		if access == "tutorial":
			# Jail door bars
			if is_vertical:
				for i in 4:
					var y := r.position.y + (float(i) + 0.5) * (r.size.y / 4.0)
					c.draw_line(Vector2(r.position.x, y), Vector2(r.end.x, y), INK, 2.0)
			else:
				for i in 4:
					var x := r.position.x + (float(i) + 0.5) * (r.size.x / 4.0)
					c.draw_line(Vector2(x, r.position.y), Vector2(x, r.end.y), INK, 2.0)
		elif access == "restricted":
			c.draw_circle(Vector2.ZERO, 4.0, Color("ff5c52"))
	root.add_child(border)
	return root


func _build_room_decor() -> void:
	# 1. All 6 cells: Persian red rug, toilet+sink, desk+blue chair, shower drain grate!
	for idx in 6:
		var cx := 1 + idx * 6
		var mid_x := float(cx) + 2.5
		_add_sprite(assets.props["rug_red"], Vector2(mid_x, 3.65) * TILE, Vector2(TILE * 1.85, TILE * 1.32), 8)
		_add_sprite(assets.props["toilet_sink"], Vector2(float(cx) + 4.45, 1.48) * TILE, Vector2(TILE * 0.88, TILE * 0.88), 10)
		_add_sprite(assets.props["desk_chair"], Vector2(float(cx) + 0.72, 1.56) * TILE, Vector2(TILE * 1.15, TILE * 0.94), 10)
		_add_sprite(assets.props["drain_grate"], Vector2(float(cx) + 4.48, 5.42) * TILE, Vector2(TILE * 0.76, TILE * 0.76), 8)

	# 2. Corridor & threshold floor grates (classic Prison Architect hallway look!)
	for gp in [
		Vector2(3.5, 6.5), Vector2(33.5, 6.5), Vector2(15.5, 14.5), Vector2(20.5, 14.5),
		Vector2(17.5, 17.5), Vector2(5.5, 15.5), Vector2(31.5, 15.5),
	]:
		_add_sprite(assets.props["drain_grate"], gp * TILE, Vector2(TILE * 0.76, TILE * 0.76), 8)

	# 3. Recreation & Common Room props (Yard Gym, Pool table, Ping-Pong, Foosball, Vending, Water Cooler, Plants!)
	_add_sprite(assets.props["gym_bench"], Vector2(9.6, 20.6) * TILE, Vector2(TILE * 1.75, TILE * 1.15), 10)
	_add_sprite(assets.props["gym_bench"], Vector2(12.2, 20.6) * TILE, Vector2(TILE * 1.75, TILE * 1.15), 10)
	_add_sprite(assets.props["gym_rack"], Vector2(11.0, 19.3) * TILE, Vector2(TILE * 1.65, TILE * 0.80), 10)
	_add_sprite(assets.props["pool_table"], Vector2(2.4, 24.0) * TILE, Vector2(TILE * 1.65, TILE * 2.55), 11)
	_add_sprite(assets.props["ping_pong"], Vector2(34.4, 24.0) * TILE, Vector2(TILE * 1.65, TILE * 2.55), 11)
	_add_sprite(assets.props["foosball"], Vector2(18.5, 32.5) * TILE, Vector2(TILE * 1.35, TILE * 2.1), 11)
	_add_sprite(assets.props["water_cooler"], Vector2(25.4, 34.5) * TILE, Vector2(TILE * 0.78, TILE * 0.78), 11)
	_add_sprite(assets.props["vending"], Vector2(11.5, 36.5) * TILE, Vector2(TILE * 0.86, TILE * 1.05), 11)

	# Canteen rugs near serving counter & Director's Office ornate rug
	for rx in [16.0, 18.5, 21.0]:
		_add_sprite(assets.props["rug_red"], Vector2(rx, 37.3) * TILE, Vector2(TILE * 1.35, TILE * 0.96), 8)
	_add_sprite(assets.props["rug_red"], Vector2(5.5, 45.5) * TILE, Vector2(TILE * 3.8, TILE * 2.4), 8)

	# Iconic Prison Architect Power Station in Maintenance / Utilities!
	_add_sprite(assets.props["power_gen"], Vector2(19.5, 47.5) * TILE, Vector2(TILE * 2.4, TILE * 2.4), 10)

	# Potted plants across Courtyard, Canteen, Library, Director, and Security
	for pp in [
		Vector2(1.5, 18.6), Vector2(35.5, 18.6), Vector2(1.5, 28.4), Vector2(35.5, 28.4),
		Vector2(11.5, 30.6), Vector2(25.4, 30.6), Vector2(1.6, 30.6), Vector2(9.4, 42.6),
		Vector2(35.4, 30.6), Vector2(35.4, 37.4),
	]:
		_add_sprite(assets.props["plant"], pp * TILE, Vector2(TILE * 0.84, TILE * 0.84), 11)


func _build_points() -> void:
	for point_var in points.values():
		var point: Dictionary = point_var
		var at := world_position(point.at)
		match str(point.kind):
			"inspect":
				_add_sprite(assets.items["note"], at, Vector2(34.0, 34.0), 19)
				var lbl := Label.new()
				lbl.text = str(point.label)
				lbl.add_theme_font_size_override("font_size", 12)
				lbl.modulate = Color("f5e9c6")
				lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				lbl.size = Vector2(140.0, 20.0)
				lbl.position = at + Vector2(-70.0, 18.0)
				lbl.z_index = 22
				add_child(lbl)


func _build_ceiling_lights() -> void:
	# Authentic Prison Architect 1 overhead ceiling bulbs with soft additive warm pools!
	var light_mat := CanvasItemMaterial.new()
	light_mat.blend_mode = CanvasItemMaterial.BLEND_MODE_ADD
	var spots := [
		Vector2(3.5, 3.5), Vector2(9.5, 3.5), Vector2(15.5, 3.5),
		Vector2(21.5, 3.5), Vector2(27.5, 3.5), Vector2(33.5, 3.5),
		Vector2(6.5, 10.5), Vector2(13.5, 10.5), Vector2(23.5, 10.5), Vector2(30.5, 10.5),
		Vector2(10.5, 15.5), Vector2(18.5, 15.5), Vector2(26.5, 15.5),
		Vector2(5.5, 34.5), Vector2(15.5, 33.5), Vector2(21.5, 33.5), Vector2(31.5, 34.5),
		Vector2(5.5, 45.5), Vector2(18.5, 45.5), Vector2(31.5, 45.5),
		Vector2(10.5, 52.5), Vector2(26.5, 52.5), Vector2(23.0, 66.5),
	]
	for p in spots:
		var glow := Sprite2D.new()
		glow.texture = assets.light_glow
		glow.material = light_mat
		glow.position = p * TILE
		glow.scale = Vector2(2.6, 2.6)
		glow.z_index = 25
		add_child(glow)
		ceiling_lights.append(glow)
		# Tiny Prison Architect ceiling bulb dot
		var bulb := ColorRect.new()
		bulb.size = Vector2(6.0, 6.0)
		bulb.position = p * TILE - Vector2(3.0, 3.0)
		bulb.color = Color(1.0, 0.94, 0.65, 0.72)
		bulb.z_index = 26
		add_child(bulb)
		ceiling_lights.append(bulb)


func update_props(open_doors: Array, panel: String) -> void:
	if open_doors != previous_doors:
		for id_var in door_nodes:
			var door_id: String = str(id_var)
			var is_open := door_id in open_doors
			for cell in door_cells[door_id]:
				sight_grid[cell] = int(not is_open)
			for node_var in door_nodes[door_id]:
				var node: Node2D = node_var
				node.visible = not is_open
		previous_doors = open_doors.duplicate()
		cone_layer.queue_redraw()
	if panel != previous_panel and panel_sprite:
		var key := "panel_" + panel
		if assets.props.has(key):
			panel_sprite.texture = assets.props[key]
		previous_panel = panel


# --- Prison Architect 1 Animated 2D Characters ---

func _style_tag(label: Label, font_size: int) -> void:
	label.material = unshaded
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", Color("0d141c"))
	label.add_theme_constant_override("outline_size", 4)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE


func make_character(kind: String) -> Node2D:
	var root := Node2D.new()
	root.hide()
	entities_layer.add_child(root)
	if kind in ["Navigator", "Smuggler"]:
		player_nodes[kind] = root

	var shadow := Sprite2D.new()
	shadow.name = "Shadow"
	shadow.texture = assets.char_shadow
	shadow.scale = Vector2(0.56, 0.56)
	shadow.position.y = 19.0
	root.add_child(shadow)

	var body := Sprite2D.new()
	body.name = "Body"
	var charset: Dictionary = assets.characters.get(kind, assets.characters["Prisoner"])
	body.texture = charset["front"]
	body.scale = Vector2(0.56, 0.56)
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	root.add_child(body)

	# Iconic Prison Architect floating animated hands!
	var hand_tex: Texture2D = assets.characters["hand_light"] if kind in ["Navigator", "Guard"] else assets.characters["hand_med"]
	var left_hand := Sprite2D.new()
	left_hand.name = "LeftHand"
	left_hand.texture = hand_tex
	left_hand.scale = Vector2(0.54, 0.54)
	left_hand.position = Vector2(-14.5, 4.0)
	root.add_child(left_hand)

	var right_hand := Sprite2D.new()
	right_hand.name = "RightHand"
	right_hand.texture = hand_tex
	right_hand.scale = Vector2(0.54, 0.54)
	right_hand.position = Vector2(14.5, 4.0)
	root.add_child(right_hand)

	if kind == "Guard":
		var torch := Sprite2D.new()
		torch.name = "Torch"
		torch.material = unshaded
		torch.texture = assets.guard_torch
		torch.offset.x = 12.0
		torch.scale = Vector2(0.56, 0.56)
		torch.hide()
		root.add_child(torch)

	# Carried bulky timber plank (hidden unless carrying heavy item)
	var cargo := Sprite2D.new()
	cargo.name = "Cargo"
	cargo.texture = assets.characters["timber_carry"]
	cargo.scale = Vector2(0.58, 0.58)
	cargo.position = Vector2(0.0, 9.0)
	cargo.hide()
	root.add_child(cargo)

	# Subtle role/status pill tag below feet (classic Prison Architect "Stationed" pill!)
	if kind in ["Navigator", "Smuggler", "Guard"]:
		var tag_bg := ColorRect.new()
		tag_bg.name = "TagBg"
		tag_bg.color = Color(0.08, 0.11, 0.14, 0.78)
		tag_bg.material = unshaded
		tag_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_bg.size = Vector2(72.0 if kind == "Guard" else 52.0, 18.0)
		tag_bg.position = Vector2(-tag_bg.size.x * 0.5, 23.0)
		tag_bg.z_index = 7
		root.add_child(tag_bg)

		var tag := Label.new()
		tag.name = "Tag"
		root.add_child(tag)
		tag.text = "NAV" if kind == "Navigator" else ("SMUG" if kind == "Smuggler" else "Patrol")
		_style_tag(tag, 10)
		tag.modulate = Color("7ef0d6") if kind == "Navigator" else (Color("ffc27a") if kind == "Smuggler" else Color("d6e2e8"))
		tag.size = tag_bg.size
		tag.position = tag_bg.position
		tag.z_index = 7

	root.set_meta("kind", kind)
	root.set_meta("walk_phase", 0.0)
	return root


func animate_character(
		node: Node2D,
		target_pos: Vector2,
		delta: float,
		is_heavy := false,
		is_crouched := false,
		facing_override := Vector2.ZERO
) -> void:
	var prev := node.position
	var snapped := prev.distance_to(target_pos) > TILE * 2.5
	node.position = target_pos if snapped else prev.lerp(target_pos, 1.0 - exp(-22.0 * delta))
	var step := Vector2.ZERO if snapped else node.position - prev
	var moving := step.length() > 10.0 * maxf(delta, 0.001)
	var dir := facing_override
	if dir.is_zero_approx() and moving:
		dir = step

	var kind := str(node.get_meta("kind", "Prisoner"))
	var body: Sprite2D = node.get_node("Body")
	var lh: Sprite2D = node.get_node("LeftHand")
	var rh: Sprite2D = node.get_node("RightHand")
	var cargo: Sprite2D = node.get_node("Cargo")
	var last := str(node.get_meta("last_facing", "front"))
	var facing := last
	if not dir.is_zero_approx():
		# Dead band around diagonals prevents flicker as directions are rounded.
		var threshold := 0.88 if last == "side" else 1.12
		if absf(dir.x) > absf(dir.y) * threshold:
			facing = "side"
		else:
			facing = "back" if dir.y < 0.0 else "front"
		body.flip_h = facing == "side" and dir.x < 0.0
	if facing != last:
		node.set_meta("last_facing", facing)
		var charset: Dictionary = assets.characters.get(kind, assets.characters["Prisoner"])
		body.texture = charset[facing]
		# Shadow stays first. The body covers both hands only when facing away.
		node.move_child(body, 3 if facing == "back" else 1)

	var swing := 0.0
	if moving:
		var phase := float(node.get_meta("walk_phase")) + delta * (9.5 if is_crouched else 13.5)
		node.set_meta("walk_phase", phase)
		swing = sin(phase)
		body.rotation = swing * 0.08
	else:
		body.rotation = 0.0 if snapped else lerpf(body.rotation, 0.0, clampf(delta * 12.0, 0.0, 1.0))
	body.scale = Vector2(0.56, 0.48 if is_crouched else 0.56)
	body.position.y = (3.5 if is_crouched else 0.0) - absf(swing) * 3.0
	if node.get_meta("npc_state", "") == "working_out":
		body.position.y = -absf(sin(anim_time * 5.0 + node.position.x)) * 4.0
	body.modulate = Color(0.84, 0.90, 0.96, 0.94) if is_crouched else Color.WHITE

	cargo.visible = is_heavy
	lh.visible = facing != "side"
	var side_sign := -1.0 if body.flip_h else 1.0
	if facing == "side":
		rh.position = Vector2(side_sign * (5.0 + swing * 3.0), 8.5 if is_heavy else 4.0)
	else:
		var reach := 12.5 if facing == "back" else 14.5
		lh.position = Vector2(-reach, 8.5 if is_heavy else 4.0 + swing * 3.0)
		rh.position = Vector2(reach, 8.5 if is_heavy else 4.0 - swing * 3.0)
	if kind == "Guard":
		if node.get_meta("radioing", false):
			if facing == "side":
				rh.position = Vector2(side_sign * 7.0, -5.0)
			else:
				lh.position = Vector2(-11.0, -6.0)
		var torch: Sprite2D = node.get_node("Torch")
		torch.visible = node.get_meta("flashlight", false)
		torch.position = rh.position + body.position
		torch.rotation = dir.angle()
	lh.position += body.position
	rh.position += body.position


func update_dynamic(next: Dictionary) -> void:
	dynamic_state = next
	if overlay_layer:
		cone_layer.queue_redraw()
		overlay_layer.queue_redraw()

	if next.is_empty():
		for bubble in speech_bubbles.values():
			bubble.hide()
		for gn_var in guard_nodes.values():
			(gn_var as Node2D).hide()
		for nn_var in npc_nodes.values():
			(nn_var as Node2D).hide()
		for in_var in item_nodes.values():
			(in_var as Node2D).hide()
		for dn_var in distractor_nodes.values():
			(dn_var as Node2D).hide()
		for al_var in activity_labels.values():
			(al_var as Label).hide()
		for cn_var in camera_nodes.values():
			(cn_var as Node2D).hide()
		if power_label:
			power_label.hide()
		blackout_active = false
		for cl in ceiling_lights:
			cl.visible = true
		if tunnel_entry_node:
			tunnel_entry_node.hide()
		if tunnel_exit_node:
			tunnel_exit_node.hide()
		if boat_hull_label:
			boat_hull_label.hide()
		if boat_test_node:
			boat_test_node.hide()
		return

	var routine: Dictionary = next.get("routine", {})
	target_phase = str(routine.get("phase", "free_time"))
	var power: Dictionary = next.get("power", {})
	blackout_active = bool(power.get("blackout", false))
	for cl in ceiling_lights:
		cl.visible = not blackout_active

	# Update Guards
	var guards: Dictionary = next.get("guards", {})
	for id_var in guard_nodes:
		var gid := str(id_var)
		if not guards.has(gid):
			(guard_nodes[gid] as Node2D).hide()

	for id_var in guards:
		var gid := str(id_var)
		var g: Dictionary = guards[gid]
		if not guard_nodes.has(gid):
			var created_g := make_character("Guard")
			var alert := Label.new()
			alert.name = "Alert"
			_style_tag(alert, 18)
			alert.size = Vector2(90.0, 28.0)
			alert.position = Vector2(-45.0, -61.0)
			alert.z_index = 7
			created_g.add_child(alert)
			guard_nodes[gid] = created_g
		var gnode: Node2D = guard_nodes[gid]
		var gpos := world_position(g.pos)
		var gdir := Vector2(float(g.dir[0]), float(g.dir[1]))
		var was_visible := gnode.visible
		if not was_visible:
			gnode.position = gpos
		gnode.set_meta("target_pos", gpos)
		gnode.set_meta("target_dir", gdir)
		gnode.show()

		var state := str(g.get("state", "patrol"))
		var radioing := bool(g.get("radioing", false))
		gnode.set_meta("radioing", radioing)
		gnode.set_meta("flashlight", bool(g.get("flashlight", false)))
		var alert_lbl: Label = gnode.get_node("Alert")
		var tag_lbl: Label = gnode.get_node("Tag")
		if radioing:
			alert_lbl.text = "RADIO!"
			alert_lbl.modulate = Color("5ef0ff")
			tag_lbl.text = "Calling..."
			tag_lbl.modulate = Color("5ef0ff")
		elif state == "curious":
			alert_lbl.text = "?"
			alert_lbl.modulate = Color("ffcf4d")
			tag_lbl.text = "Curious"
			tag_lbl.modulate = Color("ffcf4d")
		elif state == "investigating":
			alert_lbl.text = "!"
			alert_lbl.modulate = Color("ff7847")
			tag_lbl.text = "Alert!"
			tag_lbl.modulate = Color("ff7847")
		elif state == "frisking":
			alert_lbl.text = "FRISK!"
			alert_lbl.modulate = Color("ff4d4d")
			tag_lbl.text = "Frisking"
			tag_lbl.modulate = Color("ff4d4d")
		else:
			alert_lbl.text = ""
			tag_lbl.text = "Patrol"
			tag_lbl.modulate = Color("c9d8e0")

	# Update Collectible World Items
	var seen_items := {}
	var world_items: Array = next.get("items", [])
	for item_var in world_items:
		var item: Dictionary = item_var
		var iid := str(item.id)
		seen_items[iid] = true
		if not item_nodes.has(iid):
			var holder := Node2D.new()
			holder.z_index = 19
			var sp := Sprite2D.new()
			var cat := str(item.get("category", "discreet"))
			sp.texture = assets.items.get(iid, assets.items.get(cat, assets.items["discreet"]))
			sp.scale = Vector2(0.76, 0.76)
			holder.add_child(sp)
			var ilbl := Label.new()
			ilbl.text = str(item.get("name", iid))
			ilbl.add_theme_font_size_override("font_size", 11)
			ilbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			ilbl.modulate = Color("8ef0c8") if cat == "concealable" else (Color("ffe082") if cat == "discreet" else Color("ff9e6b"))
			ilbl.size = Vector2(120.0, 18.0)
			ilbl.position = Vector2(-60.0, 18.0)
			holder.add_child(ilbl)
			add_child(holder)
			item_nodes[iid] = holder
		var inode: Node2D = item_nodes[iid]
		var ipos := world_position(item.pos)
		inode.position = ipos
		inode.set_meta("base_y", ipos.y)
		inode.show()
	for id_var in item_nodes:
		var iid := str(id_var)
		if not seen_items.has(iid):
			(item_nodes[iid] as Node2D).hide()

	# Update Distractors (Laundry Cart / Tray Rack / Compressor)
	var distractors: Array = next.get("distractors", [])
	for dist_var in distractors:
		var dist: Dictionary = dist_var
		var did := str(dist.id)
		if not distractor_nodes.has(did):
			var dholder := Node2D.new()
			dholder.z_index = 13
			var sp := Sprite2D.new()
			sp.name = "Icon"
			sp.texture = assets.items["distractor"]
			sp.scale = Vector2(0.92, 0.92)
			dholder.add_child(sp)
			var dlbl := Label.new()
			dlbl.text = str(dist.get("name", did))
			dlbl.add_theme_font_size_override("font_size", 11)
			dlbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			dlbl.modulate = Color("ffd97d")
			dlbl.size = Vector2(130.0, 18.0)
			dlbl.position = Vector2(-65.0, 20.0)
			dholder.add_child(dlbl)
			add_child(dholder)
			distractor_nodes[did] = dholder
		var dnode: Node2D = distractor_nodes[did]
		dnode.position = world_position(dist.pos)
		var dicon: Sprite2D = dnode.get_node("Icon")
		dicon.modulate = Color("ffe082") if bool(dist.get("active", false)) else (Color.WHITE if float(dist.get("cooldown", 0.0)) <= 0.0 else Color("8a9aa3"))
		dnode.show()

	# Update Tunnel Entry & Coastal Exit visuals
	if next.has("tunnel"):
		_update_tunnel_nodes(next["tunnel"])
	if next.has("boat"):
		_update_boat_nodes(next["boat"])
	_update_npc_nodes(next.get("npcs", []))
	if next.has("activities"):
		_update_activity_labels(next["activities"])
	_update_camera_nodes(next.get("cameras", []))
	if not power.is_empty():
		_update_power_label(power)


func _update_camera_nodes(cameras: Array) -> void:
	var seen := {}
	for c_var in cameras:
		var cam: Dictionary = c_var
		var cid := str(cam.id)
		seen[cid] = true
		if not camera_nodes.has(cid):
			var holder := Node2D.new()
			holder.z_index = 21
			var sp := Sprite2D.new()
			sp.name = "Lens"
			sp.texture = assets.props["cctv_cam"]
			sp.scale = Vector2(0.75, 0.75) if str(cam.kind) == "cctv" else Vector2(0.95, 0.95)
			holder.add_child(sp)
			var clbl := Label.new()
			clbl.name = "Tag"
			_style_tag(clbl, 10)
			clbl.z_index = 6
			clbl.size = Vector2(120.0, 16.0)
			clbl.position = Vector2(-60.0, -32.0)
			holder.add_child(clbl)
			add_child(holder)
			camera_nodes[cid] = holder
		var cnode: Node2D = camera_nodes[cid]
		cnode.position = world_position(cam.pos)
		var lens: Sprite2D = cnode.get_node("Lens")
		var dir := Vector2(float(cam.dir[0]), float(cam.dir[1]))
		lens.rotation = dir.angle()
		var powered := bool(cam.get("powered", true))
		var alert := float(cam.get("alert", 0.0))
		lens.modulate = Color("556470") if not powered else (Color("ff665c") if alert > 0.2 else Color.WHITE)
		var clbl: Label = cnode.get_node("Tag")
		if not powered:
			clbl.text = "OFFLINE"
			clbl.modulate = Color("6de8ff")
		elif alert > 0.2:
			clbl.text = "ALARM!"
			clbl.modulate = Color("ff4d42")
		else:
			clbl.text = "SPOTLIGHT" if str(cam.kind) == "spotlight" else "CCTV"
			clbl.modulate = Color("ffe082") if str(cam.kind) == "spotlight" else Color("ff9e96")
		cnode.show()
	for cid in camera_nodes:
		if not seen.has(cid):
			camera_nodes[cid].hide()


func _update_power_label(power: Dictionary) -> void:
	if not power_label:
		power_label = Label.new()
		power_label.add_theme_font_size_override("font_size", 11)
		power_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		power_label.size = Vector2(190.0, 20.0)
		power_label.z_index = 22
		add_child(power_label)
	power_label.position = world_position(power.pos) + Vector2(-95.0, 20.0)
	if bool(power.get("blackout", false)):
		power_label.text = "BLACKOUT (%ds)" % int(ceil(float(power.get("remaining", 0.0))))
		power_label.modulate = Color("6de8ff")
	elif float(power.get("cooldown", 0.0)) > 0.0:
		power_label.text = "BREAKERS RESETTING (%ds)" % int(ceil(float(power.get("cooldown", 0.0))))
		power_label.modulate = Color("9ab2bd")
	else:
		power_label.text = "POWER BREAKERS [E]"
		power_label.modulate = Color("ffe042")
	power_label.show()


func _npc_kind_for(archetype: String) -> String:
	match archetype:
		"athlete": return "Athlete"
		"hustler": return "Hustler"
		"brawler": return "Brawler"
		"bookworm": return "Bookworm"
		"cook": return "Cook"
		_: return "Prisoner"


func _update_npc_nodes(npcs: Array) -> void:
	var seen := {}
	for n_var in npcs:
		var npc: Dictionary = n_var
		var nid := str(npc.id)
		seen[nid] = true
		if not npc_nodes.has(nid):
			var kind := _npc_kind_for(str(npc.get("archetype", "inmate")))
			var created := make_character(kind)
			var ntag := Label.new()
			ntag.name = "NpcTag"
			created.add_child(ntag)
			_style_tag(ntag, 10)
			ntag.size = Vector2(128.0, 16.0)
			ntag.position = Vector2(-64.0, -40.0)
			ntag.z_index = 7
			npc_nodes[nid] = created
		var nnode: Node2D = npc_nodes[nid]
		var npos := world_position(npc.pos)
		var ndir := Vector2(float(npc.dir[0]), float(npc.dir[1]))
		if not nnode.visible:
			nnode.position = npos
		nnode.set_meta("target_pos", npos)
		nnode.set_meta("target_dir", ndir)
		var st := str(npc.get("state", "idle"))
		nnode.set_meta("npc_state", st)
		var lbl: Label = nnode.get_node("NpcTag")
		var arch := str(npc.get("archetype", "inmate"))
		if st == "fighting":
			lbl.text = "BRAWL!"
			lbl.modulate = Color("ff5c52")
		elif arch == "brawler":
			lbl.text = str(npc.get("name", "Brawler"))
			lbl.modulate = Color("ff9e6b")
		elif arch == "cook":
			lbl.text = "Chef Sal"
			lbl.modulate = Color("f2ebd9")
		elif arch == "athlete" and st == "working_out":
			lbl.text = "Lifting"
			lbl.modulate = Color("8ef0c8")
		elif arch == "hustler" and st == "shooting_pool":
			lbl.text = str(npc.get("name", ""))
			lbl.modulate = Color("ffe082")
		else:
			lbl.text = ""
		if bool(npc.get("can_talk", arch == "brawler" and st != "fighting")):
			if lbl.text.is_empty():
				lbl.text = str(npc.get("name", ""))
			lbl.text += " [E]"
			lbl.modulate = Color("ffe082")
		_update_speech(nid, npc, nnode.position)
		nnode.show()
	for id_var in npc_nodes:
		var nid := str(id_var)
		if not seen.has(nid):
			(npc_nodes[nid] as Node2D).hide()
			if speech_bubbles.has(nid):
				speech_bubbles[nid].hide()


func _make_speech_bubble() -> PanelContainer:
	var bubble := PanelContainer.new()
	bubble.material = unshaded
	bubble.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var style := StyleBoxFlat.new()
	style.bg_color = Color("121b22ee")
	style.border_color = Color("86c5b6")
	style.set_border_width_all(1)
	style.set_corner_radius_all(5)
	style.content_margin_left = 9
	style.content_margin_right = 9
	style.content_margin_top = 5
	style.content_margin_bottom = 5
	bubble.add_theme_stylebox_override("panel", style)

	var label := Label.new()
	label.name = "Speech"
	label.material = unshaded
	label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.add_theme_font_size_override("font_size", 12)
	label.add_theme_color_override("font_color", Color("f4f1dc"))
	bubble.add_child(label)

	var pointer := Polygon2D.new()
	pointer.name = "Pointer"
	pointer.material = unshaded
	pointer.color = style.border_color
	pointer.polygon = PackedVector2Array([Vector2(-6, -1), Vector2(6, -1), Vector2(0, 6)])
	bubble.add_child(pointer)
	speech_layer.add_child(bubble)
	return bubble


func _update_speech(nid: String, npc: Dictionary, pos: Vector2) -> void:
	var speech := str(npc.get("speech", "")).strip_edges()
	var ttl := float(npc.get("speech_ttl", INF))
	if speech.is_empty() or ttl <= 0.0:
		if speech_bubbles.has(nid):
			speech_bubbles[nid].hide()
		return
	if not speech_bubbles.has(nid):
		speech_bubbles[nid] = _make_speech_bubble()
	var bubble: PanelContainer = speech_bubbles[nid]
	var label: Label = bubble.get_node("Speech")
	if label.text != speech:
		var font := label.get_theme_font("font")
		var width := font.get_string_size(speech, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x
		label.custom_minimum_size.x = clampf(ceilf(width), 28.0, 210.0)
		label.size.x = label.custom_minimum_size.x
		label.text = speech
		bubble.reset_size()
	bubble.set_meta("ttl", ttl)
	bubble.show()
	_position_speech(bubble, pos, 0.0)


func _position_speech(bubble: PanelContainer, pos: Vector2, delta: float) -> void:
	if not bubble.visible:
		return
	var ttl := float(bubble.get_meta("ttl")) - delta
	bubble.set_meta("ttl", ttl)
	bubble.visible = ttl > 0.0
	bubble.modulate.a = smoothstep(0.0, 0.6, ttl)
	var anchor := Vector2(bubble.size.x * 0.5, bubble.size.y)
	bubble.position = pos + Vector2(0, -48) - anchor
	bubble.get_node("Pointer").position = anchor


func _update_activity_labels(activities: Array) -> void:
	for a_var in activities:
		var act: Dictionary = a_var
		var aid := str(act.id)
		if not activity_labels.has(aid):
			var lbl := Label.new()
			lbl.add_theme_font_size_override("font_size", 11)
			lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			lbl.size = Vector2(180.0, 20.0)
			lbl.z_index = 21
			lbl.modulate = Color("7ef0d6")
			add_child(lbl)
			activity_labels[aid] = lbl
		var l: Label = activity_labels[aid]
		l.position = world_position(act.pos) + Vector2(-90.0, 18.0)
		l.text = "%s [E]" % str(act.name).to_upper()
		l.show()


func _update_tunnel_nodes(tunnel: Dictionary) -> void:
	if not tunnel_entry_node:
		tunnel_entry_node = Node2D.new()
		tunnel_entry_node.z_index = 14
		var sp := Sprite2D.new()
		sp.name = "Sprite"
		sp.scale = Vector2(0.82, 0.82)
		tunnel_entry_node.add_child(sp)
		var lbl := Label.new()
		lbl.name = "Tag"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.size = Vector2(140.0, 18.0)
		lbl.position = Vector2(-70.0, 22.0)
		tunnel_entry_node.add_child(lbl)
		add_child(tunnel_entry_node)

	if not tunnel_exit_node:
		tunnel_exit_node = Node2D.new()
		tunnel_exit_node.z_index = 14
		var sp2 := Sprite2D.new()
		sp2.name = "Sprite"
		sp2.scale = Vector2(0.88, 0.88)
		tunnel_exit_node.add_child(sp2)
		var lbl2 := Label.new()
		lbl2.name = "Tag"
		lbl2.add_theme_font_size_override("font_size", 12)
		lbl2.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl2.size = Vector2(170.0, 20.0)
		lbl2.position = Vector2(-85.0, 26.0)
		tunnel_exit_node.add_child(lbl2)
		add_child(tunnel_exit_node)

	var is_open := bool(tunnel.get("open", false))
	var is_covered := bool(tunnel.get("covered", false))
	var stage := int(tunnel.get("stage", 0))
	var stages := int(tunnel.get("stages", 3))
	tunnel_entry_node.position = world_position(tunnel.entry)
	var esp: Sprite2D = tunnel_entry_node.get_node("Sprite")
	var elbl: Label = tunnel_entry_node.get_node("Tag")
	if is_covered:
		esp.texture = assets.props["rug_red"]
		esp.scale = Vector2(0.74, 0.74)
		elbl.text = "RUG COVERED [T]"
		elbl.modulate = Color("8ef0c8")
	elif is_open:
		esp.texture = assets.props["tunnel_open"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "TUNNEL OPEN [E] · [T] COVER"
		elbl.modulate = Color("6ef5b8")
	elif stage == 0:
		esp.texture = assets.props["tunnel_mark"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "DIG SPOT (0/%d)" % stages
		elbl.modulate = Color("d9ceb8")
	elif stage == 1:
		esp.texture = assets.props["tunnel_stage1"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "EXPOSED (%d/%d) · [T] COVER" % [stage, stages]
		elbl.modulate = Color("f2d06b")
	else:
		esp.texture = assets.props["tunnel_stage2"]
		esp.scale = Vector2(0.82, 0.82)
		elbl.text = "EXPOSED (%d/%d) · [T] COVER" % [stage, stages]
		elbl.modulate = Color("ffa85c")
	tunnel_entry_node.show()

	tunnel_exit_node.position = world_position(tunnel.exit)
	var xsp: Sprite2D = tunnel_exit_node.get_node("Sprite")
	var xlbl: Label = tunnel_exit_node.get_node("Tag")
	var ready_list: Array = tunnel.get("ready", [])
	if is_open:
		xsp.texture = assets.props["tunnel_open"]
		xlbl.text = "ESCAPE EXIT (%d/2)" % ready_list.size()
		xlbl.modulate = Color("6ef5b8")
	else:
		xsp.texture = assets.props["tunnel_exit_closed"]
		xlbl.text = ""
	tunnel_exit_node.show()


func _update_boat_nodes(boat: Dictionary) -> void:
	var repaired := bool(boat.get("repaired", false))
	var delivered := bool(boat.get("timber_delivered", false))
	var slot := int(boat.get("slot", 0))
	var test_res := str(boat.get("test_result", ""))
	var boarded: Array = boat.get("boarded", [])

	if boat_sprite:
		boat_sprite.texture = assets.props["boat_repaired"] if repaired else assets.props["boat"]

	if not boat_hull_label:
		boat_hull_label = Label.new()
		boat_hull_label.add_theme_font_size_override("font_size", 12)
		boat_hull_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		boat_hull_label.size = Vector2(220.0, 22.0)
		boat_hull_label.z_index = 22
		add_child(boat_hull_label)
	var hull_pos := world_position(boat.hull_station)
	boat_hull_label.position = hull_pos + Vector2(-70.0, -52.0)
	if repaired:
		boat_hull_label.text = "BOARD BOAT [E] (%d/2)" % boarded.size()
		boat_hull_label.modulate = Color("6ef5b8")
	elif delivered:
		boat_hull_label.text = "ALIGN PLANK [E] (Slot %s)" % (str(slot) if slot > 0 else "-")
		boat_hull_label.modulate = Color("ffe082")
	else:
		boat_hull_label.text = "DAMAGED BOAT · BRING TIMBER"
		boat_hull_label.modulate = Color("f0a875")
	boat_hull_label.show()

	if not boat_test_node:
		boat_test_node = Node2D.new()
		boat_test_node.z_index = 14
		var sp := Sprite2D.new()
		sp.texture = assets.props["dock_lever"]
		sp.scale = Vector2(0.85, 0.85)
		boat_test_node.add_child(sp)
		var lbl := Label.new()
		lbl.name = "Tag"
		lbl.add_theme_font_size_override("font_size", 11)
		lbl.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		lbl.size = Vector2(180.0, 20.0)
		lbl.position = Vector2(-90.0, 22.0)
		boat_test_node.add_child(lbl)
		add_child(boat_test_node)

	boat_test_node.position = world_position(boat.test_station)
	var tlbl: Label = boat_test_node.get_node("Tag")
	if repaired:
		tlbl.text = "HULL TEST: OK!"
		tlbl.modulate = Color("6ef5b8")
	elif delivered:
		if test_res == "too_bow":
			tlbl.text = "TEST [E] · SHIFT STERN ->"
			tlbl.modulate = Color("ff8c5a")
		elif test_res == "too_stern":
			tlbl.text = "TEST [E] · <- SHIFT BOW"
			tlbl.modulate = Color("ff8c5a")
		else:
			tlbl.text = "DOCK TEST LEVER [E]"
			tlbl.modulate = Color("ffe082")
	else:
		tlbl.text = "TEST LEVER"
		tlbl.modulate = Color("9ab2bd")
	boat_test_node.show()


func _guard_position(gid: String, guard: Dictionary) -> Vector2:
	var node: Node2D = guard_nodes.get(gid)
	return node.position if node else world_position(guard.pos)


func _player_position(role: String, fallback: Array) -> Vector2:
	var node: Node2D = player_nodes.get(role)
	if is_instance_valid(node) and node.visible:
		return node.position
	return world_position(fallback)


# Grid DDA. Distances to the next vertical and horizontal boundaries are in pixels.
# The one-cell solid rim lets every ray stop without scanning strings or door lists.
func _sight_ray(origin: Vector2, dir: Vector2, reach: float) -> Vector2:
	var x := floori(origin.x / TILE)
	var y := floori(origin.y / TILE)
	if x < 0 or y < 0 or x >= map_w or y >= map_h:
		return origin
	var stride := map_w + 2
	var cell := (y + 1) * stride + x + 1
	if sight_grid[cell]:
		return origin
	var step_x := 1 if dir.x > 0 else -1
	var step_y := stride if dir.y > 0 else -stride
	var dx := TILE / absf(dir.x) if dir.x != 0.0 else INF
	var dy := TILE / absf(dir.y) if dir.y != 0.0 else INF
	var tx := ((x + int(dir.x > 0)) * TILE - origin.x) / dir.x if dir.x != 0.0 else INF
	var ty := ((y + int(dir.y > 0)) * TILE - origin.y) / dir.y if dir.y != 0.0 else INF
	while minf(tx, ty) < reach:
		var distance := minf(tx, ty)
		if absf(tx - ty) < 0.00001:
			# The server counts grazing either solid corner as an intersection.
			if sight_grid[cell + step_x] or sight_grid[cell + step_y]:
				return origin + dir * distance
			cell += step_x + step_y
			tx += dx
			ty += dy
		elif tx < ty:
			cell += step_x
			tx += dx
		else:
			cell += step_y
			ty += dy
		if sight_grid[cell]:
			return origin + dir * distance
	return origin + dir * reach


func _draw_cone(canvas: Node2D, center: Vector2, source: Dictionary, reach: float,
		fov: float, rays: int, color: Color, stroke: float) -> void:
	var dir := Vector2(float(source.dir[0]), float(source.dir[1]))
	if dir.is_zero_approx() or reach <= 0.0 or fov <= 0.0:
		return
	var angle := dir.angle() - fov * 0.5
	var pts := PackedVector2Array([center])
	for i in rays:
		var ray := Vector2.from_angle(angle + fov * i / (rays - 1))
		var hit := _sight_ray(center, ray, reach)
		if hit != center:
			pts.append(hit)
	if pts.size() < 3:
		return
	canvas.draw_colored_polygon(pts, color)
	pts.append(center)
	canvas.draw_polyline(pts, Color(color, minf(color.a + 0.30, 0.88)), stroke)


func _draw_vision(canvas: Node2D) -> void:
	var guards: Dictionary = dynamic_state.get("guards", {})
	for gid in guards:
		var g: Dictionary = guards[gid]
		var center := _guard_position(gid, g)
		var flashlight := bool(g.get("flashlight", false))
		var col := Color(1.0, 0.96, 0.78, 0.42) if flashlight else Color(0.98, 0.88, 0.38, 0.22)
		match g.get("state", "patrol"):
			"curious":
				col = Color(1.0, 0.74, 0.22, 0.34 if flashlight else 0.30)
			"investigating":
				col = Color(1.0, 0.42, 0.20, 0.38 if flashlight else 0.34)
			"frisking":
				col = Color(0.96, 0.20, 0.22, 0.42)
		var hud_state: Dictionary = dynamic_state.get("hud", {})
		var crouch_scale := 0.72 if bool(hud_state.get("crouching", false)) and str(hud_state.get("bulky", "")).is_empty() else 1.0
		_draw_cone(canvas, center, g, float(g.get("vision_range", 6.0)) * crouch_scale * TILE,
				deg_to_rad(float(g.get("fov_deg", 85.0))), 72, col, 2.0 if flashlight else 1.6)
		canvas.draw_arc(center, TILE * 0.4, 0.0, TAU, 32, Color(col, 0.62), 1.6)

	for cam: Dictionary in dynamic_state.get("cameras", []):
		if not bool(cam.get("powered", true)):
			continue
		var alert := clampf(float(cam.get("alert", 0.0)), 0.0, 1.0)
		var spot := str(cam.get("kind", "cctv")) == "spotlight"
		var col := Color(1.0, 0.94, 0.68, 0.28) if spot else Color(0.98, 0.28, 0.30, 0.14)
		if alert > 0.3:
			col = Color(1.0, 0.24, 0.20, 0.30)
		col.a += alert * 0.28
		_draw_cone(canvas, world_position(cam.pos), cam, float(cam.get("range", 7.0)) * TILE,
				deg_to_rad(float(cam.get("fov_deg", 50.0))), 56, col, 2.0)


func _draw_dynamic_overlay(canvas: Node2D) -> void:
	if dynamic_state.is_empty():
		return

	var guards: Dictionary = dynamic_state.get("guards", {})
	for gid in guards:
		var g: Dictionary = guards[gid]
		var center := _guard_position(gid, g)
		if bool(g.get("radioing", false)):
			var rw := 16.0 + fmod(anim_time * 48.0, 32.0)
			canvas.draw_arc(center + Vector2(0.0, -18.0), rw, 0.0, TAU, 32, Color(0.35, 0.94, 1.0, 0.85), 2.5)

		if g.has("patrol_preview"):
			var preview: Dictionary = g.patrol_preview
			var nxt := world_position(preview.next)
			var col := Color("ff7545ed") if preview.get("chasing", false) else Color("52f2d6e6")
			canvas.draw_arc(nxt, 15.0, 0.0, TAU, 24, col, 2.5)
			if center.distance_to(nxt) > 24.0:
				var dir := center.direction_to(nxt)
				var tip := nxt - dir * 15.0
				var wing := dir.orthogonal() * 5.0
				var base := tip - dir * 9.0
				canvas.draw_line(center, base, col, 2.5)
				canvas.draw_colored_polygon(PackedVector2Array([tip, base + wing, base - wing]), col)

		var suspicion := clampf(float(g.get("suspicion", 0.0)), 0.0, 1.0)
		if suspicion > 0.05:
			var bar := Rect2(center + Vector2(-17, -31), Vector2(34, 4))
			var col := Color("ffe264").lerp(Color("ff923b"), minf(1.0, suspicion * 2.0))
			col = col.lerp(Color("ff4039"), maxf(0.0, suspicion * 2.0 - 1.0))
			canvas.draw_rect(bar.grow(1.5), Color("101921"))
			canvas.draw_rect(bar, Color("47505b"))
			bar.size.x *= suspicion
			canvas.draw_rect(bar, col)

	# 2. Active ambient sound masks
	for mask_var in dynamic_state.get("ambient_masks", []):
		var mask: Dictionary = mask_var
		if bool(mask.get("active", false)):
			var mp := world_position(mask.pos)
			var mr := float(mask.radius) * TILE
			canvas.draw_circle(mp, mr, Color(0.28, 0.85, 0.95, 0.09))
			canvas.draw_arc(mp, mr, 0.0, TAU, 36, Color(0.28, 0.85, 0.95, 0.60), 2.2)

	# 3. Active distractor noise zones
	for dist_var in dynamic_state.get("distractors", []):
		var dist: Dictionary = dist_var
		if bool(dist.get("active", false)):
			var dp := world_position(dist.pos)
			var dr := float(dist.radius) * TILE
			canvas.draw_circle(dp, dr, Color(0.98, 0.78, 0.28, 0.10))
			canvas.draw_arc(dp, dr, 0.0, TAU, 36, Color(0.98, 0.78, 0.28, 0.72), 2.5)

	# 4. Expanding acoustic noise pulses
	for noise_var in dynamic_state.get("noises", []):
		var noise: Dictionary = noise_var
		var alpha := clampf(float(noise.get("alpha", 0.5)), 0.0, 1.0)
		var nr := maxf(float(noise.radius) * (1.0 - alpha * 0.45), 0.3) * TILE
		var col := Color(0.32, 0.85, 0.95, alpha * 0.85) if bool(noise.get("masked", false)) else Color(0.98, 0.44, 0.24, alpha * 0.92)
		canvas.draw_arc(world_position(noise.pos), nr, 0.0, TAU, 28, col, 2.8)

	# 5. Stashes & Pass-throughs
	for stash_var in dynamic_state.get("stashes", []):
		var stash: Dictionary = stash_var
		var stash_items: Array = stash.get("items", [])
		var scol := Color("f6d575") if not stash_items.is_empty() else Color("5ba8cc")
		canvas.draw_arc(world_position(stash.pos), 17.0, 0.0, TAU, 20, scol, 2.4)

	var hud: Dictionary = dynamic_state.get("hud", {})
	if panel_sprite and (hud.has("panel_repaired") or hud.has("panel_progress")):
		_draw_panel_status(canvas, panel_sprite.position, hud)
	var has_wire := false
	for item: Dictionary in hud.get("inventory", []):
		if item.get("id") == "copper_wire":
			has_wire = true
			break
	for pt_var in dynamic_state.get("pass_throughs", []):
		var pt: Dictionary = pt_var
		var has_item := not str(pt.get("item", "")).is_empty()
		var pcol := Color("ffe082") if has_item else Color("6ed4bc")
		if has_wire and pt.get("id") == "gallery_bars":
			var radius := 24.0 + 2.0 * sin(anim_time * 4.0)
			canvas.draw_arc(world_position(pt.pos), radius, 0.0, TAU, 32, Color("ffa55dbb"), 2.0)
		canvas.draw_arc(world_position(pt.pos), 19.0, 0.0, TAU, 20, pcol, 2.6)

	# 6. Tunnel digging progress bar & coastal escape rendezvous circle
	if dynamic_state.has("tunnel"):
		var tunnel: Dictionary = dynamic_state["tunnel"]
		var entry := world_position(tunnel.entry)
		var is_open := bool(tunnel.get("open", false))
		var progress := float(tunnel.get("progress", 0.0))
		var digging := bool(tunnel.get("digging", false))
		if not is_open and (progress > 0.001 or digging):
			var bar_w := 68.0
			var bar_h := 10.0
			var rect := Rect2(entry + Vector2(-bar_w * 0.5, -36.0), Vector2(bar_w, bar_h))
			canvas.draw_rect(rect.grow(2.0), INK)
			canvas.draw_rect(rect, Color("20282e"))
			var fill_col := Color("58e0c0") if str(tunnel.get("mode", "")) == "quiet" else Color("ffae42")
			canvas.draw_rect(Rect2(rect.position, Vector2(bar_w * clampf(progress, 0.0, 1.0), bar_h)), fill_col)
		if is_open:
			var exit_pos := world_position(tunnel.exit)
			var ready_count: int = (tunnel.get("ready", []) as Array).size()
			var r_px := 2.4 * TILE
			var pulse := 0.16 + 0.07 * sin(anim_time * 4.0)
			canvas.draw_circle(exit_pos, r_px, Color(0.28, 0.92, 0.62, pulse if ready_count > 0 else 0.10))
			canvas.draw_arc(exit_pos, r_px, 0.0, TAU, 36, Color(0.42, 0.96, 0.72, 0.90), 3.0)

	# 7. Repaired boat ready glow ring
	if dynamic_state.has("boat"):
		var boat: Dictionary = dynamic_state["boat"]
		if bool(boat.get("repaired", false)):
			var bpos := world_position(boat.board_pos)
			var boarded_count: int = (boat.get("boarded", []) as Array).size()
			var pulse2 := 0.16 + 0.07 * sin(anim_time * 4.0)
			canvas.draw_circle(bpos, 2.0 * TILE, Color(0.28, 0.92, 0.62, pulse2 if boarded_count > 0 else 0.10))
			canvas.draw_arc(bpos, 2.0 * TILE, 0.0, TAU, 36, Color(0.42, 0.96, 0.72, 0.90), 3.0)

	# 8. Activity station rings (2.5D Pool, Yard Gym, Cafeteria Counter) & Canteen Brawl burst!
	for a_var in dynamic_state.get("activities", []):
		var act: Dictionary = a_var
		var apos := world_position(act.pos)
		canvas.draw_arc(apos, 20.0, 0.0, TAU, 22, Color(0.45, 0.92, 0.80, 0.82), 2.5)

	var brawl: Dictionary = dynamic_state.get("brawl", {})
	if bool(brawl.get("active", false)):
		var br_pos := world_position(brawl.pos)
		var r_wave := (1.1 + 0.35 * sin(anim_time * 9.0)) * TILE
		canvas.draw_circle(br_pos, r_wave, Color(0.98, 0.28, 0.22, 0.22))
		canvas.draw_arc(br_pos, r_wave, 0.0, TAU, 28, Color(1.0, 0.42, 0.26, 0.92), 3.2)

	# 9. Power station
	var power: Dictionary = dynamic_state.get("power", {})
	if not power.is_empty():
		var ppos := world_position(power.pos)
		var pcol := Color("6de8ff") if bool(power.get("blackout", false)) else Color("ffe042")
		canvas.draw_arc(ppos, 22.0, 0.0, TAU, 24, pcol, 2.8)

	# 10. Proximity Voice waves & speaking radius ring
	var voice: Dictionary = dynamic_state.get("voice", {})
	if not voice.is_empty() and dynamic_state.has("position"):
		var role := str(dynamic_state.get("role", ""))
		var my_pos := _player_position(role, dynamic_state.position)
		var is_talking := local_talking or bool(voice.get("talking", false))
		if is_talking:
			var vr_px := float(voice.get("range", 12.0)) * TILE
			var in_r := bool(voice.get("in_range", false))
			var vcol := Color(0.32, 0.94, 0.76, 0.30) if in_r else Color(0.65, 0.72, 0.78, 0.20)
			canvas.draw_arc(my_pos, vr_px, 0.0, TAU, 48, vcol, 2.0)
			var w1 := 18.0 + fmod(anim_time * 52.0, 34.0)
			var w2 := 18.0 + fmod(anim_time * 52.0 + 17.0, 34.0)
			var wave_col := Color(1.0, 0.56, 0.28, 0.85) if bool(voice.get("guard_risk", false)) else Color(0.36, 0.96, 0.78, 0.85)
			canvas.draw_arc(my_pos, w1, 0.0, TAU, 22, wave_col, 2.4)
			canvas.draw_arc(my_pos, w2, 0.0, TAU, 22, Color(wave_col.r, wave_col.g, wave_col.b, 0.45), 1.8)
		if bool(voice.get("partner_talking", false)) and dynamic_state.has("partner"):
			var partner_role := "Smuggler" if role == "Navigator" else "Navigator"
			var p_pos := _player_position(partner_role, dynamic_state.partner)
			var pw := 18.0 + fmod(anim_time * 52.0, 34.0)
			canvas.draw_arc(p_pos, pw, 0.0, TAU, 22, Color(0.45, 0.95, 1.0, 0.85), 2.4)


func _draw_panel_status(canvas: Node2D, center: Vector2, hud: Dictionary) -> void:
	if not hud.get("panel_repaired", true):
		var screen := center + Vector2(0, -5)
		canvas.draw_rect(Rect2(screen - Vector2(11, 6), Vector2(22, 12)), Color("842c30"))
		var bolt := PackedVector2Array([screen + Vector2(3, -5), screen + Vector2(-3, 0),
				screen + Vector2(3, 0), screen + Vector2(-3, 5)])
		var spark := 0.65 + 0.35 * sin(anim_time * 12.0)
		canvas.draw_polyline(bolt, Color(1.0, 0.8, 0.44, spark), 2.0)
	var progress := clampi(int(hud.get("panel_progress", 0)), 0, 3)
	for i in 3:
		var led := center + Vector2((i - 1) * 7.5, 9.0)
		canvas.draw_circle(led, 3.5, INK)
		canvas.draw_circle(led, 2.2, Color("65ffd0") if i < progress else Color("63717c"))


func world_position(coords: Array) -> Vector2:
	return Vector2(float(coords[0]), float(coords[1])) * TILE
