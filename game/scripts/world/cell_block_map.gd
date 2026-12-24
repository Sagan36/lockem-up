extends Node2D

# Cutaway prison renderer using the server's movement grid as its floor plan.

const PAAssets := preload("res://scripts/world/pa_assets.gd")
const WaterShader := preload("res://shaders/water_ocean.gdshader")
const RayLightShader := preload("res://shaders/ray_light.gdshader")
const MAP_PATH := "res://maps/cell_block.json"
const Art := preload("res://scripts/world/inmate_art.gd")
const Details := preload("res://scripts/world/wing_details.gd")
var furnishings := {}
var power_pos: Array
var pier_origin := Vector2.ZERO
const TILE := 48.0
const INK := Color("201813")

var assets := PAAssets.new()
var flow: Dictionary
var map_version: int
var layout: Array
var sectors: Dictionary
var points: Dictionary
var raw_doors: Dictionary = {}
var door_defs := {}
var door_nodes := {}
var inmate_grilles: Array[Node2D] = []
var door_cells := {}
var sight_grid := PackedByteArray()
var panel_sprite: Sprite2D
var previous_doors: Array = []
var previous_panel := ""

var map_w := 0
var map_h := 0
var floor_sectors := {}
var world_tint: CanvasModulate
var ocean_backdrop: ColorRect
var ocean_mat: ShaderMaterial
var floor_layer: Node2D
var static_shadow_layer: Node2D
var shadow_layer: Node2D
var wall_layer: Node2D
var cone_layer: Node2D
var entities_layer: Node2D
var ray_light_layer: Node2D
var dynamic_light_layer: Node2D
var overlay_layer: Node2D
var speech_layer: Node2D
var unshaded := CanvasItemMaterial.new()
var ray_light_mat: ShaderMaterial
var dynamic_light_mat: ShaderMaterial
var dynamic_state := {}
var light_sources: Array = []
var light_cache_dirty := true
var last_light_phase := ""
var last_light_blackout := false
var shadow_vec := Vector2(10.0, 12.0)
var shadow_alpha := 0.28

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
			or not data.get("points") is Dictionary or not data.get("flow") is Dictionary
			or not data.flow.get("fixtures") is Array or not data.flow.get("signs") is Array
			or not data.flow.get("lights") is Array or not data.get("boat") is Dictionary):
		push_error("Cell Block map is missing or incompatible.")
		return false

	power_pos = data.power_station.position
	flow = data.flow
	furnishings.clear()
	pier_origin = world_position(data.flow.pier)
	for part: Array in flow.fixtures:
		furnishings[Vector2i(part[0],part[1])] = part[2]
	map_version = int(data.version)
	layout = data.layout
	sectors = data.sectors
	points = data.points
	raw_doors = data.doors
	map_h = layout.size()
	map_w = 0
	for line_var in layout:
		map_w = maxi(map_w, str(line_var).length())

	assets.build_all()
	unshaded.light_mode = CanvasItemMaterial.LIGHT_MODE_UNSHADED
	ray_light_mat = ShaderMaterial.new()
	ray_light_mat.shader = RayLightShader
	ray_light_mat.set_shader_parameter("intensity", 0.78)
	dynamic_light_mat = ShaderMaterial.new()
	dynamic_light_mat.shader = RayLightShader
	dynamic_light_mat.set_shader_parameter("intensity", 0.44)

	floor_sectors.clear()
	for sector_var in sectors:
		var sector_name: String = str(sector_var)
		var tiles_str: String = str(sectors[sector_name].tiles)
		for i in tiles_str.length():
			floor_sectors[tiles_str[i]] = sector_name

	door_defs.clear()
	door_nodes.clear()
	inmate_grilles.clear()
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
	world_tint.color = Color("e1d3c4")
	add_child(world_tint)

	# 0. GPU Shader Animated Coastal Ocean Backdrop (z = 1, tight margin for fast GPU fill)
	ocean_backdrop = ColorRect.new()
	ocean_backdrop.mouse_filter = Control.MOUSE_FILTER_IGNORE
	ocean_backdrop.position = Vector2(-14.0 * TILE, -14.0 * TILE)
	ocean_backdrop.size = Vector2(float(map_w + 28) * TILE, float(map_h + 28) * TILE)
	ocean_backdrop.z_index = 1
	ocean_mat = ShaderMaterial.new()
	ocean_mat.shader = WaterShader
	ocean_mat.set_shader_parameter("deep_color", Color("192329"))
	ocean_mat.set_shader_parameter("shallow_color", Color("303e3e"))
	ocean_backdrop.material = ocean_mat
	add_child(ocean_backdrop)

	# 1. Floor, island exterior, and wall AO layer (z = 2)
	floor_layer = _DrawLayer.new()
	floor_layer.z_index = 2
	floor_layer.draw_cb = _draw_floors_and_exterior
	add_child(floor_layer)

	# 1b. Static baked cast shadows from walls & furniture (drawn ONCE — zero per-frame tile loop!)
	static_shadow_layer = _DrawLayer.new()
	static_shadow_layer.z_index = 7
	static_shadow_layer.draw_cb = _draw_static_shadows
	add_child(static_shadow_layer)

	# 1c. Lightweight dynamic character shadows only (z = 8)
	shadow_layer = _DrawLayer.new()
	shadow_layer.z_index = 8
	shadow_layer.draw_cb = _draw_character_shadows
	add_child(shadow_layer)

	_build_floor_stencils()

	# 3. Furniture, cell details, room props, and exterior trees/watchtowers (z = 10..12)
	entities_layer = Node2D.new()
	entities_layer.z_index = 20
	entities_layer.y_sort_enabled = true
	add_child(entities_layer)

	_build_exterior_props()
	_build_layout_props(data.doors)
	_build_room_decor()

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

	# 5b. GPU-Shader Raytraced (DDA-occluded) static & emergency light pools (z = 24)
	ray_light_layer = _DrawLayer.new()
	ray_light_layer.z_index = 6
	ray_light_layer.material = ray_light_mat
	ray_light_layer.draw_cb = _draw_raytraced_lights
	add_child(ray_light_layer)

	# 5c. GPU-Shader real-time raytraced dynamic flashlights, searchlights & player halo (z = 25)
	dynamic_light_layer = _DrawLayer.new()
	dynamic_light_layer.z_index = 9
	dynamic_light_layer.material = dynamic_light_mat
	dynamic_light_layer.draw_cb = _draw_dynamic_ray_lights
	add_child(dynamic_light_layer)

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

	# 7. Raytraced overhead prison lights, security lamps & exterior floodlights
	_build_ceiling_lights()

	floor_layer.queue_redraw()
	static_shadow_layer.queue_redraw()
	shadow_layer.queue_redraw()
	wall_layer.queue_redraw()
	_rebuild_light_polygons()
	ray_light_layer.queue_redraw()
	return true


func _process(delta: float) -> void:
	anim_time += delta
	if world_tint:
		var target_col := Color("e1d3c4")
		var target_sv := Vector2(10.0, 12.0)
		var target_sa := 0.28
		if blackout_active:
			target_col = Color("615c59")
			target_sv = Vector2(-6.0, 14.0)
			target_sa = 0.36
		elif int(dynamic_state.get("layer", 1)) == -1:
			target_col = Color("987759")
		elif target_phase in ["roll_call", "free_time"]:
			target_sv = Vector2(26, 6)
			target_col = Color("f3d9b8")
		elif target_phase == "recreation":
			target_sv = Vector2(-32, 16)
			target_sa = .42
			target_col = Color("cf9868")
		elif target_phase in ["meal_time", "meal_call"]:
			target_col = Color("edc8a2")
			target_sv = Vector2(14.0, 9.0)
			target_sa = 0.30
		elif target_phase in ["night_call", "lockdown"]:
			target_col = Color("818fb3") if target_phase == "lockdown" else Color("ca9477")
			target_sv = Vector2(-9.0, 13.0)
			target_sa = 0.32
		var lerp_rate := clampf(delta * (4.0 if blackout_active else 2.2), 0.0, 1.0)
		world_tint.color = world_tint.color.lerp(target_col, lerp_rate)
		shadow_vec = shadow_vec.lerp(target_sv, lerp_rate)
		shadow_alpha = lerpf(shadow_alpha, target_sa, lerp_rate)
	if ocean_mat:
		if blackout_active:
			ocean_mat.set_shader_parameter("shimmer_strength", 0.12)
		elif target_phase in ["meal_time", "meal_call"]:
			ocean_mat.set_shader_parameter("glint_color", Color("ffd494"))
			ocean_mat.set_shader_parameter("shimmer_strength", 0.34)
		elif target_phase in ["night_call", "lockdown"]:
			ocean_mat.set_shader_parameter("glint_color", Color("8fb8e8"))
			ocean_mat.set_shader_parameter("shimmer_strength", 0.20)
		else:
			ocean_mat.set_shader_parameter("glint_color", Color("a4b7b3"))
			ocean_mat.set_shader_parameter("shimmer_strength", 0.28)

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

	# Rebuild & redraw static raytraced lights ONLY when doors/phase/blackout actually change!
	if light_cache_dirty or last_light_phase != target_phase or last_light_blackout != blackout_active or blackout_active:
		if light_cache_dirty:
			_rebuild_light_polygons()
		last_light_phase = target_phase
		last_light_blackout = blackout_active
		if ray_light_layer:
			ray_light_layer.queue_redraw()
	if shadow_layer and not dynamic_state.is_empty():
		shadow_layer.queue_redraw()
	if dynamic_light_layer and not dynamic_state.is_empty():
		dynamic_light_layer.queue_redraw()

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


func _floor_tex_for(mark: String, sector_name: String, tile: Vector2i) -> Texture2D:
	var material: String = {
		"underground": "maintenance", "clinic": "security", "visits": "wood",
		"reception": "security", "laundry": "canteen", "changing": "storage",
		"loading": "perimeter", "dorm": "cell", "exchange": "wood", "garden": "yard", "ring": "wood", "quarry": "maintenance",
		"coast": "sand", "library": "wood", "director": "wood", "mess_hall": "canteen",
		"security": "security", "maintenance": "maintenance", "storage": "storage",
		"perimeter": "perimeter", "corridor": "corridor",
	}.get(sector_name, "gallery")
	match mark:
		"w": material = "dock"
		"c": material = "yard"
		"y", "h": material = "path"
		".", "n", "s", "=": material = "cell"
	var slabs: Array = assets.floors.get(material + "_slabs", [])
	if not slabs.is_empty():
		return slabs[posmod(hash(tile), slabs.size())]
	return assets.floors[material]


func _draw_floors_and_exterior(canvas: Node2D) -> void:
	var grass_tex: Texture2D = assets.floors["yard"]
	var path_tex: Texture2D = assets.floors["path"]

	# 1. Island grassy landmass outside North, West, and East prison walls (ocean shader sits behind at z=1).
	var island_rect := Rect2(-10.0 * TILE, -10.0 * TILE, float(map_w + 20) * TILE, 68.0 * TILE)
	# Soft coastal surf foam + rocky shoreline rim
	canvas.draw_rect(island_rect.grow(22.0), Color("9dac9954"))
	canvas.draw_rect(island_rect.grow(11.0), Color("555549"))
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

	var fence_rect := Rect2(-3.2 * TILE, -3.2 * TILE, (float(map_w) + 6.4) * TILE, 61.2 * TILE)
	canvas.draw_rect(fence_rect, Color("3c474d"), false, 4.0)
	for ix in range(-3, map_w + 4, 2):
		canvas.draw_circle(Vector2(float(ix) * TILE, -3.2 * TILE), 4.0, INK)
	for iz in range(-3, 59, 2):
		canvas.draw_circle(Vector2(-3.2 * TILE, float(iz) * TILE), 4.0, INK)
		canvas.draw_circle(Vector2((float(map_w) + 3.2) * TILE, float(iz) * TILE), 4.0, INK)

	var ao_dark := Color(0.0, 0.0, 0.0, 0.24)
	var ao_soft := Color(0.0, 0.0, 0.0, 0.13)
	for z in map_h:
		var line: String = str(layout[z])
		for x in line.length():
			var mark := line[x]
			if mark in " ~Q#":
				continue
			var rect := Rect2(float(x) * TILE, float(z) * TILE, TILE, TILE)
			var sector_name: String = floor_sectors.get(mark, "")
			canvas.draw_texture_rect(_floor_tex_for(mark, sector_name, Vector2i(x, z)), rect, false)

			if mark not in "|=":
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

			if mark == ":" and z == 8:
				var lane := Rect2(rect.position + Vector2(0, 29), Vector2(TILE, 5))
				canvas.draw_rect(lane, Color("a47238b0"))
				for chip in 7:
					var scratch := posmod(hash(Vector3i(x, z, chip)), 46)
					canvas.draw_rect(Rect2(lane.position + Vector2(scratch, chip % 4), Vector2(2, 1)), Color("483729a0"))
			if mark == "+":
				var side := 1 if x + 1 < line.length() and line[x + 1] == "|" else -1
				for i in 2:
					var v := rect.get_center() + Vector2(side * (i * 10 - 5), 0)
					canvas.draw_polyline(PackedVector2Array([v + Vector2(-side * 6, -8), v + Vector2(side * 2, 0), v + Vector2(-side * 6, 8)]), Color("dea455bb"), 3, true)

	# Courtyard chalk court lines
	var court := Rect2(13.5 * TILE, 20.5 * TILE, 10.0 * TILE, 7.0 * TILE)
	canvas.draw_rect(court, Color(0.95, 0.96, 0.90, 0.42), false, 3.0)


func _draw_walls_and_bars(canvas: Node2D) -> void:
	for z in map_h:
		var line: String = layout[z]
		for x in line.length():
			if line[x] != "#" or (x >= 39 and x < 60 and z >= 50 and z < 65):
				continue
			var rect := Rect2(Vector2(x, z) * TILE, Vector2(TILE, TILE))
			var variant := posmod(hash(Vector2i(x, z)), 4)
			var exposed := not _is_wall(x, z + 1)
			var ledge := 15.0 if exposed else TILE
			canvas.draw_texture_rect(assets.walls["cap"][variant], Rect2(rect.position, Vector2(TILE, ledge)), false)
			if exposed:
				canvas.draw_texture_rect(assets.walls["face"][variant], Rect2(rect.position + Vector2(0, ledge), Vector2(TILE, 25)), false)
				canvas.draw_texture_rect(assets.walls["foot"][variant], Rect2(rect.position + Vector2(0, 40), Vector2(TILE, 8)), false)
				canvas.draw_line(rect.position + Vector2(0, ledge), rect.position + Vector2(TILE, ledge), INK, 2.0)
				canvas.draw_line(Vector2(rect.position.x, rect.end.y), rect.end, INK, 2.5)
			if not _is_wall(x - 1, z):
				canvas.draw_rect(Rect2(rect.position, Vector2(3, TILE)), Color("241b1680"))
			if not _is_wall(x + 1, z):
				canvas.draw_rect(Rect2(rect.position + Vector2(TILE - 5, 0), Vector2(5, TILE)), Color("241b16a0"))
			# Surface conduit along the cell row and the main service walls.
			if exposed and z in [0, 14, 17, 29] and x > 0 and x < map_w - 1:
				var a := rect.position + Vector2(0, 22)
				var b := a + Vector2(TILE, 0)
				canvas.draw_line(a, b, INK, 7.0)
				canvas.draw_line(a, b, Color("6b452f"), 4.5)
				canvas.draw_line(a - Vector2(0, 1), b - Vector2(0, 1), Color("9b6946"), 1.0)
				if x % 3 == 1:
					canvas.draw_rect(Rect2(a + Vector2(17, -4), Vector2(5, 8)), Color("463626"))
					canvas.draw_circle(a + Vector2(19, -2), 1.0, Color("a48a6b"))


func _add_sprite(tex: Texture2D, pos: Vector2, target_size: Vector2, z_idx: int, rot := 0.0) -> Sprite2D:
	var sp := Sprite2D.new()
	sp.texture = tex
	sp.position = pos
	sp.rotation = rot
	sp.z_index = z_idx
	sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS if tex is AtlasTexture else CanvasItem.TEXTURE_FILTER_LINEAR
	if tex and tex.get_width() > 0 and tex.get_height() > 0:
		sp.scale = Vector2(target_size.x / float(tex.get_width()), target_size.y / float(tex.get_height()))
	add_child(sp)
	return sp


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
		add_child(lbl)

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
		add_child(wlbl)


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
			sight_grid[cell] = int(mark in "#XFU " or (doors_data.has(mark) and doors_data[mark].access != "passage"))
			match mark:
				"=", "|":
					var fence := _make_door_node(center, mark == "|", "fixed", TILE)
					entities_layer.add_child(fence)
					if mark == "=":
						inmate_grilles.append(fence)
				"X":
					if furnishings.has(Vector2i(x,z)):
						_place_fixture(center, furnishings[Vector2i(x,z)])
					else:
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
				var vertical: bool = (z > 0 and str(layout[z - 1])[x] == mark) or (z + 1 < map_h and str(layout[z + 1])[x] == mark)
				var above: String = str(layout[z - 1]) if z > 0 else ""
				if (vertical and x < above.length() and above[x] == mark) or (not vertical and x > 0 and line[x - 1] == mark):
					continue
				var length := 1
				if vertical:
					while z + length < map_h:
						var row: String = layout[z + length]
						if x >= row.length() or row[x] != mark:
							break
						length += 1
				else:
					while x + length < line.length() and line[x + length] == mark:
						length += 1
				var axis := Vector2.DOWN if vertical else Vector2.RIGHT
				var gate_center := center + axis * TILE * (length - 1) * 0.5
				var door := _make_door_node(gate_center, vertical, access, TILE * length)
				entities_layer.add_child(door)
				door_nodes[door_id].append(door)


func _place_fixture(at: Vector2, kind: String) -> void:
	var unit := _DrawLayer.new()
	unit.position = at
	unit.z_index = 12
	unit.draw_cb = Details.fixture.bind(kind, assets.props)
	add_child(unit)


func _build_furniture_run(x: int, z: int, width: int, mark: String) -> void:
	var pos := Vector2(float(x) + float(width) * 0.5, float(z) + 0.5) * TILE
	var w := float(width) * TILE
	match mark:
		"O":
			_add_sprite(assets.props["bed"], pos, Vector2(w * 0.95, TILE * 1.84), 11)
		"T":
			var study_table := x > 0 and str(layout[z])[x - 1] == "b"
			var table: Texture2D = assets.props["office_desk" if study_table else "canteen_table"]
			_add_sprite(table, pos, Vector2(w * 0.98, TILE if study_table else TILE * 1.38), 11)
		"K":
			_add_sprite(assets.props["canteen_counter"], pos, Vector2(w * 0.98, TILE * 1.12), 11)
		"L":
			_add_sprite(assets.props["office_desk"], pos, Vector2(w * 0.96, TILE * 0.98), 11)
		"F":
			_add_sprite(assets.props["bookshelf"], pos, Vector2(w * 0.96, TILE * 0.88), 11)
		"U":
			for i in width:
				var at := Vector2(x + i + 0.5, z + 0.27) * TILE
				_add_sprite(assets.props["locker"], at, Vector2(TILE * 1.27, TILE * 1.55), 11)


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
		c.draw_colored_polygon(PackedVector2Array([left, right, right + lift, left + lift]), Color("1f17144f"))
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


func _draw_annex(c: Node2D) -> void:
	# Baked strata, shoring and survey paint around the excavated galleries.
	var rng := RandomNumberGenerator.new()
	rng.seed = 1923
	for z in range(50, 65):
		for x in range(39, 60):
			var at := Vector2(x, z) * TILE
			if layout[z][x] == "#":
				c.draw_rect(Rect2(at, Vector2.ONE * TILE), Color("211e1a"))
				for k in 6:
					var v := at + Vector2(rng.randf_range(6,42),rng.randf_range(6,42))
					var rad := rng.randf_range(6,15)
					c.draw_circle(v, rad, Color("171513"))
					c.draw_circle(v - Vector2(1,2), rad - 1, Color("42372e").darkened(rng.randf_range(.0,.48)))
			elif layout[z][x] == "_":
				for k in 12:
					c.draw_circle(at + Vector2(rng.randf_range(0,48),rng.randf_range(0,48)), rng.randf_range(1,3), Color("bea47b70"))
				if x % 4 == 0 and z in [53,60]:
					c.draw_texture_rect(assets.props.support, Rect2(at - Vector2(3,14), Vector2(54,58)), false)
					for i in 12:
						c.draw_circle(at + Vector2(24,7), 64 - i * 5, Color("ffac4210"))
					c.draw_circle(at + Vector2(24,7), 5, Color("ffe6af"))
	Details.pier(c,pier_origin-Vector2(TILE*2,0),TILE*4,TILE*7)
	for entry: Array in flow.signs:
		Details.sign(c, Vector2(entry[0],entry[1]) * TILE, entry)
	# Quarry tramway with sleepers and worn rail edges.
	c.draw_rect(Rect2(49 * TILE, 30 * TILE, 11 * TILE, 16 * TILE), Color("281b18a8"))
	for i in 32:
		var at := world_position(flow.rails) + Vector2(0, 0.25 + i * 0.5) * TILE
		c.draw_rect(Rect2(at - Vector2(35, 6), Vector2(70, 13)), INK)
		c.draw_rect(Rect2(at - Vector2(34, 5), Vector2(68, 9)), Color("724a30"))
	for sign_x in [-1, 1]:
		var start := world_position(flow.rails) + Vector2(sign_x * 22, 0)
		c.draw_line(start, start + Vector2.DOWN * TILE * 16, INK, 8)
		c.draw_line(start, start + Vector2.DOWN * TILE * 16, Color("97846a"), 4)
	# Ore follows the excavated wall, leaving the western passage clear.
	for i in 16:
		var y := (30.4 + i) * TILE
		var size := 68 + 13 * sin(i * 5.3)
		if i not in [5, 6, 7, 8]:
			c.draw_texture_rect(assets.props.ore, Rect2(49 * TILE - 16, y - size / 2, size, size), false)
		c.draw_texture_rect(assets.props.ore, Rect2(60 * TILE - size + 8, y - size / 2, -size, size), false)
	for i in 340:
		var pt := Vector2(49.5 + fposmod(i * 0.413, 10.0), 30.25 + fposmod(i * 3.747, 15.5)) * TILE
		c.draw_circle(pt, 1 + i % 4, Color("2a1e18a0"))
		c.draw_line(pt, pt + Vector2(2, -2), Color("bd865883"), 2)
	var ring := Rect2(world_position(flow.ring) - Vector2.ONE * TILE * 3.5, Vector2.ONE * TILE * 7)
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
	for bed in flow.beds:
		c.draw_texture_rect(assets.items.harvest, Rect2(world_position(bed) - Vector2(0, 14), Vector2(100, 84)), false)
	for x in range(37, 55):
		c.draw_line(Vector2(x, 47.15) * TILE, Vector2(x + 0.62, 47.15) * TILE, Color("ce8b3c"), 4)
		c.draw_line(Vector2(x, 48.85) * TILE, Vector2(x + 0.62, 48.85) * TILE, Color("ce8b3c"), 4)
	for point in flow.queue.values():
		c.draw_arc(world_position(point), 17, 0, TAU, 28, Color("e6cd97"), 2, true)


func _build_room_decor() -> void:
	var annex := _DrawLayer.new()
	annex.draw_cb = _draw_annex
	annex.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
	for y in [31.9, 44.3]:
		_add_sprite(assets.props.support, Vector2(flow.rails[0], y) * TILE, Vector2(105, 94), 11)
	for at in [Vector2(50.7, 34.0), Vector2(57, 42.8), Vector2(29.8, 40.3)]:
		_add_sprite(assets.props.drums, at * TILE, Vector2(80, 72), 11)
	annex.z_index = 3
	add_child(annex)
	# The cell identifiers and fixtures follow the actual gate locations.
	var cell_number := 0
	for z in map_h:
		var row: String = layout[z]
		for x in row.length():
			if row[x] not in "n=s":
				continue
			cell_number += 1
			var gate := Vector2(x + 0.5, z + 0.5)
			var bay := _DrawLayer.new()
			bay.position = (gate - Vector2(0,5.5)) * TILE
			bay.z_index = 16
			bay.draw_cb = Details.cell.bind(cell_number)
			add_child(bay)
			_add_sprite(assets.props["toilet_sink"], (gate + Vector2(1.65, -4.85)) * TILE, Vector2(40, 50), 10)
			_add_sprite(assets.props["drain_grate"], (gate + Vector2(1.58, -1.05)) * TILE, Vector2(28, 27), 8)
			var id_plate := Label.new()
			id_plate.text = "A-%02d" % cell_number
			id_plate.position = gate * TILE - Vector2(23, 41)
			id_plate.size = Vector2(46,19)
			id_plate.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			id_plate.add_theme_stylebox_override("normal", preload("res://scripts/ui/industrial_ui.gd").panel(Color("33261b"), Color("aa794b"), 1))
			id_plate.add_theme_font_size_override("font_size", 13)
			id_plate.add_theme_color_override("font_color", Color("e1c49b"))
			id_plate.add_theme_color_override("font_outline_color", INK)
			id_plate.add_theme_constant_override("outline_size", 4)
			id_plate.z_index = 18
			add_child(id_plate)
			_register_cage_lamp((gate + Vector2(-1.00, 0.15)) * TILE)
			light_sources.append({
				"pos": (gate + Vector2(-1.00, 0.86)) * TILE, "radius": 174.0,
				"col": Color("ffac51"), "power": 0.56, "emergency": false,
				"seed": float(cell_number), "poly": PackedVector2Array(),
			})
			_register_cage_lamp((gate + Vector2(0, -5.76)) * TILE)

	for gp in [
		Vector2(5.5, 11.6), Vector2(11.5, 11.6), Vector2(25.5, 11.6), Vector2(31.5, 11.6),
		Vector2(5.5, 15.5), Vector2(31.5, 15.5),
	]:
		_add_sprite(assets.props["drain_grate"], gp * TILE, Vector2(TILE * 0.76, TILE * 0.76), 8)

	# 3. Recreation & Common Room props (Yard Gym, Pool table, Ping-Pong, Foosball, Vending, Water Cooler, Plants!)
	_add_sprite(assets.props["gym_bench"], Vector2(9.6, 20.6) * TILE, Vector2(TILE * 1.75, TILE * 1.15), 10)
	_add_sprite(assets.props["gym_bench"], Vector2(12.2, 20.6) * TILE, Vector2(TILE * 1.75, TILE * 1.15), 10)
	_add_sprite(assets.props["gym_rack"], Vector2(11.0, 19.3) * TILE, Vector2(TILE * 1.65, TILE * 0.80), 10)
	_add_sprite(assets.props["pool_table"], Vector2(2.5, 25.5) * TILE, Vector2(TILE * 1.65, TILE * 2.55), 11)
	_add_sprite(assets.props["ping_pong"], Vector2(34.4, 24.0) * TILE, Vector2(TILE * 1.65, TILE * 2.55), 11)
	_add_sprite(assets.props["foosball"], Vector2(32.4, 24.0) * TILE, Vector2(TILE * 1.35, TILE * 2.1), 11)
	_add_sprite(assets.props["water_cooler"], Vector2(25.4, 34.5) * TILE, Vector2(TILE * 0.78, TILE * 0.78), 11)
	_add_sprite(assets.props["vending"], Vector2(11.5, 36.5) * TILE, Vector2(TILE * 0.86, TILE * 1.05), 11)

	_add_sprite(assets.props["rug_red"], Vector2(6.7, 45.1) * TILE, Vector2(TILE * 3.5, TILE * 2.25), 8)

	_add_sprite(assets.props["power_gen"], world_position(power_pos), Vector2(TILE * 1.45, TILE * 1.45), 10)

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


func _build_ceiling_lights() -> void:
	# Raytraced (DDA-occluded) prison lights: warm interior lamps, cool security bulbs,
	# flickering utility lamps, coastal floodlights, and red blackout emergency beacons!
	var specs := [
		# 6 Cells (warm tungsten bulbs clipped tightly to cell walls & closed cell doors!)
		{"pos": Vector2(3.5, 1.32), "radius": 4.0, "col": Color(1.0, 0.88, 0.62), "power": 0.36, "emergency": false},
		{"pos": Vector2(9.5, 1.32), "radius": 4.0, "col": Color(1.0, 0.88, 0.62), "power": 0.34, "emergency": false},
		{"pos": Vector2(15.5, 1.32), "radius": 4.0, "col": Color(1.0, 0.88, 0.62), "power": 0.34, "emergency": false},
		{"pos": Vector2(21.5, 1.32), "radius": 4.0, "col": Color(1.0, 0.88, 0.62), "power": 0.34, "emergency": false},
		{"pos": Vector2(27.5, 1.32), "radius": 4.0, "col": Color(1.0, 0.88, 0.62), "power": 0.34, "emergency": false},
		{"pos": Vector2(33.5, 1.32), "radius": 4.0, "col": Color(1.0, 0.88, 0.62), "power": 0.36, "emergency": false},
		# Lower corridor
		{"pos": Vector2(10.5, 15.5), "radius": 5.2, "col": Color(0.95, 0.95, 0.82), "power": 0.30, "emergency": false},
		{"pos": Vector2(18.5, 15.5), "radius": 5.5, "col": Color(0.95, 0.95, 0.82), "power": 0.34, "emergency": true},
		{"pos": Vector2(26.5, 15.5), "radius": 5.2, "col": Color(0.95, 0.95, 0.82), "power": 0.30, "emergency": false},
		# Courtyard floodlights (cast dramatic shadows behind crate stacks!)
		{"pos": Vector2(10.5, 22.5), "radius": 6.8, "col": Color(1.0, 0.94, 0.78), "power": 0.28, "emergency": false},
		{"pos": Vector2(26.5, 22.5), "radius": 6.8, "col": Color(1.0, 0.94, 0.78), "power": 0.28, "emergency": false},
		# Library (cozy amber lamps), Canteen, Security (crisp cool-white + red emergency)
		{"pos": Vector2(5.5, 34.5), "radius": 5.6, "col": Color(1.0, 0.84, 0.54), "power": 0.36, "emergency": false},
		{"pos": Vector2(15.5, 33.5), "radius": 6.0, "col": Color(1.0, 0.94, 0.78), "power": 0.34, "emergency": false},
		{"pos": Vector2(21.5, 33.5), "radius": 6.0, "col": Color(1.0, 0.94, 0.78), "power": 0.34, "emergency": false},
		{"pos": Vector2(31.5, 34.5), "radius": 5.8, "col": Color(0.76, 0.92, 1.0), "power": 0.36, "emergency": true},
		# Director, Utilities (flickering industrial), Storage, Perimeter, Dock
		{"pos": Vector2(5.5, 45.5), "radius": 5.4, "col": Color(1.0, 0.82, 0.50), "power": 0.36, "emergency": false},
		{"pos": Vector2(18.5, 45.5), "radius": 6.0, "col": Color(0.84, 0.96, 0.88), "power": 0.34, "emergency": true},
		{"pos": Vector2(31.5, 45.5), "radius": 5.6, "col": Color(1.0, 0.90, 0.68), "power": 0.32, "emergency": false},
		{"pos": Vector2(10.5, 52.5), "radius": 6.0, "col": Color(1.0, 0.94, 0.74), "power": 0.30, "emergency": false},
		{"pos": Vector2(26.5, 52.5), "radius": 6.0, "col": Color(1.0, 0.94, 0.74), "power": 0.30, "emergency": false},
		{"pos": Vector2(23.0, 65.5), "radius": 6.2, "col": Color(1.0, 0.88, 0.58), "power": 0.36, "emergency": false},
	]
	for point in [Vector2(41, 10.6), Vector2(54, 10.6), Vector2(42.5, 20.1), Vector2(54.5, 20.2), Vector2(42.5, 33.2),
			Vector2(57.7, 33.6), Vector2(50.2, 37.2), Vector2(56.6, 43.1)]:
		_register_cage_lamp(point * TILE)
		specs.append({"pos": point, "radius": 4.8, "col": Color("ffbf76"), "power": 0.41, "emergency": false})
	for bulb: Array in flow.lights:
		var at := Vector2(bulb[0],bulb[1])
		_register_cage_lamp((at - Vector2(0,1.42)) * TILE)
		specs.append({"pos": at, "radius": 4.0, "col": Color(bulb[2]), "power": .58, "emergency": false})
	for idx in specs.size():
		var sp: Dictionary = specs[idx]
		var world_p: Vector2 = (sp["pos"] as Vector2) * TILE
		light_sources.append({
			"pos": world_p,
			"radius": float(sp["radius"]) * TILE,
			"col": sp["col"],
			"power": float(sp["power"]),
			"emergency": bool(sp["emergency"]),
			"seed": float(idx) * 2.17,
			"poly": PackedVector2Array(),
		})
	light_cache_dirty = true


func _register_cage_lamp(pos: Vector2) -> void:
	var base := _add_sprite(assets.props["cage_lamp"], pos, Vector2(36, 29), 23)
	var halo := Sprite2D.new()
	halo.texture = assets.light_glow
	halo.material = ray_light_mat
	halo.position.y = 5.0 / base.scale.y
	halo.scale = Vector2(1.6, 1.7)
	base.add_child(halo)
	ceiling_lights.append(halo)


func _rebuild_light_polygons() -> void:
	light_cache_dirty = false
	var rays := 28
	for ls in light_sources:
		var origin: Vector2 = ls["pos"]
		var reach: float = float(ls["radius"])
		var pts := PackedVector2Array()
		pts.resize(rays)
		for i in rays:
			var ang := TAU * float(i) / float(rays)
			pts[i] = _sight_ray(origin, Vector2.from_angle(ang), reach)
		ls["poly"] = pts


func _draw_ray_fan(canvas: Node2D, center: Vector2, ring: PackedVector2Array, reach: float, col: Color, center_alpha: float) -> void:
	# Batched soft radial fan: only 1 draw call per wedge with low warm amber alpha (zero white blowout!)
	var n := ring.size()
	if n < 3 or center_alpha <= 0.004:
		return
	var c_col := Color(col.r, col.g, col.b, center_alpha)
	for i in n:
		var a := ring[i]
		var b := ring[(i + 1) % n]
		if a.distance_squared_to(b) < 1.0 or center.distance_squared_to(a) < 1.0 or center.distance_squared_to(b) < 1.0:
			continue
		var fa := clampf(1.0 - center.distance_to(a) / reach, 0.0, 1.0)
		var fb := clampf(1.0 - center.distance_to(b) / reach, 0.0, 1.0)
		var ca := Color(col.r, col.g, col.b, center_alpha * fa * fa * 0.40)
		var cb := Color(col.r, col.g, col.b, center_alpha * fb * fb * 0.40)
		canvas.draw_polygon(PackedVector2Array([center, a, b]), PackedColorArray([c_col, ca, cb]))


func _draw_raytraced_lights(canvas: Node2D) -> void:
	# Warm moody amber pools (never clipping floor to white!)
	var phase_boost := 0.95 if target_phase == "lockdown" else (1.0 if target_phase == "meal_time" else 0.76)
	for ls in light_sources:
		var origin: Vector2 = ls["pos"]
		var reach: float = float(ls["radius"]) * 0.85
		var ring: PackedVector2Array = ls["poly"]
		if ring.size() < 3:
			continue
		if blackout_active:
			if not bool(ls["emergency"]):
				continue
			var pulse := 0.55 + 0.45 * sin(anim_time * 4.5 + float(ls["seed"]))
			_draw_ray_fan(canvas, origin, ring, reach, Color(0.95, 0.24, 0.16), 0.26 * pulse)
		else:
			var warm: Color = (ls["col"] as Color).lerp(Color(1.0, 0.58, 0.22), 0.45)
			_draw_ray_fan(canvas, origin, ring, reach, warm, clampf(float(ls["power"]) * phase_boost, 0.0, 0.36))


func _draw_ray_beam(canvas: Node2D, origin: Vector2, dir: Vector2, reach: float, fov: float, rays: int, col: Color, alpha: float) -> void:
	if dir.is_zero_approx() or reach <= 0.0 or alpha <= 0.005:
		return
	var start_ang := dir.angle() - fov * 0.5
	var hits := PackedVector2Array()
	hits.resize(rays)
	for i in rays:
		var ray := Vector2.from_angle(start_ang + fov * float(i) / float(rays - 1))
		hits[i] = _sight_ray(origin, ray, reach)
	var c0 := Color(col.r, col.g, col.b, alpha)
	for i in rays - 1:
		var a := hits[i]
		var b := hits[i + 1]
		if a.distance_squared_to(b) < 1.0 or origin.distance_squared_to(a) < 1.0 or origin.distance_squared_to(b) < 1.0:
			continue
		var edge_fade := sin(PI * (float(i) + 0.5) / float(rays - 1))
		var da := clampf(1.0 - origin.distance_to(a) / reach, 0.0, 1.0)
		var db := clampf(1.0 - origin.distance_to(b) / reach, 0.0, 1.0)
		var ca := Color(col.r, col.g, col.b, alpha * da * 0.30 * edge_fade)
		var cb := Color(col.r, col.g, col.b, alpha * db * 0.30 * edge_fade)
		canvas.draw_polygon(PackedVector2Array([origin, a, b]), PackedColorArray([c0, ca, cb]))


func _draw_dynamic_ray_lights(canvas: Node2D) -> void:
	if dynamic_state.is_empty():
		return
	# The personal lamp also follows the player in the underground galleries.
	if (blackout_active or int(dynamic_state.get("layer",1)) == -1) and dynamic_state.has("position"):
		var role := str(dynamic_state.get("role", ""))
		var ppos := _player_position(role, dynamic_state.position)
		var p_reach := 4.0 * TILE
		var pring := PackedVector2Array()
		pring.resize(24)
		for i in 24:
			pring[i] = _sight_ray(ppos, Vector2.from_angle(TAU * float(i) / 24.0), p_reach)
		_draw_ray_fan(canvas, ppos, pring, p_reach, Color(1.0, 0.78, 0.44), 0.24)

	# 2. Lightweight Raytraced Guard Flashlights (warm amber, clipped by walls)
	var guards: Dictionary = dynamic_state.get("guards", {})
	for gid in guards:
		var g: Dictionary = guards[gid]
		var center := _guard_position(gid, g)
		var dir := Vector2(float(g.dir[0]), float(g.dir[1])).normalized()
		var flash := bool(g.get("flashlight", false)) or target_phase == "lockdown"
		if not flash:
			continue
		var reach := float(g.get("vision_range", 6.0)) * TILE
		var fov := deg_to_rad(float(g.get("fov_deg", 82.0)))
		var gcol := Color(1.0, 0.56, 0.32) if str(g.get("state", "patrol")) in ["investigating", "frisking"] else Color(1.0, 0.84, 0.48)
		_draw_ray_beam(canvas, center, dir, reach, fov, 20, gcol, 0.30)

	# 3. Raytraced Coastal Watchtower Spotlight only
	for cam: Dictionary in dynamic_state.get("cameras", []):
		if not bool(cam.get("powered", true)) or str(cam.get("kind", "cctv")) != "spotlight":
			continue
		var cpos := world_position(cam.pos)
		var cdir := Vector2(float(cam.dir[0]), float(cam.dir[1])).normalized()
		var reach := float(cam.get("range", 7.0)) * TILE
		var fov := deg_to_rad(float(cam.get("fov_deg", 50.0)))
		var alert := float(cam.get("alert", 0.0))
		var scol := Color(1.0, 0.38, 0.28) if alert > 0.3 else Color(1.0, 0.86, 0.54)
		_draw_ray_beam(canvas, cpos, cdir, reach, fov, 20, scol, 0.32)


func _draw_static_shadows(canvas: Node2D) -> void:
	# Baked ONCE on build() — crisp directional prison shadows at zero per-frame CPU cost!
	var scol := Color(0.03, 0.035, 0.045, 0.26)
	var sv := Vector2(10.0, 12.0)
	for z in map_h:
		var line := str(layout[z])
		for x in line.length():
			var mark := line[x]
			if mark == "#":
				var r := Rect2(float(x) * TILE, float(z) * TILE, TILE, TILE)
				if not _is_wall(x + 1, z):
					canvas.draw_colored_polygon(PackedVector2Array([
						Vector2(r.end.x, r.position.y),
						Vector2(r.end.x + sv.x, r.position.y + sv.y),
						Vector2(r.end.x + sv.x, r.end.y + sv.y),
						Vector2(r.end.x, r.end.y),
					]), scol)
				if not _is_wall(x, z + 1):
					canvas.draw_colored_polygon(PackedVector2Array([
						Vector2(r.position.x, r.end.y),
						Vector2(r.end.x, r.end.y),
						Vector2(r.end.x + sv.x, r.end.y + sv.y),
						Vector2(r.position.x + sv.x, r.end.y + sv.y),
					]), scol)
			elif mark in "XFUOTKL":
				var r := Rect2(float(x) * TILE + 4.0, float(z) * TILE + 4.0, TILE - 8.0, TILE - 8.0)
				canvas.draw_rect(Rect2(r.position + sv * 0.58, r.size), Color(0.03, 0.035, 0.045, 0.22))


func _draw_character_shadows(canvas: Node2D) -> void:
	# Lightweight character ground shadows only (~20 circles total)
	var csh := Color(0.02, 0.025, 0.035, shadow_alpha * 0.85)
	var offset := shadow_vec * 0.45
	for pnode: Node2D in player_nodes.values():
		if is_instance_valid(pnode) and pnode.visible:
			canvas.draw_circle(pnode.position + Vector2.ZERO + offset, 13.0, csh)
	for gnode: Node2D in guard_nodes.values():
		if is_instance_valid(gnode) and gnode.visible:
			canvas.draw_circle(gnode.position + Vector2.ZERO + offset, 14.0, csh)
	for nnode: Node2D in npc_nodes.values():
		if is_instance_valid(nnode) and nnode.visible:
			canvas.draw_circle(nnode.position + Vector2.ZERO + offset, 12.0, csh)


func update_props(open_doors: Array, panel: String) -> void:
	if open_doors != previous_doors:
		for id_var in door_nodes:
			var door_id: String = str(id_var)
			var is_open := door_id in open_doors
			for cell in door_cells[door_id]:
				sight_grid[cell] = int(not is_open)
			for node_var in door_nodes[door_id]:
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
						tween.tween_property(slide, "position", node.get_meta("slide"), 0.26).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
						tween.tween_property(slide, "modulate:a", 0.0, 0.26)
						tween.chain().tween_callback(slide.queue_free)
		previous_doors = open_doors.duplicate()
		light_cache_dirty = true
		cone_layer.queue_redraw()
	if panel != previous_panel and panel_sprite:
		var key := "panel_" + panel
		if assets.props.has(key):
			panel_sprite.texture = assets.props[key]
		previous_panel = panel



func _style_tag(label: Label, font_size: int) -> void:
	label.material = unshaded
	label.add_theme_font_size_override("font_size", font_size)
	label.add_theme_color_override("font_outline_color", INK)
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
	shadow.position = Vector2(2.0, 3.0)
	root.add_child(shadow)

	var body := Sprite2D.new()
	body.name = "Body"
	var charset: Dictionary = assets.characters.get(kind, assets.characters["Prisoner"])
	body.texture = charset["front"][0]
	body.offset.y = -72.0
	body.scale = Vector2(0.41, 0.41)
	body.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR
	root.add_child(body)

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
	cargo.position = Vector2(0.0, -20.0)
	cargo.hide()
	root.add_child(cargo)

	if kind in ["Navigator", "Smuggler", "Guard"]:
		var tag_bg := ColorRect.new()
		tag_bg.name = "TagBg"
		tag_bg.color = Color("211914de")
		tag_bg.material = unshaded
		tag_bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tag_bg.size = Vector2(72.0 if kind == "Guard" else 52.0, 18.0)
		tag_bg.position = Vector2(-tag_bg.size.x * 0.5, 8.0)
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
	node.set_meta("last_facing", facing)
	var charset: Dictionary = assets.characters.get(kind, assets.characters["Prisoner"])
	var poses: Array = charset[facing]
	var phase := float(node.get_meta("walk_phase"))
	var frame := 0
	if moving:
		var cycle_length := 64.0 if is_crouched or is_heavy else 78.0
		phase = fposmod(phase + step.length() / cycle_length, 1.0)
		node.set_meta("walk_phase", phase)
		frame = 1 + int(phase * (poses.size() - 1))
	body.texture = poses[frame]
	body.scale = Vector2(0.41, 0.34 if is_crouched else 0.41)
	body.position.y = 0.0 if moving else sin(anim_time * 2.6 + node.position.x) * 0.6
	cargo.position.y = -20.0 - (1.6 * absf(sin(phase * TAU)) if moving else 0.0)
	if node.get_meta("npc_state", "") == "working_out":
		body.position.y = -absf(sin(anim_time * 5.0 + node.position.x)) * 4.0
	var action := str(node.get_meta("npc_state", ""))
	if kind in ["Navigator", "Smuggler"]:
		action = str(dynamic_state.get("pose" if kind == dynamic_state.get("role") else "partner_pose", ""))
	if is_heavy:
		action = "carry"
	var poses_by_state := {"boat_pressure":"workshop","cooking":"kitchen","cafeteria":"eating","harvest":"gardening","working_out":"gym","fighting":"boxing","reading":"library","boat_hull":"workshop"}
	action = poses_by_state.get(action, action)
	var motion := .5 - .5 * cos(anim_time * (8.5 if action in ["boxing","mining"] else 5.2) + node.position.x*.02)
	if kind in ["Navigator", "Smuggler"] and not is_heavy:
		var effort := float(dynamic_state.get("effort" if kind == dynamic_state.get("role") else "partner_effort",-1))
		if effort >= 0:
			motion = clampf(effort,0,1)
	if action in Art.ACTIONS and (not moving or is_heavy):
		var view_angle := facing if is_heavy else "front"
		body.texture = Art.action_pose(kind, action, 0 if is_heavy else roundi(motion*11), frame, view_angle)
		body.flip_h = view_angle == "side" and body.flip_h
	body.rotation = -1.32 if action == "sleeping" and not moving else 0
	cargo.visible = false
	if kind == "Guard":
		var torch: Sprite2D = node.get_node("Torch")
		torch.visible = node.get_meta("flashlight", false)
		torch.position = Vector2(-13.0 if body.flip_h else 13.0, -24.0) + body.position
		torch.rotation = dir.angle()


func update_dynamic(next: Dictionary) -> void:
	dynamic_state = next
	for grille in inmate_grilles:
		grille.visible = not next.get("doors_override", false)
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
			cl.get_parent().self_modulate = Color.WHITE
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
		cl.get_parent().self_modulate = Color("695b4e") if blackout_active else Color.WHITE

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
			alert.position = Vector2(-45.0, -93.0)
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
		elif state == "escort":
			alert_lbl.text = ""
			tag_lbl.text = "Escort"
			tag_lbl.modulate = Color("ffc272")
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
			var cat := str(item.get("category", "discreet"))
			var marker := _DrawLayer.new()
			marker.draw_cb = func(c: Node2D) -> void:
				c.draw_circle(Vector2.ZERO, 15.0, Color("241b16cb"), true, -1.0, true)
				c.draw_arc(Vector2.ZERO, 14.0, 0.0, TAU, 30, Color("d0ab71"), 1.3, true)
			holder.add_child(marker)
			var sp := Sprite2D.new()
			sp.texture = assets.items.get(item.get("item_id", iid), assets.items.get(cat, assets.items["discreet"]))
			sp.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
			sp.scale = Vector2.ONE * (37.0 / maxf(sp.texture.get_width(), sp.texture.get_height()))
			holder.add_child(sp)
			var ilbl := Label.new()
			ilbl.name = "Caption"
			ilbl.text = str(item.get("name", iid))
			_style_tag(ilbl, 11)
			ilbl.modulate = Color("8ef0c8") if cat == "concealable" else (Color("ffe082") if cat == "discreet" else Color("ff9e6b"))
			ilbl.size = Vector2(120.0, 18.0)
			ilbl.position = Vector2(-60.0, 18.0)
			holder.add_child(ilbl)
			add_child(holder)
			item_nodes[iid] = holder
		var inode: Node2D = item_nodes[iid]
		var ipos := world_position(item.pos)
		inode.position = ipos
		inode.get_node("Caption").visible = ipos.distance_to(world_position(next.position)) < TILE * 1.7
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
			sp.texture = assets.props.get(did, assets.items["distractor"])
			sp.scale = Vector2(0.92, 0.92)
			dholder.add_child(sp)
			var dlbl := Label.new()
			dlbl.name = "Caption"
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
		dnode.get_node("Caption").visible = dnode.position.distance_to(world_position(next.position)) < TILE * 1.7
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
	power_label.position = world_position(power.pos) + Vector2(-95.0, -57.0)
	power_label.add_theme_color_override("font_outline_color", INK)
	power_label.add_theme_constant_override("outline_size",4)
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
			if nid in ["athlete_2","hustler_2","bookworm_2","brawler_rico"]:
				kind = {"athlete_2":"InmateCrop","hustler_2":"InmateGray","bookworm_2":"Scholar","brawler_rico":"Veteran"}[nid]
			if kind == "Prisoner":
				kind = ["Prisoner", "InmateGray", "InmateCrop"][posmod(hash(nid), 3)]
			var created := make_character(kind)
			var ntag := Label.new()
			ntag.name = "NpcTag"
			created.add_child(ntag)
			_style_tag(ntag, 10)
			ntag.size = Vector2(128.0, 16.0)
			ntag.position = Vector2(-64.0, -78.0)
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
	style.bg_color = Color("e8edf2f5")
	style.border_color = Color("141c24")
	style.set_border_width_all(2)
	style.set_corner_radius_all(7)
	style.content_margin_left = 10
	style.content_margin_right = 10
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
	label.add_theme_color_override("font_color", Color("10161c"))
	bubble.add_child(label)

	var pointer := Polygon2D.new()
	pointer.name = "Pointer"
	pointer.material = unshaded
	pointer.color = Color("141c24")
	pointer.polygon = PackedVector2Array([Vector2(-7, -1), Vector2(7, -1), Vector2(0, 7)])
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


func _draw_workstation(c: Node2D, kind: String) -> void:
	var art := "harvest" if kind == "gardening" else kind
	var size: float = {"shop": 108, "boxing": 106, "harvest": 76, "workshop": 104, "kitchen": 67}.get(art, 87)
	c.draw_set_transform(Vector2(0, 6), 0, Vector2(1, 0.22))
	c.draw_circle(Vector2.ZERO, size * 0.46, Color("180f0bbb"))
	c.draw_set_transform(Vector2.ZERO)
	c.draw_texture_rect(assets.items[art], Rect2(-size / 2, 14 - size, size, size), false)


const SERVICE_ART := {
	"board": "note", "clinic": "bandage", "visit": "id_card", "bench": "water",
	"depot": "padlock", "permit": "id_card", "cabinet": "service_key", "linen": "inmate_uniform",
	"craft": "hammer", "chute": "timber_brace", "dump": "soil_bag", "locker": "flimsy_pickaxe"
}


func _update_activity_labels(activities: Array) -> void:
	var nearest := ""
	var distance := TILE * 1.65
	var here := world_position(dynamic_state.position)
	for act: Dictionary in activities:
		var d := here.distance_to(world_position(act.pos))
		if d <= distance:
			distance = d
			nearest = str(act.id)
	for a_var in activities:
		var act: Dictionary = a_var
		var aid := str(act.id)
		if not activity_labels.has(aid):
			if SERVICE_ART.has(aid):
				var at := world_position(act.pos) - Vector2(0, 32)
				if aid in ["permit","depot"]:
					_add_sprite(assets.props.office_desk, at, Vector2(74, 34), 10)
					_add_sprite(assets.items[SERVICE_ART[aid]], at - Vector2(0, 9), Vector2(28, 28), 11)
				elif aid == "craft":
					_add_sprite(assets.props.workshop, at, Vector2(85, 65), 11)
				elif aid not in ["visit","clinic"]:
					_place_fixture(at, aid)
			if aid in ["gardening", "kitchen", "workshop", "harvest", "mining", "shop", "tool_rack", "boxing"]:
				var station := _DrawLayer.new()
				station.position = world_position(act.pos)
				station.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
				station.position.y += 34.0 if aid == "kitchen" else -42.0
				station.z_index = 11
				station.draw_cb = _draw_workstation.bind(aid)
				add_child(station)
			var lbl := Label.new()
			_style_tag(lbl, 11)
			lbl.size = Vector2(180.0, 20.0)
			lbl.z_index = 21
			lbl.modulate = Color("e6d5b5")
			add_child(lbl)
			activity_labels[aid] = lbl
		var l: Label = activity_labels[aid]
		l.position = world_position(act.pos) + Vector2(-90.0, 18.0)
		l.text = "%s [E]" % str(act.name).to_upper()
		if aid in ["gardening", "kitchen", "workshop", "harvest", "mining", "shop"]:
			l.modulate = Color("ffc272")
			l.text = "$  " + l.text
		l.visible = aid == nearest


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
		elbl.text = "0/%d" % stages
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
		boat_hull_label.add_theme_color_override("font_outline_color",INK)
		boat_hull_label.add_theme_constant_override("outline_size",5)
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
		var col := Color(1.0, 0.85, 0.58, 0.29) if flashlight else Color(0.96, 0.75, 0.40, 0.14)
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
				deg_to_rad(float(g.get("fov_deg", 85.0))), 36, col, 1.6)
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
				deg_to_rad(float(cam.get("fov_deg", 50.0))), 28, col, 1.8)


func _draw_lower(canvas: Node2D, lower: Dictionary) -> void:
	for block: Array in lower.tiles:
		var at := Vector2(block[0] + 0.5, block[1] + 0.5) * TILE
		var tint := Color.WHITE if block[2] == "%" else Color("da9863")
		canvas.draw_texture_rect(assets.props.ore, Rect2(at - Vector2.ONE * 30, Vector2.ONE * 60), false, tint)
		if block[2] in ["$", "&"]:
			canvas.draw_circle(at + Vector2(14,-14), 6, Color("ffb448") if block[2] == "$" else Color("ff5645"))
	for brace: Array in lower.braces:
		var at := Vector2(brace[0] + 0.5, brace[1] + 0.5) * TILE
		canvas.draw_texture_rect(assets.props.support, Rect2(at - Vector2(24, 30), Vector2(48, 48)), false)
	for key in ["lower_entry", "chute", "lower_exit"]:
		var at := world_position(lower[key])
		var label: String = {"lower_entry": "CELA", "chute": "ESCORAS %d" % lower.supplies, "lower_exit": "COSTA"}[key]
		canvas.draw_circle(at, 21, Color("161411"))
		canvas.draw_arc(at, 21, 0, TAU, 36, Color("ffbf64"), 2, true)
		if key == "chute":
			canvas.draw_texture_rect(assets.props.support, Rect2(at - Vector2.ONE * 16, Vector2.ONE * 32), false)
		else:
			for side in [-10,10]:
				canvas.draw_line(at + Vector2(side,-18), at + Vector2(side,16), Color("a17450"), 4)
			for rung in [-12,-4,4,12]:
				canvas.draw_line(at + Vector2(-10,rung), at + Vector2(10,rung), Color("e4b979"), 3)
		canvas.draw_string(ThemeDB.fallback_font, at + Vector2(-39, 36), label, HORIZONTAL_ALIGNMENT_CENTER, 78, 11, Color("ffe6ac"))


func _draw_dynamic_overlay(canvas: Node2D) -> void:
	if dynamic_state.is_empty():
		return
	var pit := Rect2(Vector2(39, 50) * TILE, Vector2(21, 15) * TILE)
	var dark := Color("171410")
	if int(dynamic_state.get("layer", 1)) == -1:
		canvas.draw_rect(Rect2(-5000, -5000, 10000, 5000 + pit.position.y), dark)
		canvas.draw_rect(Rect2(-5000, pit.end.y, 10000, 5000), dark)
		canvas.draw_rect(Rect2(-5000, pit.position.y, 5000 + pit.position.x, pit.size.y), dark)
		canvas.draw_rect(Rect2(pit.end.x, pit.position.y, 5000, pit.size.y), dark)
		_draw_lower(canvas, dynamic_state.foundations)
		return
	canvas.draw_rect(pit, dark)
	var local := world_position(dynamic_state.position)
	for post in ceiling_lights:
		var lamp: Node2D = post.get_parent()
		var covers_head := lamp.position.distance_to(local - Vector2(0,40)) < 30
		lamp.modulate.a = .26 if covers_head else 1.0
	if local.distance_to(pier_origin) < TILE * 21:
		Details.surf(canvas,pier_origin,anim_time)
		if boat_sprite:
			boat_sprite.position.y = pier_origin.y + 5*TILE + sin(anim_time*1.7)*2
			boat_sprite.rotation = .017*sin(anim_time*1.2)
	var task: Dictionary = dynamic_state.get("minigame", {})
	if task.is_empty():
		for act: Dictionary in dynamic_state.get("activities", []):
			var point := world_position(act.pos)
			if point.distance_to(local) < TILE * 1.45:
				var glow := .5+.5*sin(anim_time*4)
				canvas.draw_arc(point, 21+glow*4, .25, PI-.25, 30, Color(1,.73,.34,.45+glow*.4), 2,true)
				break
	for trail: Array in dynamic_state.get("footprints",[]):
		var spot := Vector2(trail[0], trail[1])*TILE
		canvas.draw_line(spot,spot+Vector2(2,5),Color(.14,.20,.21,trail[2]*.8),4,true)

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
			var bar := Rect2(center + Vector2(-17, -67), Vector2(34, 4))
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
			if local.distance_to(mp) < mr:
				for i in 3:
					canvas.draw_arc(mp + Vector2(21, -22), 6+i*5, -.8,.8,10,Color("81cfc8a0"),1.7,true)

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
		# A stitched pocket at the foot of the mattress leaves the sleeper visible.
		var at := world_position(stash.pos) + Vector2(43, -30)
		var pocket := Rect2(at - Vector2(10, 6), Vector2(20, 12))
		canvas.draw_rect(pocket.grow(2), INK)
		canvas.draw_rect(pocket, Color("967a56"))
		canvas.draw_dashed_line(at - Vector2(9, 2), at + Vector2(9, -2), Color("ead0a0"), 1.0, 3.0)
		if not stash_items.is_empty():
			canvas.draw_circle(at + Vector2(10, -5), 4, Color("ffd16e"))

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
		var center := world_position(pt.pos)
		var wire_ready := has_wire and str(pt.id) == "gallery_bars"
		var accent := Color("95e3b0") if has_item else Color("ffb64f")
		var tray := Rect2(center - Vector2(22, 14), Vector2(44, 28))
		canvas.draw_rect(tray.grow(3), INK)
		canvas.draw_rect(tray, Color("7d674c"))
		canvas.draw_rect(tray.grow(-4), Color("30261d"))
		canvas.draw_line(tray.position, tray.position + Vector2(44, 0), Color("d2b88b"), 2)
		for side in [-1, 1]:
			var edge := center + Vector2(side * 20, 0)
			canvas.draw_line(edge - Vector2(0, 9), edge + Vector2(0, 9), accent, 3)
		if has_item:
			var icon: Texture2D = assets.items.get(pt.get("item_id", ""), assets.items["note"])
			canvas.draw_texture_rect(icon, Rect2(center - Vector2(16, 16), Vector2(32, 32)), false)
		else:
			canvas.draw_line(center - Vector2(11, 0), center + Vector2(11, 0), accent, 2)
			for side in [-1, 1]:
				var tip := center + Vector2(side * 11, 0)
				canvas.draw_polyline(PackedVector2Array([tip + Vector2(-side * 5, -4), tip, tip + Vector2(-side * 5, 4)]), accent, 2)
		if not has_item and center.distance_to(local) < TILE * 1.6:
			Details.exchange(canvas,center,assets.items,hud,dynamic_state.get("partner_info",{}),anim_time)
		if wire_ready or has_item or center.distance_to(world_position(dynamic_state.position)) < TILE * 2:
			var label := "TAKE  /  " + str(pt.item) if has_item else "PASS ITEM"
			var width := ThemeDB.fallback_font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, 12).x + 16
			var base := center - Vector2(width / 2, 96)
			canvas.draw_rect(Rect2(base, Vector2(width, 20)), INK)
			canvas.draw_string(ThemeDB.fallback_font, base + Vector2(0, 14), label, HORIZONTAL_ALIGNMENT_CENTER, width, 12, accent)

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
		if apos.distance_to(world_position(dynamic_state.position)) < TILE * 1.8:
			for side in [-1, 1]:
				var corner := apos + Vector2(side * 26, 13)
				canvas.draw_polyline(PackedVector2Array([corner - Vector2(side * 10, 0), corner, corner - Vector2(0, 10)]), Color("ffbc57"), 2, true)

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
		canvas.draw_circle(ppos + Vector2(23,-22), 3.0, pcol)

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
